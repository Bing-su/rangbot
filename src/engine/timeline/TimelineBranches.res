open TimelineState
module Definition = TimelineScopes

let window = (branch: Definition.branch): BranchWindow.window => {
  openMs: branch.TimelineScopes.openMs,
  closeMs: branch.TimelineScopes.closeMs,
}

let update = (frame: transaction) => {
  frame.branches->Array.forEach(branch => {
    let owner = scope(frame, branch.scopeId)
    let localMs = localTime(frame, owner) -. owner.offsetMs
    let next = BranchWindow.advance(branch.status, window(branch.definition), localMs)
    if next != branch.status {
      // A sparse tick may cross both ends of the window.
      if branch.status == BranchWindow.Waiting {
        frame.history->Array.push({
          branchId: branch.definition.TimelineScopes.branchKey,
          id: branch.id,
          optionId: None,
        })
      }
      branch.status = next
      if next == BranchWindow.Unresolved {
        frame.diagnostics->Array.push({id: branch.id, kind: Unresolved})
      }
    }
  })
}

type action = {
  branch: branchExecution,
  option: option<Definition.branchOption>,
  resumeAtMs: option<float>,
}

let observes = (observation, localMs, signal) =>
  TimelineSignal.matches(signal, observation) &&
  TimelineTime.inWindow(Definition.signalTiming(signal), localMs)

let actionsFor = (frame: transaction, observation, unresolved) => {
  let actions = []
  frame.branches->Array.forEach(branch => {
    let owner = scope(frame, branch.scopeId)
    let localMs = localTime(frame, owner) -. owner.offsetMs
    let beforeBranch = actions->Array.length
    let fallbacks = []
    let selected = branch.status == BranchWindow.Selected
    if BranchWindow.canSelect(branch.status, window(branch.definition), localMs) {
      let selectedId = if selected {
        frame.history
        ->Array.find(item => item.id == branch.id)
        ->Option.flatMap(item => item.optionId)
      } else {
        None
      }
      branch.definition.TimelineScopes.options->Array.forEach(option => {
        if !selected || (!option.fallback && selectedId != Some(option.id)) {
          let offsets =
            option.conditions
            ->Array.filter(
              signal =>
                (!selected || Option.isNone(signal.resumeAtMs)) &&
                  observes(observation, localMs, signal),
            )
            ->Array.map(signal => signal.resumeAtMs)
            ->Set.fromArray
          if offsets->Set.size > 0 {
            switch requirements(frame, option) {
            | Missing => unresolved->Set.add(branch.id)
            | Satisfied =>
              let matches = option.fallback ? fallbacks : actions
              offsets->Set.forEach(
                resumeAtMs => matches->Array.push({branch, option: Some(option), resumeAtMs}),
              )
            | Contradicted => ()
            }
          }
        }
      })
    }
    if (
      branch.status != BranchWindow.Waiting &&
      branch.status != BranchWindow.Merged &&
      localMs >= branch.definition.TimelineScopes.openMs
    ) {
      branch.definition.TimelineScopes.merge->Option.forEach(merge => {
        if merge.conditions->Array.some(observes(observation, localMs, _)) {
          actions->Array.push({branch, option: None, resumeAtMs: None})
        }
      })
    }
    if actions->Array.length == beforeBranch {
      fallbacks->Array.forEach(action => actions->Array.push(action))
    }
  })
  actions
}

let hasAction = (frame, observation) => actionsFor(frame, observation, Set.make())->Array.length > 0

let applyAction = (frame: transaction, {branch, option, resumeAtMs}: action) => {
  let owner = scope(frame, branch.scopeId)
  let offset = resumeAtMs->Option.getOr(0.0)
  if branch.status == BranchWindow.Selected && Option.isSome(option) {
    frame.diagnostics->Array.push({id: branch.id, kind: Ambiguous})
  } else {
    branch.childId->Option.forEach(childId => TimelineLifecycle.cancel(frame, childId))
    frame.serial = frame.serial + 1
    let childId = TimelineLifecycle.identity((branch.id, frame.serial))
    branch.childId = Some(childId)
    branch.status = Option.isNone(option) ? BranchWindow.Merged : BranchWindow.Selected
    let path =
      branch.definition.TimelineScopes.branchKey ++
      "/" ++
      option->Option.mapOr("merge", option => option.id)
    TimelineLifecycle.trace(frame, Transition, path)
    switch option {
    | Some(option) =>
      frame.history
      ->Array.find(item => item.id == branch.id)
      ->Option.forEach(item => item.optionId = Some(option.id))
    | None => ()
    }
    let merge = branch.definition.TimelineScopes.merge
    let events = switch option {
    | Some(option) =>
      option.events->Array.filter(event => Option.isNone(resumeAtMs) || event.atMs > offset)
    | None => merge->Option.mapOr([], merge => merge.events)
    }
    let loops = option->Option.mapOr([], (option: Definition.branchOption) => option.loops)
    let child = TimelineLifecycle.addScope(
      frame,
      ~id=childId,
      ~clockId=owner.clockId,
      ~offsetMs=localTime(frame, owner) -. offset,
      ~parentId=owner.id,
      ~events,
      ~loops,
      ~resumeAtMs=offset,
      (),
    )
    child.phaseSyncs = Some(
      switch option {
      | Some(option) => option.syncs
      | None => merge->Option.mapOr([], merge => merge.syncs)
      },
    )
    if Option.isSome(resumeAtMs) {
      TimelineLifecycle.skipPast(frame, childId)
    }
  }
  true
}

let choose = (frame: transaction, observation) => {
  let unresolved = Set.make()
  switch actionsFor(frame, observation, unresolved) {
  | [action] => applyAction(frame, action)
  | [] =>
    unresolved->Set.forEach(id => frame.diagnostics->Array.push({id, kind: Unresolved}))
    unresolved->Set.size > 0
  | _ =>
    frame.diagnostics->Array.push({id: "branch", kind: Ambiguous})
    true
  }
}
