type status =
  | @as("waiting") Waiting
  | @as("open") Open
  | @as("selected") Selected
  | @as("unresolved") Unresolved
  | @as("merged") Merged

type window = {openMs: float, closeMs: float}

// A clock correction never undoes a selection or reopens a closed branch.
let advance = (status, window, localMs) =>
  switch status {
  | Waiting | Open if localMs >= window.closeMs => Unresolved
  | Waiting if localMs >= window.openMs => Open
  | Waiting | Open | Selected | Unresolved | Merged => status
  }

let canSelect = (status, window, localMs) =>
  switch status {
  | Open | Selected => localMs >= window.openMs && localMs < window.closeMs
  | Waiting | Unresolved | Merged => false
  }

type evidence = Satisfied | Missing | Contradicted

// A known disagreement rules out the option even when another choice is missing.
let requirements = checks =>
  checks->Array.reduce(Satisfied, (result, check) =>
    switch (result, check) {
    | (Contradicted, _) | (_, Some(false)) => Contradicted
    | (Missing, _) | (_, None) => Missing
    | (Satisfied, Some(true)) => Satisfied
    }
  )
