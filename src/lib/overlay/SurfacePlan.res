module Rows = OverlayRows
module Choice = TimelineChoiceLayout
module Layout = OverlayTimelineLayout
module Countdown = OverlayCountdown

type frame = OverlayPreview.frame
type surfaceSize
type surfaceOpacity
type sizes = {timeline: surfaceSize, alerts: surfaceSize}
type opacities = {timeline: surfaceOpacity, alerts: surfaceOpacity}

type plan = {
  empty: bool,
  animated: bool,
  nextChangeMs: option<float>,
  refreshMs: float,
  key: string,
  rowKey: string,
}

type timer = {row: Rows.row, due: float}
type snapshot = {timers: array<timer>, key: string}
type changes = {labels: array<float>, changes: array<float>}
type timerlessAlert = {
  remainingMs: option<float>,
  countdownRemainingMs: option<float>,
  countdown: option<string>,
}
type timerlessRow = {remainingMs: option<float>}
type staticItems = {options: Choice.options}
type staticActions = {actions: array<Rows.row>}
type staticRow = {entry: Rows.row}
type timelineContent = {
  title: option<string>,
  density: string,
  options: Countdown.options,
  timelineKey: option<string>,
  paused: bool,
  missingPaths: option<string>,
  minimumTop: option<float>,
  seconds: option<float>,
  labels: array<float>,
  signals: option<array<OverlayRowMotion.signal>>,
  completed: array<(string, string)>,
  phase: option<string>,
  origin: option<float>,
}
type keyData<'content> = {
  empty: bool,
  positioning: option<bool>,
  size: surfaceSize,
  opacity: surfaceOpacity,
  scale: float,
  style: OverlayTheme.style,
  maximumHeight: option<float>,
  language: option<string>,
  content: 'content,
}

@val @scope("Number") external infinity: float = "POSITIVE_INFINITY"
@val @scope("JSON") external encode: 'a => string = "stringify"
@val @scope("Object") external copy: (dict<unit>, 'source, 'patch) => 'source = "assign"
@get external scale: frame => float = "scale"
@get external density: frame => string = "timelineDensity"
@get external maximumHeight: frame => option<float> = "maximumHeight"
@get external sizes: frame => sizes = "surfaceSizes"
@get external opacities: frame => opacities = "surfaceOpacity"

external rowItems: array<Rows.row> => array<Rows.item> = "%identity"
external entryItem: Rows.row => Rows.item = "%identity"

let finish = (surface, frame, paused, empty, animated, changes, content, rowKey): plan => {
  let sizes = sizes(frame)
  let opacities = opacities(frame)
  let (size, opacity) = switch surface {
  | OverlayPreview.Timeline => (sizes.timeline, opacities.timeline)
  | OverlayPreview.Alerts => (sizes.alerts, opacities.alerts)
  }
  {
    empty,
    animated,
    nextChangeMs: changes->Array.some(Float.isFinite) ? Some(Math.minMany(changes)) : None,
    // A paused training window renews its lease. One-shot samples stay idle.
    refreshMs: empty || (paused && frame->OverlayClock.playback->Option.isNone) ? infinity : 1000.0,
    rowKey,
    key: encode({
      empty,
      positioning: OverlayTimelineMotion.positioning(frame),
      size,
      opacity,
      scale: scale(frame),
      style: OverlayTheme.style(frame),
      maximumHeight: maximumHeight(frame),
      language: Countdown.language(frame),
      content,
    }),
  }
}

let alertPlan = (frame, age, paused) => {
  let alerts =
    frame
    ->OverlayVisibility.alerts
    ->Array.filter(alert =>
      alert->OverlayVisibility.remaining->Option.mapOr(true, remaining => remaining > age)
    )
  let changes = if paused {
    []
  } else {
    let expirations =
      alerts->Array.filterMap(alert =>
        alert->OverlayVisibility.remaining->Option.map(remaining => remaining -. age)
      )
    let countdownActive =
      alerts->Array.some(alert =>
        alert->Countdown.alertRemaining->Option.mapOr(false, remaining => remaining > age)
      )
    if countdownActive {
      expirations->Array.push(100.0)
    }
    expirations
  }
  let language = Countdown.language(frame)
  let content = alerts->Array.map(alert => {
    let patch: timerlessAlert = {
      remainingMs: None,
      countdownRemainingMs: None,
      countdown: Countdown.alertCountdown(alert, age, language),
    }
    copy(Dict.make(), alert, patch)
  })
  finish(
    OverlayPreview.Alerts,
    frame,
    paused,
    alerts->Array.length == 0,
    false,
    changes,
    content,
    "",
  )
}

let staticEntry = (row: Rows.row) =>
  row.relative == Some(true) ? row : copy(Dict.make(), row, ({remainingMs: None}: timerlessRow))

let staticItem = item =>
  switch Rows.entry(item) {
  | Some(row) => staticEntry(row)->entryItem
  | None =>
    let options =
      Layout.lanes(item)->Array.map((option: Choice.optionRow) =>
        copy(
          Dict.make(),
          option,
          ({actions: option.actions->Array.map(staticEntry)}: staticActions),
        )
      )
    copy(Dict.make(), item, ({options: options}: staticItems))
  }

let indexTimeline = (items, visible): snapshot => {
  let actions = items->Array.flatMap(item =>
    switch Rows.entry(item) {
    | Some(row) => [row]
    | None => Layout.lanes(item)->Array.flatMap((option: Choice.optionRow) => option.actions)
    }
  )
  let timers = actions->Array.filterMap((row: Rows.row) =>
    switch row.remainingMs {
    | Some(due) if row.relative != Some(true) => Some({row, due})
    | _ => None
    }
  )
  // Ticking values are compared at display precision; relative offsets are fixed labels.
  let key = switch visible {
  | Some(visible: Layout.visible) =>
    let rows =
      visible.rows->Array.map((row: Choice.row) =>
        copy(Dict.make(), row, ({entry: staticEntry(row.entry)}: staticRow))
      )
    encode((visible.hasIcons, rows))
  | None => encode((None, items->Array.map(staticItem)))
  }
  {timers, key}
}

let snapshots = WeakMap.make()

let timelineSnapshot = (frame, visible) => {
  let entries = switch visible {
  | Some(visible: Layout.visible) => visible.entries->rowItems
  | None => TimelineOrder.timeline(frame)
  }
  switch snapshots->WeakMap.get(entries) {
  | Some(snapshot) => snapshot
  | None =>
    let snapshot = indexTimeline(entries, visible)
    snapshots->WeakMap.set(entries, snapshot)->WeakMap.ignore
    snapshot
  }
}

let countdownChanges = (snapshot, options, titled, age, elapsed, layoutDeadline): changes => {
  let labels = []
  let next = ref(titled ? 1000.0 -. Float.mod(elapsed, 1000.0) : infinity)
  snapshot.timers->Array.forEach(({due, row}) => {
    let remaining = Math.max(0.0, due -. age)
    let {value, decimals, delay} = Countdown.countdownStep(remaining, options)
    labels->Array.pushMany([value, Int.toFloat(decimals)])
    if remaining != 0.0 {
      next := Math.min(next.contents, Math.max(1.0, delay))
      switch Countdown.progressRange(row, options) {
      | Some(range) if remaining > range => next := Math.min(next.contents, remaining -. range)
      | _ => ()
      }
    }
  })
  {labels, changes: [Math.min(next.contents, layoutDeadline -. age)]}
}

let completionLabels = (status: option<OverlayTimelineStatus.status>) =>
  status->Option.mapOr([], status =>
    status.completed->Dict.toArray->Array.map(((id, item)) => (id, item.label))
  )

let timelinePlan = (frame, age, paused, motion, visible) => {
  let empty = OverlayVisibility.timelineEmpty(frame)
  let options = frame->Countdown.options->Option.getOr(Countdown.timelineOptions.defaults)
  let elapsed = frame->TimelinePaint.elapsedMs->Option.getOr(0.0) +. age
  let snapshot = timelineSnapshot(frame, visible)
  let animated =
    !paused &&
    !empty &&
    (motion ||
    snapshot.timers->Array.some(({due, row}) =>
      due > age && due -. age <= Countdown.progressRange(row, Some(options))->Option.getOr(0.0)
    ))
  let title = TimelinePaint.title(frame)
  // An active animation already advances the display every frame.
  let {labels, changes} = if paused || empty || animated {
    {labels: paused ? snapshot.timers->Array.map(timer => timer.due -. age) : [], changes: []}
  } else {
    let layoutDeadline = visible->Option.mapOr(infinity, visible => visible.until)
    countdownChanges(snapshot, Some(options), Option.isSome(title), age, elapsed, layoutDeadline)
  }
  let status = TimelinePaint.status(frame)
  let content: timelineContent = {
    title,
    density: density(frame),
    options,
    timelineKey: OverlayPreview.timelineKey(frame),
    paused,
    missingPaths: visible->Option.flatMap(visible => visible.missingPaths),
    minimumTop: visible->Option.map(visible => visible.minimumTop),
    seconds: Option.isNone(title) || empty ? None : Some(Math.floor(elapsed /. 1000.0)),
    labels,
    signals: status->Option.map(status => status.signals),
    completed: completionLabels(status),
    phase: status->Option.flatMap(status => status.phase),
    origin: status->Option.flatMap(status => status.originMs),
  }
  finish(OverlayPreview.Timeline, frame, paused, empty, animated, changes, content, snapshot.key)
}

type planner = (
  OverlayPreview.surface,
  OverlayPreview.frame,
  float,
  bool,
  option<bool>,
  option<OverlayTimelineLayout.visible>,
) => plan

let surfacePlan: planner = (surface, frame, age, paused, motion, visible) =>
  switch surface {
  | OverlayPreview.Timeline =>
    timelinePlan(frame, age, paused, motion->Option.getOr(false), visible)
  | OverlayPreview.Alerts => alertPlan(frame, age, paused)
  }
