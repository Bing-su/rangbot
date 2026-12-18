type window = {startedAtMs: float, onSelf: bool}
type timing = {collectMs: float, suppressMs: float}

let collect = (current: Null.t<window>, nowMs, onSelf, timing): window => {
  switch current->Null.toOption {
  | None => {startedAtMs: nowMs, onSelf}
  | Some(window) =>
    let age = nowMs -. window.startedAtMs
    if age >= timing.suppressMs {
      {startedAtMs: nowMs, onSelf}
    } else if onSelf && !window.onSelf && age <= timing.collectMs {
      {...window, onSelf: true}
    } else {
      window
    }
  }
}
