@scope("Number") @val
external isSafeInteger: float => bool = "isSafeInteger"

// Dynamic durations come from content callbacks. Check the duration itself:
// adding a fractional delay to a large timestamp can round back to an integer.
let deadline = (atMs, durationMs) => {
  if !isSafeInteger(durationMs) || durationMs < 0.0 {
    None
  } else {
    let dueMs = atMs +. durationMs
    isSafeInteger(dueMs) ? Some(dueMs) : None
  }
}

type watch = {expiresMs: float, attempt: float}

type admission =
  | InvalidDeadline
  | Request({watch: option<watch>})
  | WaitForExpiry({watch: watch})
  | Expired({atMs: float})

// A sparse input can pass the whole watch. Settle at the logical deadline
// after earlier tasks, without ever issuing a request for the past.
let admit = (watch, dueMs, elapsedMs) => {
  if elapsedMs < watch.expiresMs {
    Request({watch: Some(watch)})
  } else if dueMs < watch.expiresMs {
    WaitForExpiry({watch: watch})
  } else {
    Expired({atMs: watch.expiresMs})
  }
}

let beforeRequest = (previous, timeoutMs, dueMs, elapsedMs) =>
  switch (previous, timeoutMs) {
  | (Some(watch), _) => admit(watch, dueMs, elapsedMs)
  | (None, None) => Request({watch: None})
  | (None, Some(duration)) =>
    switch deadline(dueMs, duration) {
    | None => InvalidDeadline
    | Some(expiresMs) => admit({expiresMs, attempt: 0.0}, dueMs, elapsedMs)
    }
  }

// Compare the remaining budget before adding. A valid interval can overflow
// the safe timestamp range even when the watch expires much sooner.
let watchDeadline = (watch, elapsedMs, intervalMs) =>
  if intervalMs >= watch.expiresMs -. elapsedMs {
    watch.expiresMs
  } else {
    elapsedMs +. intervalMs
  }

let requestDeadline = (elapsedMs, timeoutMs, watch) =>
  switch watch {
  | None => deadline(elapsedMs, timeoutMs)
  | Some(limit) => Some(watchDeadline(limit, elapsedMs, timeoutMs))
  }

let retryAt = (watch, dueMs, elapsedMs, intervalMs) =>
  dueMs >= watch.expiresMs ? None : Some(watchDeadline(watch, elapsedMs, intervalMs))

type timing = {dueMs: float, order: float, sequence: float}

let compare = (left, right) =>
  if left.dueMs != right.dueMs {
    Float.compare(left.dueMs, right.dueMs)
  } else if left.order != right.order {
    Float.compare(left.order, right.order)
  } else {
    Float.compare(left.sequence, right.sequence)
  }

// Settlement can enqueue a retry inside the same interval. Pick one task at
// a time, keeping the first insertion when all ordering fields tie.
let nextBefore = (tasks, elapsedMs, timing, eligible) =>
  tasks->Array.reduce(None, (best, task) => {
    let candidate = timing(task)
    if candidate.dueMs >= elapsedMs || !eligible(task) {
      best
    } else {
      switch best {
      | None => Some(task)
      | Some(previous) if compare(candidate, timing(previous)) == Ordering.less => Some(task)
      | Some(_) => best
      }
    }
  })

// A tick closes its instant after records at that timestamp can cancel work.
// Freeze the due set before running callbacks so new work waits for another input.
let atTick = (tasks, elapsedMs, timing: 'a => timing) => {
  let due = tasks->Array.filter(task => timing(task).dueMs == elapsedMs)
  due->Array.sort((left, right) => compare(timing(left), timing(right)))
  due
}
