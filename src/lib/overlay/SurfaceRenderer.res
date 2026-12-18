module Canvas = OverlayCanvas
module Clock = OverlayClock
module Layout = OverlayTimelineLayout
module Motion = OverlayTimelineMotion
module Surface = OverlayPreview

type checkpoint = {sourceId: string, sequence: float, elapsedMs: float, revision: float}
type positions = {timeline: bool, alerts: bool}
type settings = {
  snapshotAt: float,
  current: option<checkpoint>,
  live: Surface.frame,
  preview: Surface.frame,
  demo: option<Surface.frame>,
  until: float,
  surface: Surface.surface,
  positions: positions,
}
type publishCheckpoint = SurfaceStream.checkpoint
type stream = SurfaceStream.stream

type clockFields = {positioning: bool, timeOffsetMs: float, renderAtMs: float}
type picked = {display: Surface.frame, checkpoint: publishCheckpoint, paused: bool, age: float}
type work = {
  display: Surface.frame,
  checkpoint: publishCheckpoint,
  paused: bool,
  viewport: option<Layout.timelineViewport>,
  plan: SurfacePlan.plan,
}
type cached = {
  key: string,
  rowKey: string,
  sourceId: string,
  preview: bool,
  refreshAt: float,
  nextFrameAt: float,
}

type options = {fps?: float}
@get external options: Surface.frame => option<options> = "timelineOptions"
type defaults = {fps: float}
@module("#src/settings/TimelinePreferences.res.js") @scope("timelineOptions")
external defaultOptions: defaults = "defaults"
@val @scope("Object")
external withClock: (dict<unit>, Surface.frame, clockFields) => Surface.frame = "assign"
@val @scope("Number") external infinity: float = "POSITIVE_INFINITY"

let sourceLifetimeMs = 3000.0

let sourceExpired = (settings: settings, now) =>
  Option.isNone(settings.current) || now -. settings.snapshotAt > sourceLifetimeMs

let selectFrame = (surface, configuration: settings, now): option<picked> => {
  let positioning = switch surface {
  | Surface.Timeline => configuration.positions.timeline
  | Surface.Alerts => configuration.positions.alerts
  }
  let preview =
    Option.isSome(configuration.demo) ||
    positioning ||
    (surface == configuration.surface && now < configuration.until)
  if !preview && sourceExpired(configuration, now) {
    None
  } else {
    let value =
      configuration.demo->Option.getOr(preview ? configuration.preview : configuration.live)
    let age = if Option.isSome(configuration.demo) {
      Clock.playbackOffset(value, now)
    } else if preview {
      0.0
    } else {
      Math.max(0.0, now -. configuration.snapshotAt)
    }
    let display = withClock(Dict.make(), value, {positioning, timeOffsetMs: age, renderAtMs: now})
    let checkpoint: publishCheckpoint = {
      sourceId: configuration.current->Option.mapOr("preview", source => source.sourceId),
      sequence: configuration.current->Option.mapOr(0.0, source => source.sequence),
      expiresMs: preview
        ? Null.null
        : Null.make(
            configuration.current->Option.mapOr(0.0, source => source.elapsedMs) +.
              sourceLifetimeMs,
          ),
      preview,
    }
    let paused =
      preview && !(value->Clock.playback->Option.mapOr(false, playback => playback.playing))
    Some({display, paused, checkpoint, age})
  }
}

type renderer = {
  invalidate: unit => unit,
  render: (settings, float, unit => bool) => promise<float>,
}

let createSurfaceRenderer = (surface, stream: stream, failed): renderer => {
  let canvas = Canvas.createCanvas()
  let drawing = Canvas.drawingCanvas(canvas)
  let cached = ref(None)
  let invalidate = () => cached := None

  let prepare = (configuration, now) =>
    selectFrame(surface, configuration, now)->Option.map(frame => {
      let viewport =
        surface == Surface.Timeline ? Some(Layout.timelineViewport(drawing, frame.display)) : None
      let motion = surface == Surface.Timeline && Motion.timelineMotionActive(drawing, now)
      let visible = viewport->Option.map(viewport => viewport.visible)
      let plan = SurfacePlan.surfacePlan(
        surface,
        frame.display,
        frame.age,
        frame.paused,
        Some(motion),
        visible,
      )
      {display: frame.display, paused: frame.paused, checkpoint: frame.checkpoint, viewport, plan}
    })

  let nextPaintAt = (work, now) =>
    switch cached.contents {
    | None => infinity
    | Some(_) if work.plan.empty || work.paused => infinity
    | Some(cached) if surface == Surface.Alerts => cached.refreshAt
    | Some(cached) if work.plan.animated || Motion.timelineMotionActive(drawing, now) =>
      cached.nextFrameAt
    | Some(cached) => Math.min(cached.refreshAt, Motion.timelineMotionDeadline(drawing))
    }

  let publish = async (work, now, pixelsChanged, current) => {
    let hadFailure = if pixelsChanged {
      let viewport = work.viewport
      await OverlayRenderRequest.draw(canvas, work.display, surface, {current, ?viewport})
    } else {
      false
    }
    if !current() {
      // A superseded draw can change the pixels even when its key returns later.
      invalidate()
      false
    } else {
      if hadFailure {
        failed()
      }
      stream.send(surface, SurfaceStream.fromElement(canvas), work.checkpoint, pixelsChanged)
      let fps =
        work.display
        ->options
        ->Option.flatMap(options => options.fps)
        ->Option.getOr(defaultOptions.fps)
      cached :=
        Some({
          key: work.plan.key,
          rowKey: work.plan.rowKey,
          sourceId: work.checkpoint.sourceId,
          preview: work.checkpoint.preview,
          refreshAt: now +. work.plan.refreshMs,
          nextFrameAt: Clock.nextTimelineFrame(
            now,
            fps,
            cached.contents->Option.map(cached => cached.nextFrameAt),
          ),
        })
      true
    }
  }

  let render = async (configuration, now, current) => {
    if !stream.ready(surface) {
      infinity
    } else {
      switch prepare(configuration, now) {
      | None =>
        invalidate()
        infinity
      | Some(work) =>
        let {plan, checkpoint} = work
        let next = now +. plan.nextChangeMs->Option.getOr(infinity)
        switch cached.contents {
        | Some(cached) if plan.animated && now < cached.nextFrameAt =>
          Math.min(next, cached.nextFrameAt)
        | previous =>
          let changed =
            plan.animated ||
            previous->Option.mapOr(true, cached =>
              cached.key != plan.key ||
              cached.rowKey != plan.rowKey ||
              cached.sourceId != checkpoint.sourceId ||
              cached.preview != checkpoint.preview
            )
          let shouldPublish =
            changed || now >= previous->Option.mapOr(infinity, cached => cached.refreshAt)
          let published = shouldPublish ? await publish(work, now, changed, current) : true
          published ? Math.min(next, nextPaintAt(work, now)) : infinity
        }
      }
    }
  }
  {render, invalidate}
}
