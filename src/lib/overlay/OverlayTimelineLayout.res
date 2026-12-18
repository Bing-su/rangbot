module Choice = TimelineChoiceLayout
module Rows = OverlayRows

type geometry = OverlayTimelineMeasure.geometry
type frame = OverlayPreview.frame
type timelineStatus = {gapLabel: string}
type settings = {history: int}
type size = {width: float, height: float}
type dimensions = {timeline: size}

@get external title: frame => option<string> = "title"
@get external status: frame => option<timelineStatus> = "timelineStatus"
@get external language: frame => option<string> = "language"
@get external positioning: frame => option<bool> = "positioning"
@get external options: frame => option<settings> = "timelineOptions"
@get external timeOffset: frame => option<float> = "timeOffsetMs"
@get external scalePercent: frame => float = "scale"
@get external maximumHeight: frame => option<float> = "maximumHeight"
@get external sizes: frame => dimensions = "surfaceSizes"
@get external id: Rows.item => string = "id"
@get external lanes: Rows.item => Choice.options = "options"

@module("#src/settings/TimelinePreferences.res.js") @scope("timelineOptions")
external defaultSettings: settings = "defaults"

@val @scope("Math") external minimum: (float, float) => float = "min"
@val @scope("Math") external maximum: (float, float) => float = "max"
@val @scope("Math") external floor: float => float = "floor"
@val @scope("Number") external infinity: float = "POSITIVE_INFINITY"

let pastRowHeight = 18.0
let nowLineHeight = 18.0
let nowThreshold = 220.0
let bottomPadding = 8.0

type reservations = Map.t<Rows.row, float>
type layout = {
  rows: array<Choice.row>,
  mutable top: float,
  mutable ordinal: int,
  mutable hidden: int,
  mutable priorityHeight: float,
  mutable choiceHeight: float,
  contentLimit: float,
}
type header = {
  headerBottom: float,
  reservations: reservations,
  height: float,
  limit: float,
  top: float,
  showNow: bool,
  pastSlots: int,
}
type visible = {
  rows: array<Choice.row>,
  headerBottom: float,
  pastSlots: int,
  showNow: bool,
  minimumTop: float,
  hasIcons: bool,
  entries: array<Rows.row>,
  until: float,
  mutable missingPaths?: string,
}

let rowHeight = (entry: Rows.row, ordinal, stride) => {
  if TimelineOrder.isMarker(entry) {
    22.0
  } else {
    stride +. (entry.relative != Some(true) && ordinal < 2 ? 4.0 : 0.0)
  }
}

let groupGap = entry => Option.isSome(entry.Rows.group) ? 6.0 : 0.0
let priorityRowHeight = (entry, ordinal, stride) =>
  rowHeight(entry, ordinal, stride) +. groupGap(entry)

let reservePriorityRows = (entries, stride, available) => {
  let reservations = Map.make()
  let height = ref(0.0)
  let shown = ref(0)
  entries->Array.forEach(entry => {
    let required = priorityRowHeight(entry, shown.contents, stride)
    if height.contents +. required > available {
      reservations->Map.set(entry, 0.0)
    } else {
      reservations->Map.set(entry, required)
      height := height.contents +. required
      shown := shown.contents + 1
    }
  })
  (reservations, height.contents)
}

let beginLayout = (hasTitle, top, limit, priorityHeight, choiceHeight) => {
  let freeAfterPriority = limit -. top -. priorityHeight
  // A titled timeline can show its omission count in the header.
  let overflow =
    !hasTitle && choiceHeight > freeAfterPriority && freeAfterPriority >= Choice.choiceHeaderHeight
      ? Choice.choiceHeaderHeight
      : 0.0
  {
    rows: [],
    top,
    ordinal: 0,
    hidden: 0,
    priorityHeight,
    choiceHeight,
    contentLimit: limit -. overflow,
  }
}

let appendChoice = (layout: layout, group: Choice.choice, metrics, allocation) => {
  layout.choiceHeight = layout.choiceHeight -. group.firstActionsHeight
  let space = maximum(0.0, layout.contentLimit -. layout.top -. layout.priorityHeight)
  // Reserve first actions for later groups before spending spare height on deeper rows.
  let available = allocation->Option.getOr(space -. layout.choiceHeight)
  let choice = Choice.timelineChoiceLayout(group, layout.top, available, metrics)
  choice.rows->Array.forEach(row => layout.rows->Array.push(row))
  layout.top = choice.bottom
  layout.hidden = layout.hidden + choice.hidden
}

let appendEntry = (layout: layout, entry, stride, priority) => {
  if priority != Some(0.0) {
    let height =
      priority->Option.mapOr(rowHeight(entry, layout.ordinal, stride), reserved =>
        reserved -. groupGap(entry)
      )
    let group = entry.Rows.group
    let previous =
      layout.rows->Array.get(layout.rows->Array.length - 1)->Option.flatMap(row => row.entry.group)
    let gap = Option.isSome(group) && group != previous ? 6.0 : 0.0
    let top = layout.top +. gap
    layout.priorityHeight = layout.priorityHeight -. priority->Option.getOr(0.0)
    let rowLimit =
      layout.contentLimit -.
      layout.priorityHeight -. (Option.isNone(priority) ? layout.choiceHeight : 0.0)
    if top +. height <= rowLimit {
      layout.rows->Array.push({entry, top, height, ordinal: layout.ordinal})
      layout.top = top +. height
      if !TimelineOrder.isMarker(entry) && entry.relative != Some(true) {
        layout.ordinal = layout.ordinal + 1
      }
    }
  }
}

let finishLayout = (layout: layout, limit) =>
  if layout.hidden == 0 {
    None
  } else {
    let missing = "… (+" ++ Int.toString(layout.hidden) ++ ")"
    if layout.top +. Choice.choiceHeaderHeight <= limit {
      layout.rows->Array.push({
        entry: {kind: "truncated", label: missing, remaining: ""},
        top: layout.top,
        height: Choice.choiceHeaderHeight,
        ordinal: layout.ordinal,
      })
      None
    } else {
      Some(missing)
    }
  }

let timeGap = (previous: Choice.row, next: Choice.row) => {
  if (
    Option.isSome(previous.width) ||
    Option.isSome(next.width) ||
    !TimelineOrder.isConfirmed(previous.entry) ||
    !TimelineOrder.isConfirmed(next.entry) ||
    previous.entry.active == Some(true) ||
    next.entry.active == Some(true)
  ) {
    None
  } else {
    let gap =
      next.entry.remainingMs->Option.getOr(0.0) -. previous.entry.remainingMs->Option.getOr(0.0)
    gap >= 8000.0 ? Some(gap) : None
  }
}

let addTimeGap = (rows: array<Choice.row>, frame, limit) => {
  let height = 18.0
  switch (status(frame), rows->Array.get(rows->Array.length - 1)) {
  | (Some(status), Some(last)) if last.top +. last.height +. height <= limit =>
    let rec insert = index =>
      switch (rows->Array.get(index - 1), rows->Array.get(index)) {
      | (Some(previous), Some(next)) =>
        switch timeGap(previous, next) {
        | None => insert(index + 1)
        | Some(gap) =>
          let language = frame->language->Option.getOr("en")
          let time = OverlayCountdown.formatNumber(language, gap /. 1000.0, 0)
          let label = status.gapLabel->String.replace("{time}", time)
          let inserted: Choice.row = {
            entry: {kind: "gap", label, remaining: ""},
            top: next.top,
            height,
            ordinal: next.ordinal,
          }
          let following =
            rows->Array.slice(~start=index)->Array.map(row => {...row, top: row.top +. height})
          Array.flat([rows->Array.slice(~start=0, ~end=index), [inserted], following])
        }
      | _ => rows
      }
    insert(1)
  | _ => rows
  }
}

let placeRows = (
  layout: layout,
  geometry: geometry,
  order: TimelineOrder.rowOrder,
  reservations,
) => {
  let free = layout.contentLimit -. layout.top -. layout.priorityHeight
  let groups = geometry.groups
  let allocations =
    groups->Map.size > 1 && free < layout.choiceHeight
      ? Some(Choice.allocateChoices(groups->Map.values, free))
      : None
  order.entries->Array.forEach(entry =>
    switch Rows.entry(entry) {
    | Some(entry) =>
      appendEntry(layout, entry, geometry.metrics.stride, reservations->Map.get(entry))
    | None =>
      groups
      ->Map.get(id(entry))
      ->Option.forEach(group => {
        let allocation =
          allocations->Option.map(allocations => allocations->Map.get(group)->Option.getOr(0.0))
        appendChoice(layout, group, geometry.metrics, allocation)
      })
    }
  )
  layout
}

let reserveHeader = (
  frame,
  maximumHeight,
  geometry: geometry,
  order: TimelineOrder.rowOrder,
): header => {
  let {metrics, firstActionsHeight} = geometry
  let {stride} = metrics
  let limit = maximumHeight -. bottomPadding
  let hasTitle = title(frame)->Option.isSome
  let first = order.priority->Array.get(0)
  let firstHeight = first->Option.mapOr(0.0, entry => priorityRowHeight(entry, 0, stride))
  let headerBottom = hasTitle ? maximum(38.0, minimum(44.0, limit -. firstHeight)) : 6.0
  let (reservations, height) = reservePriorityRows(order.priority, stride, limit -. headerBottom)
  let history =
    frame->options->Option.mapOr(defaultSettings.history, options => options.history)->Int.toFloat
  let base: header = {
    headerBottom,
    reservations,
    height,
    limit,
    top: headerBottom,
    showNow: false,
    pastSlots: 0,
  }
  if (
    status(frame)->Option.isNone || positioning(frame) == Some(true) || maximumHeight < nowThreshold
  ) {
    base
  } else {
    // Near the threshold the extra header must preserve rows that would otherwise be visible.
    let protectedHeight = if (
      maximumHeight < nowThreshold +. nowLineHeight +. history *. pastRowHeight
    ) {
      let baselineLimit = nowThreshold -. bottomPadding
      let (reserved, baselineHeight) = reservePriorityRows(
        order.priority,
        stride,
        baselineLimit -. headerBottom,
      )
      let layout = beginLayout(
        hasTitle,
        headerBottom,
        baselineLimit,
        baselineHeight,
        firstActionsHeight,
      )
      let placed = placeRows(layout, geometry, order, reserved)
      maximum(height, placed.top -. headerBottom)
    } else {
      height
    }
    let afterNow = limit -. headerBottom -. nowLineHeight
    if afterNow < protectedHeight {
      base
    } else {
      let reserved = maximum(protectedHeight, height +. firstActionsHeight)
      let slots = floor((afterNow -. reserved) /. pastRowHeight)
      let pastSlots = maximum(0.0, minimum(history, slots))
      {
        ...base,
        showNow: true,
        pastSlots: Float.toInt(pastSlots),
        top: headerBottom +. nowLineHeight +. pastSlots *. pastRowHeight,
      }
    }
  }
}

let visibleRows = (frame, maximumHeight, geometry): visible => {
  let order = TimelineOrder.orderTimeline(frame)
  let reserved = reserveHeader(frame, maximumHeight, geometry, order)
  let layout = placeRows(
    beginLayout(
      title(frame)->Option.isSome,
      reserved.top,
      reserved.limit,
      reserved.height,
      geometry.firstActionsHeight,
    ),
    geometry,
    order,
    reserved.reservations,
  )
  let missing = finishLayout(layout, reserved.limit)
  let rows = reserved.showNow ? addTimeGap(layout.rows, frame, reserved.limit) : layout.rows
  let visible: visible = {
    rows: TimelineOrder.emphasizeRows(rows),
    headerBottom: reserved.headerBottom,
    pastSlots: reserved.pastSlots,
    showNow: reserved.showNow,
    minimumTop: reserved.top,
    hasIcons: geometry.hasIcons,
    entries: rows->Array.map(row => row.entry),
    until: order.until,
  }
  missing->Option.forEach(missing => visible.missingPaths = Some(missing))
  visible
}

type layoutKey = (float, bool, option<bool>, option<string>, option<string>, option<int>)
type cached = {key: string, from: float, until: float, layout: visible}
type cache
@new external makeCache: unit => cache = "WeakMap"
@send external get: (cache, geometry) => option<cached> = "get"
@send external set: (cache, geometry, cached) => unit = "set"
@val @scope("JSON") external keyFor: layoutKey => string = "stringify"
let layoutCache = makeCache()

let layoutFor = (frame, maximumHeight, geometry) => {
  let offset = frame->timeOffset->Option.getOr(0.0)
  let key = keyFor((
    maximumHeight,
    title(frame)->Option.isSome,
    positioning(frame),
    language(frame),
    status(frame)->Option.map(status => status.gapLabel),
    options(frame)->Option.map(options => options.history),
  ))
  switch layoutCache->get(geometry) {
  | Some(cached) if cached.key == key && offset >= cached.from && offset < cached.until =>
    cached.layout
  | _ =>
    let layout = visibleRows(frame, maximumHeight, geometry)
    layoutCache->set(geometry, {key, from: offset, until: layout.until, layout})
    layout
  }
}

type timelineViewport = {
  scale: float,
  width: float,
  height: float,
  hasIcons: bool,
  geometry: option<geometry>,
  visible: visible,
}

let containsIcon = entry =>
  switch Rows.entry(entry) {
  | Some(entry) => !TimelineOrder.isMarker(entry) && Option.isSome(entry.icon)
  | None =>
    lanes(entry)->Array.some(option =>
      option.Choice.actions->Array.some(row => Option.isSome(row.icon))
    )
  }

let timelineViewport = (canvas, frame): timelineViewport => {
  let scale = scalePercent(frame) /. 100.0
  let size = sizes(frame).timeline
  let width = size.width /. scale
  let maximumHeight = minimum(
    frame->maximumHeight->Option.getOr(1600.0 /. scale),
    size.height /. scale,
  )
  let height = OverlayVisibility.timelineEmpty(frame) ? 1.0 : maximumHeight
  let measure = OverlayCanvas.measureContext(canvas)
  let hasIcons = TimelineOrder.timeline(frame)->Array.some(containsIcon)
  let geometry =
    height == 1.0
      ? None
      : measure->Option.map(context =>
          OverlayTimelineMeasure.measureChoices(context, frame, width, hasIcons)
        )
  let visible = switch geometry {
  | Some(geometry) => layoutFor(frame, maximumHeight, geometry)
  | None => {
      rows: [],
      entries: [],
      until: infinity,
      minimumTop: 0.0,
      hasIcons: false,
      headerBottom: 0.0,
      pastSlots: 0,
      showNow: false,
    }
  }
  {scale, width, height, hasIcons, geometry, visible}
}
