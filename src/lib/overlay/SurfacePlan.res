module Rows = OverlayRows
module Choice = TimelineChoiceLayout
module Layout = OverlayTimelineLayout
module Countdown = OverlayCountdown

type frame = OverlayPreview.frame
type surfaceSize = SurfacePosition.size
type surfaceOpacity = SurfacePosition.opacity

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
type timelineContent = {
  title: option<string>,
  density: OverlayFrame.density,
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

@val @scope("JSON") external encode: 'a => string = "stringify"
@val @scope("Object") external copy: (dict<unit>, 'source, 'patch) => 'source = "assign"

let finish = (
  surface,
  frame: OverlayFrame.t,
  paused,
  empty,
  animated,
  changes,
  content,
  rowKey,
): plan => {
  let sizes = frame.OverlayFrame.surfaceSizes
  let opacities = frame.OverlayFrame.surfaceOpacity
  let (size, opacity) = switch surface {
  | OverlayPreview.Timeline => (sizes.timeline, opacities.timeline)
  | OverlayPreview.Alerts => (sizes.alerts, opacities.alerts)
  }
  {
    empty,
    animated,
    nextChangeMs: changes->Array.some(Float.isFinite) ? Some(Math.minMany(changes)) : None,
    // A paused training window renews its lease. One-shot samples stay idle.
    refreshMs: empty || (paused && frame.OverlayFrame.playback->Option.isNone)
      ? Float.Constants.positiveInfinity
      : 1000.0,
    rowKey,
    key: encode({
      empty,
      positioning: frame.OverlayFrame.positioning,
      size,
      opacity,
      scale: frame.OverlayFrame.scale,
      style: frame.OverlayFrame.style,
      maximumHeight: frame.OverlayFrame.maximumHeight,
      language: frame.OverlayFrame.language,
      content,
    }),
  }
}

let alertPlan = (frame, age, paused) => {
  let alerts =
    frame.OverlayFrame.alerts->Array.filter(alert =>
      alert.OverlayFrame.remainingMs->Option.mapOr(true, remaining => remaining > age)
    )
  let changes = if paused {
    []
  } else {
    let expirations =
      alerts->Array.filterMap(alert =>
        alert.OverlayFrame.remainingMs->Option.map(remaining => remaining -. age)
      )
    let countdownActive =
      alerts->Array.some(alert =>
        alert.OverlayFrame.countdownRemainingMs->Option.mapOr(false, remaining => remaining > age)
      )
    if countdownActive {
      expirations->Array.push(100.0)
    }
    expirations
  }
  let language = frame.OverlayFrame.language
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

let staticEntry = (row: Rows.row) => row.relative == Some(true) ? row : {...row, remainingMs: ?None}

let staticItem = item =>
  switch item {
  | Rows.Entry(row) => Rows.Entry(staticEntry(row))
  | Choice(choice) =>
    let options = choice.options->Array.map(option => {
      ...option,
      actions: option.actions->Array.map(staticEntry),
    })
    Choice({...choice, options})
  }

let indexTimeline = (actions, key): snapshot => {
  let timers = actions->Array.filterMap((row: Rows.row) =>
    switch row.remainingMs {
    | Some(due) if row.relative != Some(true) => Some({row, due})
    | _ => None
    }
  )
  {timers, key}
}

let indexVisible = (visible: Layout.visible) => {
  let rows = visible.rows->Array.map((row: Choice.row) => {...row, entry: staticEntry(row.entry)})
  indexTimeline(visible.entries, encode((visible.hasIcons, rows)))
}

let indexAll = items => {
  let actions = items->Array.flatMap(item =>
    switch item {
    | Rows.Entry(row) => [row]
    | Choice({options}) => options->Array.flatMap(option => option.actions)
    }
  )
  indexTimeline(actions, encode((None, items->Array.map(staticItem))))
}

let cachedIndex = index => {
  let snapshots = WeakMap.make()
  entries =>
    switch snapshots->WeakMap.get(entries) {
    | Some(snapshot) => snapshot
    | None =>
      let snapshot = index(entries)
      snapshots->WeakMap.set(entries, snapshot)->WeakMap.ignore
      snapshot
    }
}

// Ticking values are compared at display precision; relative offsets are fixed labels.
let visibleSnapshot = cachedIndex(indexVisible)
let fullSnapshot = cachedIndex(indexAll)
let timelineSnapshot = (frame: frame, visible) =>
  switch visible {
  | Some(layout) => visibleSnapshot(layout)
  | None => fullSnapshot(frame.timeline)
  }

let countdownChanges = (snapshot, options, titled, age, elapsed, layoutDeadline): changes => {
  let labels = []
  let next = ref(titled ? 1000.0 -. Float.mod(elapsed, 1000.0) : Float.Constants.positiveInfinity)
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
  let options = frame.OverlayFrame.timelineOptions->Option.getOr(TimelinePreferences.defaults)
  let elapsed = frame.OverlayFrame.elapsedMs->Option.getOr(0.0) +. age
  let snapshot = timelineSnapshot(frame, visible)
  let animated =
    !paused &&
    !empty &&
    (motion ||
    snapshot.timers->Array.some(({due, row}) =>
      due > age && due -. age <= Countdown.progressRange(row, Some(options))->Option.getOr(0.0)
    ))
  let title = frame.OverlayFrame.title
  // An active animation already advances the display every frame.
  let {labels, changes} = if paused || empty || animated {
    {labels: paused ? snapshot.timers->Array.map(timer => timer.due -. age) : [], changes: []}
  } else {
    let layoutDeadline =
      visible->Option.mapOr(Float.Constants.positiveInfinity, visible => visible.until)
    countdownChanges(snapshot, Some(options), Option.isSome(title), age, elapsed, layoutDeadline)
  }
  let status = frame.OverlayFrame.timelineStatus
  let content: timelineContent = {
    title,
    density: frame.OverlayFrame.timelineDensity,
    options,
    timelineKey: frame.OverlayFrame.timelineKey,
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
