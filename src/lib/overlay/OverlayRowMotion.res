type row = TimelineChoiceLayout.row

type geometry = {
  mutable top: float,
  mutable left: float,
  mutable width: float,
  mutable height: float,
  opacity: float,
}
type markerChange = {label: string, at: float}
type focusChange = {from: float, at: float}
type movingRow = {
  row: row,
  from: geometry,
  target: geometry,
  at: float,
  duration: float,
  confirmationAt?: float,
  markerChange?: markerChange,
  focusChange?: focusChange,
}

type signal = {
  id: string,
  label: string,
  icon: CombatIcon.id,
  confirmedOption?: string,
  iteration?: int,
  compactLabel?: string,
  persistent?: bool,
}

type previousMarker = {label: string, opacity: float}
type shownRow = {
  ...TimelineChoiceLayout.row,
  focusAmount?: float,
  opacity?: float,
  emphasis?: float,
  previousMarker?: previousMarker,
}
external asShownRow: row => shownRow = "%identity"

type transition = {
  now: float,
  width: float,
  minimumTop: float,
  duration: float,
  reduced: bool,
  firstFrame: bool,
}

@val @scope("Math") external maximum: (float, float) => float = "max"
@val @scope("Math") external minimum: (float, float) => float = "min"
let selectionMs = 450.0
let markerMs = 300.0
let focusMs = 180.0
let smoothMs = 240.0

let durationFor = motion =>
  switch motion {
  | "none" => 0.0
  | "brief" => 180.0
  | "smooth" => smoothMs
  | "reduced" => 250.0
  | _ => 0.0
  }

let focusAmount = (moving: movingRow, now) => {
  let target = moving.row.focused == Some(true) ? 1.0 : 0.0
  switch moving.focusChange {
  | Some(change) if now < change.at +. focusMs =>
    change.from +. (target -. change.from) *. maximum(0.0, now -. change.at) /. focusMs
  | _ => target
  }
}

let focusTransition = (row: row, source, {now, duration, firstFrame}: transition) =>
  if firstFrame || duration == 0.0 {
    None
  } else {
    switch source {
    | None => row.focused == Some(true) ? Some({at: now, from: 0.0}) : None
    | Some(source) if source.row.focused == row.focused => source.focusChange
    | Some(source) => Some({at: now, from: focusAmount(source, now)})
    }
  }

let geometry = (row: row, width): geometry => {
  top: row.top,
  left: row.left->Option.getOr(0.0),
  width: row.width->Option.getOr(width),
  height: row.height,
  opacity: 1.0,
}

@val @scope("Math") external power: (float, float) => float = "pow"

let sample = ({at, duration, from, target}: movingRow, now): geometry => {
  let progress = duration == 0.0 ? 1.0 : minimum(1.0, maximum(0.0, (now -. at) /. duration))
  let eased = 1.0 -. power(1.0 -. progress, 3.0)
  {
    top: from.top +. (target.top -. from.top) *. eased,
    left: from.left +. (target.left -. from.left) *. eased,
    width: from.width +. (target.width -. from.width) *. eased,
    height: from.height +. (target.height -. from.height) *. eased,
    opacity: from.opacity +. (target.opacity -. from.opacity) *. progress,
  }
}

let hasMoved = (left: geometry, right: geometry) =>
  left.top != right.top ||
  left.left != right.left ||
  left.width != right.width ||
  left.height != right.height

let shownRow = (moving, now, fullWidth): shownRow => {
  let {top, left, width, height, opacity} = sample(moving, now)
  let emphasis = switch moving.confirmationAt {
  | Some(at) if moving.duration != 0.0 => maximum(0.0, 1.0 -. (now -. at) /. selectionMs)
  | _ => 0.0
  }
  let previousMarker = switch moving.markerChange {
  | Some({label, at}) if moving.duration > 0.0 && now -. at < markerMs =>
    Some({label, opacity: 1.0 -. (now -. at) /. markerMs})
  | _ => None
  }
  let row: shownRow = {
    ...asShownRow(moving.row),
    top,
    height,
    opacity,
    emphasis,
    ?previousMarker,
    focusAmount: focusAmount(moving, now),
  }
  if Option.isSome(moving.row.width) || width != fullWidth {
    row.left = Some(left)
    row.width = Some(width)
  }
  row
}

let retargetRow = (row: row, source, {width, now, duration, reduced, firstFrame} as transition) => {
  let target = geometry(row, width)
  let from = switch source {
  | None => {...target, opacity: firstFrame ? 1.0 : 0.0}
  | Some(source) => sample(source, now)
  }
  let confirmedCandidate =
    source->Option.mapOr(false, source => Option.isSome(source.row.optionKey)) &&
      Option.isNone(row.optionKey)
  let focusChange = focusTransition(row, source, transition)
  let confirmationAt =
    confirmedCandidate && duration > 0.0
      ? Some(now)
      : source->Option.flatMap(source => source.confirmationAt)
  let markerChange = switch source {
  | Some(source) if row.entry.kind == Some("loop") && row.entry.label != source.row.entry.label =>
    Some({label: source.row.entry.label, at: now})
  | Some(source) => source.markerChange
  | None => None
  }
  switch source {
  | Some(source)
    if duration > 0.0 &&
    source.duration > 0.0 &&
    source.target.opacity == 1.0 &&
    !hasMoved(source.target, target) => {
      ...source,
      from: {...source.from, opacity: source.from.opacity},
      row,
      ?confirmationAt,
      ?markerChange,
      ?focusChange,
    }
  | _ => {
      row,
      from: reduced ? {...target, opacity: from.opacity} : from,
      target,
      at: now,
      duration: confirmedCandidate && duration == smoothMs ? 350.0 : duration,
      ?confirmationAt,
      ?markerChange,
      ?focusChange,
    }
  }
}

let overlaps = (a: shownRow, b: shownRow, width) => {
  let left = a.left->Option.getOr(0.0)
  let other = b.left->Option.getOr(0.0)
  a.top < b.top +. b.height -. 0.01 &&
  b.top < a.top +. a.height -. 0.01 &&
  left < other +. b.width->Option.getOr(width) -. 0.01 &&
  other < left +. a.width->Option.getOr(width) -. 0.01
}

let conflicts = (rows, width, minimumTop) =>
  rows->Array.someWithIndex((row, index) =>
    row.top < minimumTop ||
      rows->Array.someWithIndex((other, i) => i < index && overlaps(row, other, width))
  )

// Settle vertical collisions first so the chosen lane can keep expanding laterally.
let settleRows = (rows, shown, {width, minimumTop, now}) => {
  let anyMoving =
    rows
    ->Map.values
    ->Array.fromIterator
    ->Array.some(moving =>
      now < moving.at +. moving.duration && hasMoved(moving.from, moving.target)
    )
  if anyMoving && conflicts(shown, width, minimumTop) {
    let settle = update =>
      shown->Array.forEach(row =>
        row.entry.id->Option.flatMap(id => rows->Map.get(id))->Option.forEach(update(row, _))
      )
    settle((row, moving) => {
      moving.from.top = moving.target.top
      row.top = moving.target.top
      moving.from.height = moving.target.height
      row.height = moving.target.height
    })
    if conflicts(shown, width, minimumTop) {
      settle((row, moving) => {
        moving.from.left = moving.target.left
        row.left = Some(moving.target.left)
        moving.from.width = moving.target.width
        row.width = Some(moving.target.width)
      })
    }
  }
}

let exitRow = (moving, now, duration, signal: option<signal>): movingRow =>
  if moving.target.opacity == 0.0 {
    moving
  } else {
    let from = sample(moving, now)
    let heading = moving.row.entry.kind == Some("option") ? signal : None
    let entry = moving.row.entry
    {
      row: {
        ...moving.row,
        focused: false,
        entry: {
          ...entry,
          active: false,
          route: "unresolved",
          label: heading->Option.mapOr(entry.label, signal => signal.label),
          icon: ?(heading->Option.mapOr(entry.icon, signal => Some(signal.icon))),
          countdownLabel: ?None,
          remaining: "",
          remainingMs: ?None,
        },
      },
      from,
      target: {...from, opacity: 0.0},
      at: now,
      duration: Option.isNone(heading) ? minimum(180.0, duration) : selectionMs,
      confirmationAt: ?(heading->Option.map(_ => now)),
    }
  }

let rowMotionActive = (moving: movingRow, at) =>
  moving.duration != 0.0 && {
      let {?focusChange, ?confirmationAt, ?markerChange, from, target} = moving
      focusChange->Option.mapOr(false, change => at < change.at +. focusMs) ||
      confirmationAt->Option.mapOr(false, start => at < start +. selectionMs) ||
      markerChange->Option.mapOr(false, change => at < change.at +. markerMs) ||
      (at < moving.at +. moving.duration &&
        (hasMoved(from, target) || from.opacity != target.opacity))
    }
