module Choice = TimelineChoiceLayout

type layoutFrame = OverlayPreview.frame
type context = WrapText.context

@get external font: context => string = "font"
@set external selectFont: (context, string) => unit = "font"
@get external density: layoutFrame => string = "timelineDensity"
@get external choiceOptions: OverlayRows.item => Choice.options = "options"
@get external choiceId: OverlayRows.item => string = "id"
@val @scope("Math") external ceil: float => float = "ceil"
@val @scope("Math") external maximum: (float, float) => float = "max"

type groups = Map.t<string, Choice.choice>
type geometry = {
  language: option<string>,
  decimals: string,
  timeline: array<OverlayRows.item>,
  hasIcons: bool,
  metrics: Choice.metrics,
  groups: groups,
  firstActionsHeight: float,
  stackedLabel: OverlayRows.row => option<array<string>>,
}

type choiceCache
@new external createCache: unit => choiceCache = "WeakMap"
@send external lookup: (choiceCache, context) => option<geometry> = "get"
@send external remember: (choiceCache, context, geometry) => unit = "set"
let choiceCache = createCache()

let eventLabelStart = (entry: OverlayRows.row, hasIcons) =>
  12.0 +. (hasIcons ? 23.0 : 0.0) +. (Option.isNone(entry.group) ? 0.0 : 8.0)

let eventFontSize = frame => density(frame) == "compact" ? 13 : 14

let hasCountdown = (entry: OverlayRows.row) =>
  Option.isSome(entry.remainingMs) || entry.remaining != ""

let timeColumnWidth = (context, frame, entry: OverlayRows.row) =>
  if !hasCountdown(entry) {
    12.0
  } else {
    switch (entry.countdownLabel, entry.remainingMs) {
    // Relative offsets are fixed. Keep extra digits for the longer offsets.
    | (None, Some(remaining)) if entry.relative == Some(true) && remaining < 99950.0 => 64.0
    | (None, Some(remaining)) if remaining < 999950.0 => 84.0
    | _ =>
      let previous = font(context)
      let size = Int.toString(eventFontSize(frame))
      selectFont(context, "700 " ++ size ++ "px " ++ OverlayTheme.numberFont)
      let width = WrapText.measure(context, OverlayCountdown.countdown(frame, entry)).width
      selectFont(context, previous)
      maximum(84.0, ceil(width) +. 20.0)
    }
  }

let stackedLineHeight = frame => (eventFontSize(frame) + 2)->Int.toFloat

type measuredLabel = {minimumWidth: float, mutable lines?: array<string>}
type measurement = {metrics: Choice.metrics, stackedLabel: OverlayRows.row => option<array<string>>}
type textKey = (string, bool, float, float)
@val @scope("JSON") external labelKey: textKey => string = "stringify"

let measureChoiceText = (context, frame, width, hasIcons, stride): measurement => {
  let cache = Map.make()
  let labelFont = "400 " ++ Int.toString(eventFontSize(frame)) ++ "px " ++ OverlayTheme.font
  let measure = (entry: OverlayRows.row) => {
    let marker = TimelineOrder.isMarker(entry)
    let left = eventLabelStart(entry, hasIcons)
    let padding = marker ? 46.0 : left +. timeColumnWidth(context, frame, entry)
    let key = labelKey((entry.label, marker, left, padding))
    switch cache->Map.get(key) {
    | Some(label) => label
    | None =>
      selectFont(context, marker ? "12px " ++ OverlayTheme.font : labelFont)
      let label = {minimumWidth: ceil(WrapText.measure(context, entry.label).width) +. padding}

      // Bound measurements kept across snapshots during long sessions.
      if cache->Map.size == 20_000 {
        cache->Map.clear
      }
      cache->Map.set(key, label)
      label
    }
  }
  let stackedLabel = (entry: OverlayRows.row) => {
    let measured = measure(entry)
    if measured.minimumWidth <= width {
      None
    } else {
      switch measured.lines {
      | Some(_) as lines => lines
      | None =>
        selectFont(context, labelFont)
        let available = width -. eventLabelStart(entry, hasIcons) -. 12.0
        let lines = WrapText.wrapText(context, entry.label, available, 0.0)
        measured.lines = Some(lines)
        Some(lines)
      }
    }
  }
  let metrics: Choice.metrics = {
    width,
    stride,
    minimumWidth: entry => measure(entry).minimumWidth,
    stackedHeight: entry =>
      switch stackedLabel(entry) {
      | None => stride
      | Some(lines) =>
        let countdown = hasCountdown(entry) ? 1 : 0
        6.0 +. stackedLineHeight(frame) *. Int.toFloat(lines->Array.length + countdown)
      },
  }
  {metrics, stackedLabel}
}

let measureChoices = (context, frame, width, hasIcons) => {
  let stride = density(frame) == "compact" ? 24.0 : 28.0
  let language = OverlayCountdown.language(frame)
  let decimals =
    frame->OverlayCountdown.options->Option.getOr(OverlayCountdown.timelineOptions.defaults)
  let decimals = decimals.decimals
  let timeline = TimelineOrder.timeline(frame)
  let previous = choiceCache->lookup(context)
  let sameMeasurements =
    previous->Option.filter(previous =>
      previous.metrics.width == width &&
      previous.language == language &&
      previous.decimals == decimals &&
      previous.metrics.stride == stride &&
      previous.hasIcons == hasIcons
    )
  switch sameMeasurements {
  | Some(previous) if previous.timeline === timeline => previous
  | reusable =>
    let {metrics, stackedLabel} = switch reusable {
    | None => measureChoiceText(context, frame, width, hasIcons, stride)
    | Some(previous) => {metrics: previous.metrics, stackedLabel: previous.stackedLabel}
    }
    let groups =
      timeline
      ->Array.filter(OverlayRows.isChoice)
      ->Array.map(item => (
        choiceId(item),
        Choice.prepareTimelineChoice(choiceOptions(item), metrics),
      ))
      ->Map.fromArray
    let firstActionsHeight =
      groups
      ->Map.values
      ->Array.fromIterator
      ->Array.reduce(0.0, (sum, group) => sum +. group.Choice.firstActionsHeight)
    let measured = {
      language,
      decimals,
      timeline,
      hasIcons,
      metrics,
      groups,
      firstActionsHeight,
      stackedLabel,
    }
    choiceCache->remember(context, measured)
    measured
  }
}
