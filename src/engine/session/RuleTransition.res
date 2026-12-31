type policy = | @as("keepPending") KeepPending | @as("replacePending") ReplacePending

type slot = {
  stateKey: string,
  trigger: string,
  taskKey: option<string>,
  policy: option<policy>,
}

let independent = slot => slot.taskKey == None && slot.policy == None

let matches = (incoming, other) =>
  incoming.stateKey == other.stateKey &&
  incoming.trigger == other.trigger &&
  incoming.taskKey == other.taskKey &&
  !independent(other)

type plan<'task> =
  | KeepExisting('task)
  | AtCapacity
  | RunNow({pending: array<'task>})
  | Schedule({pending: array<'task>})

let enqueue = (pending, task, limit) =>
  pending->Array.length >= limit ? None : Some(pending->Array.concat([task]))

// An unnamed policy only competes with other policy-managed tasks. Propose
// the queue without publishing it until immediate callbacks and outputs succeed.
let plan = (tasks, task, slotOf, immediate, limit) => {
  let incoming = slotOf(task)
  let competes = other => matches(incoming, slotOf(other))
  let existing = incoming.policy == Some(KeepPending) ? tasks->Array.find(competes) : None
  switch existing {
  | Some(previous) => KeepExisting(previous)
  | None =>
    let pending = if independent(incoming) || incoming.policy == Some(KeepPending) {
      tasks
    } else {
      tasks->Array.filter(other => !competes(other))
    }
    if immediate {
      RunNow({pending: pending})
    } else {
      switch enqueue(pending, task, limit) {
      | None => AtCapacity
      | Some(next) => Schedule({pending: next})
      }
    }
  }
}

type continuation<'task> =
  | Ready
  | Invalid
  | Wait({task: 'task})
  | Expire({atMs: float})

type callbacks<'task, 'decision> = {
  guard: unit => option<bool>,
  proceed: unit => continuation<'task>,
  decide: unit => option<'decision>,
  expire: float => option<'decision>,
}

type outcome<'task, 'decision> =
  | InvalidResult
  | Guarded
  | Inactive
  | QueueFull
  | Pending({task: 'task, queue: array<'task>})
  | Commit({decision: 'decision, expiredAtMs: option<float>})

let commit = (result, expiredAtMs) =>
  switch result {
  | None => InvalidResult
  | Some(value) => Commit({decision: value, expiredAtMs})
  }

// Only the selected continuation may call content hooks. In particular,
// expiry never runs the success decision or issues another position request.
let execute = (callbacks, pending, active, limit) =>
  switch callbacks.guard() {
  | None => InvalidResult
  | Some(false) => Guarded
  | Some(true) =>
    switch callbacks.proceed() {
    | Invalid => InvalidResult
    | Ready => commit(callbacks.decide(), None)
    | Expire({atMs}) => commit(callbacks.expire(atMs), Some(atMs))
    | Wait(_) if !active => Inactive
    | Wait({task}) =>
      switch enqueue(pending, task, limit) {
      | None => QueueFull
      | Some(next) => Pending({task, queue: next})
      }
    }
  }

type state<'local, 'shared> = {localState: 'local, sharedState: 'shared}

// A decision may replace either state independently. Immediate execution
// starts from receipt updates, deferred execution from the latest owned state.
let complete = (current, localState, sharedState) => {
  localState: localState->Option.getOr(current.localState),
  sharedState: sharedState->Option.getOr(current.sharedState),
}
