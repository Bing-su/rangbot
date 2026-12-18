module Canvas = OverlayCanvas
module Renderer = SurfaceRenderer
module Surface = OverlayPreview

type input = {
  checkpoint: option<Renderer.checkpoint>,
  frame: Surface.frame,
  demoFrame?: Surface.frame,
  preview: Surface.frame,
  timelinePositioning: bool,
  alertsPositioning: bool,
  previewUntil: float,
  previewSurface: Surface.surface,
}
type diagnosticStatus = SurfaceStream.diagnosticStatus

type controller = {
  update: input => unit,
  previewDiagnostic: Surface.frame => promise<diagnosticStatus>,
  measureTimeline: TimelineDelivery.signal => promise<option<TimelineDelivery.delivery>>,
  dispose: unit => unit,
}

type timer
type lifecycle = {
  mutable settings: option<Renderer.settings>,
  mutable disposed: bool,
  mutable rendering: bool,
  mutable requested: bool,
  mutable cleared: bool,
  mutable timer: option<timer>,
}
@val @scope("performance") external now: unit => float = "now"
@val @scope("Number") external infinity: float = "POSITIVE_INFINITY"
@val external setTimeout: (unit => unit, float) => timer = "setTimeout"
@val external clearTimeout: option<timer> => unit = "clearTimeout"
@module("../../host/HostClient.res.js") @scope("hostClient")
external clearOverlays: unit => unit = "clearOverlays"

let sameCheckpoint = (a, b) =>
  switch (a, b) {
  | (None, None) => true
  | (Some(a), Some(b)) => a === b
  | _ => false
  }

let createLiveSurfaceController = failed => {
  let lifecycle = {
    settings: None,
    disposed: false,
    rendering: false,
    requested: false,
    cleared: false,
    timer: None,
  }
  let render = ref(() => Promise.resolve())
  let schedule = at => {
    clearTimeout(lifecycle.timer)
    lifecycle.timer = Some(setTimeout(() => {
        render.contents()
        ->Promise.catch(_ => {
          failed()
          Promise.resolve()
        })
        ->Promise.ignore
      }, Math.max(0.0, Math.ceil(at -. now()))))
  }
  let wake = () => {
    if !lifecycle.disposed {
      lifecycle.requested = true
      if !lifecycle.rendering {
        schedule(now())
      }
    }
  }
  let meter = TimelineDelivery.createTimelineDeliveryMeter()
  let stream = SurfaceStream.createSurfaceStream(failed, Some(wake), Some(meter.recorder))
  let timeline = Renderer.createSurfaceRenderer(Surface.Timeline, stream, failed)
  let alerts = Renderer.createSurfaceRenderer(Surface.Alerts, stream, failed)

  let update = (input: input) => {
    if !lifecycle.disposed {
      // Preference changes keep using the time anchored to the current engine checkpoint.
      let snapshotAt = switch lifecycle.settings {
      | Some(settings) if sameCheckpoint(settings.current, input.checkpoint) => settings.snapshotAt
      | _ => now()
      }
      let previousLease = lifecycle.settings->Option.map(settings => settings.until)
      if input.previewUntil > 0.0 && previousLease != Some(input.previewUntil) {
        let renderer = input.previewSurface == Surface.Timeline ? timeline : alerts
        renderer.invalidate()
      }
      lifecycle.settings = Some({
        current: input.checkpoint,
        snapshotAt,
        live: input.frame,
        preview: input.preview,
        demo: input.demoFrame,
        until: input.previewUntil,
        surface: input.previewSurface,
        positions: {timeline: input.timelinePositioning, alerts: input.alertsPositioning},
      })
      wake()
    }
  }

  let previewDiagnostic = async preview => {
    let canvas = Canvas.createCanvas()
    let _ = await OverlayRenderRequest.drawDiagnostic(canvas, preview)
    if lifecycle.disposed {
      SurfaceStream.Unavailable
    } else {
      await stream.previewDiagnostic(SurfaceStream.fromElement(canvas))
    }
  }

  let sourceDeadline = (configuration: Renderer.settings, now) => {
    let sourceAt = if Renderer.sourceExpired(configuration, now) {
      if !lifecycle.cleared {
        clearOverlays()
        timeline.invalidate()
        alerts.invalidate()
      }
      lifecycle.cleared = true
      infinity
    } else {
      lifecycle.cleared = false
      configuration.snapshotAt +. Renderer.sourceLifetimeMs +. 1.0
    }
    let previewAt = configuration.until > now ? configuration.until +. 1.0 : infinity
    Math.min(sourceAt, previewAt)
  }

  let finishRender = next => {
    lifecycle.rendering = false
    if !lifecycle.disposed && (lifecycle.requested || Float.isFinite(next)) {
      let now = now()
      schedule(lifecycle.requested ? now : Math.max(now +. 1.0, next))
    }
  }

  let paint = async next => {
    try {
      await DrawOverlay.prepareOverlayFonts()
      switch lifecycle.settings {
      | Some(configuration) if !lifecycle.disposed =>
        let now = now()
        next := sourceDeadline(configuration, now)
        let current = () =>
          !lifecycle.disposed &&
          lifecycle.settings->Option.mapOr(false, settings => settings === configuration)
        let (timelineAt, alertsAt) = await Promise.all2((
          timeline.render(configuration, now, current),
          alerts.render(configuration, now, current),
        ))
        let deliveryAt = stream.deadline()->Option.getOr(infinity)
        next := Math.minMany([next.contents, timelineAt, alertsAt, deliveryAt])
      | _ => ()
      }
    } catch {
    | _ =>
      if !lifecycle.disposed {
        clearOverlays()
        failed()
      }
    }
  }
  render :=
    (
      () => {
        if lifecycle.disposed || Option.isNone(lifecycle.settings) {
          Promise.resolve()
        } else {
          lifecycle.rendering = true
          lifecycle.requested = false
          let next = ref(infinity)
          paint(next)->Promise.finally(() => finishRender(next.contents))
        }
      }
    )

  {
    update,
    previewDiagnostic,
    measureTimeline: meter.measure,
    dispose: () => {
      lifecycle.disposed = true
      meter.dispose()
      clearTimeout(lifecycle.timer)
      stream.dispose()
    },
  }
}
