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

let requestDeadline = (elapsedMs, timeoutMs, watch) =>
  switch (deadline(elapsedMs, timeoutMs), watch) {
  | (None, _) => None
  | (Some(atMs), Some(limit)) if atMs > limit.expiresMs => Some(limit.expiresMs)
  | (Some(atMs), _) => Some(atMs)
  }

// After an unsuccessful attempt, never extend the original expiry. Compare
// remaining time before adding so even a very large interval stays in range.
let retryAt = (watch, dueMs, elapsedMs, intervalMs) => {
  if dueMs >= watch.expiresMs {
    None
  } else if intervalMs >= watch.expiresMs -. elapsedMs {
    Some(watch.expiresMs)
  } else {
    Some(elapsedMs +. intervalMs)
  }
}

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
let nextBefore = (tasks, elapsedMs, timing) =>
  tasks->Array.reduce(None, (best, task) => {
    let candidate = timing(task)
    if candidate.dueMs >= elapsedMs {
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
