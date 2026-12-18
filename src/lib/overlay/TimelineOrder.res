open OverlayRows

type layoutRow = TimelineChoiceLayout.row
let entry = (layout: layoutRow) => layout.entry
@get external timeline: OverlayPreview.frame => array<item> = "timeline"
@get external timeOffset: OverlayPreview.frame => option<float> = "timeOffsetMs"

@val @scope("Number") external infinity: float = "POSITIVE_INFINITY"

let isMarker = row =>
  switch row.kind {
  | None | Some("event") => false
  | _ => true
  }

let isActive = row => row.active == Some(true)
let isRelative = row => row.relative == Some(true)

let isConfirmed = row => !isMarker(row) && !isRelative(row) && row.route != Some("unresolved")

let remaining = row => row.remainingMs->Option.getOr(infinity)

let focusRows = rows => {
  let confirmed = rows->Array.map(entry)->Array.filter(isConfirmed)
  switch confirmed->Array.get(0) {
  | None => rows
  | Some(first) =>
    let next = confirmed->Array.reduce(infinity, (next, row) => min(next, remaining(row)))
    rows->Array.map(row => {
      let current = entry(row)
      let focused = if isActive(first) {
        isActive(current)
      } else if next == infinity {
        current === first
      } else {
        current.remainingMs == Some(next) && isConfirmed(current)
      }
      focused ? {...row, focused: true} : row
    })
  }
}

let sharesCountdown = (previous, current) =>
  Option.isSome(previous.displayGroup) &&
  current.displayGroup == previous.displayGroup &&
  !isActive(current) &&
  !isActive(previous) &&
  current.route != Some("unresolved") &&
  isConfirmed(previous) &&
  Option.isSome(current.remainingMs) &&
  current.remainingMs == previous.remainingMs &&
  current.originBasis == previous.originBasis &&
  current.countdownLabel == previous.countdownLabel

let groupSimultaneousRows = rows =>
  rows->Array.mapWithIndex((row, index) =>
    switch rows->Array.get(index - 1) {
    | Some(previous) if sharesCountdown(entry(previous), entry(row)) => {
        ...row,
        sharesCountdown: true,
      }
    | _ => row
    }
  )

let isImminent = (entry, offset) =>
  OverlayCountdown.remainingTime(entry, offset)->Option.getOr(infinity) <= OverlayClock.imminentMs

let hasEntry = (predicate, item) =>
  switch OverlayRows.entry(item) {
  | Some(row) => predicate(row)
  | None => false
  }

let advanceImminent = (entries, offset) => {
  let firstChoice = entries->Array.findIndex(isChoice)
  if firstChoice == -1 {
    entries
  } else {
    let next = entries->Array.findIndex(item => hasEntry(isConfirmed, item))
    switch entries->Array.get(next)->Option.flatMap(OverlayRows.entry) {
    | Some(row) if next > firstChoice && isImminent(row, offset) =>
      let intervening = entries->Array.slice(~start=firstChoice, ~end=next)
      let blocked =
        intervening->Array.some(item => hasEntry(row => isMarker(row) && !isRelative(row), item))
      if blocked {
        entries
      } else {
        Array.flat([
          entries->Array.slice(~start=0, ~end=firstChoice),
          entries->Array.slice(~start=next, ~end=next + 1),
          intervening,
          entries->Array.slice(~start=next + 1),
        ])
      }
    | _ => entries
    }
  }
}

let activeStart = item =>
  item
  ->OverlayRows.entry
  ->Option.map(row => row.remainingMs->Option.getOr(0.0) -. row.durationMs->Option.getOr(0.0))
  ->Option.getOr(0.0)

let orderedEntries = (timeline, offset) => {
  let active = timeline->Array.filter(item => hasEntry(isActive, item))
  // Sorting the filtered array preserves the engine projection.
  active->Array.sort((left, right) => Float.compare(activeStart(left), activeStart(right)))
  let pending = timeline->Array.filter(item => !hasEntry(isActive, item))
  let standaloneOffset = item => hasEntry(row => isRelative(row) && Option.isNone(row.group), item)
  let main = pending->Array.filter(item => !standaloneOffset(item))
  Array.flat([active, advanceImminent(main, offset), pending->Array.filter(standaloneOffset)])
}

let priorityEntries = (entries, offset) => {
  let rows = entries->Array.filterMap(OverlayRows.entry)
  let active = rows->Array.filter(isActive)
  let pending = rows->Array.filter(row => !isActive(row) && isConfirmed(row))
  pending->Array.sort((left, right) => Float.compare(remaining(left), remaining(right)))
  let priority =
    pending->Array.filterWithIndex((row, index) =>
      (active->Array.length == 0 && index == 0) || isImminent(row, offset)
    )
  let nextChoice = entries->Array.findIndex(isChoice)
  let leading = nextChoice == -1 ? entries : entries->Array.slice(~start=0, ~end=nextChoice)
  let firstSelected =
    leading
    ->Array.find(item => hasEntry(row => row.route == Some("selected") && !isActive(row), item))
    ->Option.flatMap(OverlayRows.entry)
  firstSelected->Option.forEach(row => {
    if !(priority->Array.includes(row)) {
      priority->Array.push(row)
    }
  })
  active->Array.concat(priority)
}

let nextLayoutChange = (timeline, offset) =>
  timeline->Array.reduce(infinity, (edge, item) =>
    switch OverlayRows.entry(item) {
    | Some(row) if isConfirmed(row) && !isActive(row) =>
      let imminentAt = remaining(row) -. OverlayClock.imminentMs
      imminentAt > offset ? min(edge, imminentAt) : edge
    | _ => edge
    }
  )

type rowOrder = {entries: array<item>, priority: array<row>, until: float}

let orderTimeline = frame => {
  let offset = frame->timeOffset->Option.getOr(0.0)
  let timeline = timeline(frame)
  let entries = orderedEntries(timeline, offset)
  {entries, priority: priorityEntries(entries, offset), until: nextLayoutChange(timeline, offset)}
}

let emphasizeRows = rows => rows->groupSimultaneousRows->focusRows
