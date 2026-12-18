type interval

@val @scope("performance")
external now: unit => float = "now"

@val
external setInterval: (unit => unit, int) => interval = "setInterval"

@val
external clearInterval: interval => unit = "clearInterval"

type port = {
  prepare: unit => promise<unit>,
  resetDemo: SummerfordScenario.scene => unit,
  project: (TrainingPlayback.sample, bool, unit => unit) => OverlayPreview.frame,
  onFrame: option<OverlayPreview.frame> => unit,
  listenPreview: (bool => unit) => unit => unit,
  canPost: unit => bool,
  acquirePreview: unit => bool,
  releasePreview: unit => bool,
  onReleaseFailed: unit => unit,
  cancelAudio: unit => unit,
  cancelOwnedAudio: unit => unit,
  diagramGuidance: OverlayPreview.frame => string,
  width: (OverlayPreview.frame, OverlayPreview.surface) => float,
  openPainter: (
    OverlayPreview.canvas,
    OverlayPreview.surface,
    bool => unit,
  ) => OverlayPreview.painter,
}

type icons = {
  timer: BaseTabs.element,
  play: BaseTabs.element,
  pause: BaseTabs.element,
  restart: BaseTabs.element,
}

module Button = {
  @module("@base-ui/react/button") @react.component
  external make: (
    ~render: React.element,
    ~disabled: bool,
    ~className: string,
    ~onClick: unit => unit,
    ~children: React.element,
  ) => React.element = "Button"
}

type display = {playback: TrainingPlayback.state, frame: option<OverlayPreview.frame>}

let buttonStyle = "inline-flex items-center justify-center rounded-md text-sm font-medium outline-none focus-visible:ring-2 focus-visible:ring-ring disabled:pointer-events-none disabled:opacity-50"

@react.component
let make = (~port: port, ~label: string => string, ~contentLanguage: string, ~icons: icons) => {
  let playback = React.useRef(TrainingPlayback.initial)
  let latest = React.useRef(port)
  let leaseAt = React.useRef(None)
  let mounted = React.useRef(false)
  let (prepared, setPrepared) = React.useState(() => false)
  let (failed, setFailed) = React.useState(() => false)
  let (display, setDisplay) = React.useState(() => {
    playback: TrainingPlayback.initial,
    frame: None,
  })

  React.useLayoutEffect1(() => {
    latest.current = port
    None
  }, [port])

  let reportFailure = () => {
    if mounted.current {
      setFailed(_ => true)
    }
  }

  let publish = (next: TrainingPlayback.state, announce) => {
    playback.current = next
    let runId = next.sample.runId
    let frame = latest.current.project(next.sample, announce, () => {
      if playback.current.sample.runId == runId && TrainingPlayback.active(playback.current) {
        reportFailure()
      }
    })
    latest.current.onFrame(Some(frame))
    setDisplay(_ => {playback: next, frame: Some(frame)})
  }

  let renew = at => {
    if leaseAt.current->Option.isSome || latest.current.canPost() {
      leaseAt.current = Some(at)
      if !latest.current.acquirePreview() {
        reportFailure()
      }
    }
  }

  let stop = (~updateDisplay: bool) => {
    if TrainingPlayback.active(playback.current) {
      let stopped = TrainingPlayback.stop(playback.current)
      playback.current = stopped
      latest.current.onFrame(None)
      latest.current.cancelOwnedAudio()
      if leaseAt.current->Option.isSome {
        leaseAt.current = None
        if !latest.current.releasePreview() {
          reportFailure()
          latest.current.onReleaseFailed()
        }
      }
      if updateDisplay {
        setDisplay(_ => {playback: stopped, frame: None})
      }
    }
  }

  let restart = scene => {
    latest.current.cancelAudio()
    latest.current.resetDemo(scene)
    setFailed(_ => false)
    let at = now()
    publish(TrainingPlayback.start(playback.current, scene, at), false)
    // Acquire both windows before the native renderer delivers the first sample.
    renew(at)
  }

  let toggle = () => {
    let state = playback.current
    if TrainingPlayback.needsRestart(state) {
      restart(state.scene)
    } else {
      publish(TrainingPlayback.toggle(state, now()), state.sample.playing)
    }
  }

  React.useLayoutEffect0(() => {
    mounted.current = true
    let disposed = ref(false)
    let stopPreview = latest.current.listenPreview(ok => {
      if TrainingPlayback.active(playback.current) && !ok {
        reportFailure()
      }
    })
    latest.current.prepare()
    ->Promise.thenResolve(() => {
      if !disposed.contents {
        setPrepared(_ => true)
      }
    })
    ->Promise.catch(_ => {
      if !disposed.contents {
        reportFailure()
      }
      Promise.resolve()
    })
    ->ignore
    let timer = setInterval(() => {
      let state = playback.current
      if TrainingPlayback.active(state) {
        let at = now()
        let expired = switch leaseAt.current {
        | Some(previous) => at -. previous >= 2000.0
        | None => true
        }
        if expired {
          renew(at)
        }
        publish(TrainingPlayback.advance(state, at), state.sample.playing)
      }
    }, 100)
    Some(
      () => {
        disposed := true
        mounted.current = false
        clearInterval(timer)
        stopPreview()
        stop(~updateDisplay=false)
      },
    )
  })

  let state = display.playback
  let playing = state.sample.playing
  let toggleLabel = label(playing ? "training.pause" : "training.play")
  let restartLabel = label("training.restart")
  <section className="space-y-3 border-t pt-4">
    <h2 className="text-sm font-medium"> {React.string(label("training.title"))} </h2>
    <p className="text-sm text-muted-foreground"> {React.string(label("training.help"))} </p>
    <div className="flex flex-wrap items-center gap-x-4 gap-y-1 text-sm">
      <div className="flex flex-wrap items-center gap-x-4 gap-y-1" role="status">
        <span> {React.string(label(TrainingPlayback.modeKey(state.mode)))} </span>
        {if TrainingPlayback.active(state) {
          <>
            <strong> {React.string(label("training.active"))} </strong>
            <span> {React.string(label(TrainingPlayback.stageKey(state.sample.elapsedMs)))} </span>
          </>
        } else {
          React.null
        }}
      </div>
      <span className="inline-flex items-center gap-1.5 tabular-nums">
        {icons.timer}
        {React.string(
          TrainingPlayback.formatClock(state.sample.elapsedMs) ++
          " / " ++
          TrainingPlayback.formatClock(SummerfordScenario.durationMs),
        )}
      </span>
    </div>
    <div
      className="grid max-w-4xl grid-cols-1 gap-1 rounded-lg border bg-muted/50 p-1 sm:grid-cols-3 xl:grid-cols-6"
      role="group"
      ariaLabel={label("training.scenes")}
    >
      {SummerfordScenario.scenes
      ->Array.map(value => {
        let key = switch value {
        | Automatic => "training.scene.automatic"
        | Unselected => "training.scene.unselected"
        | Loop => "training.scene.loop"
        | Overlap => "training.scene.overlap"
        | Diagrams => "training.scene.diagrams"
        | Speech => "training.scene.speech"
        }
        let selected = state.scene == value
        <Button
          key
          className={buttonStyle ++
          " min-h-9 w-full px-3 " ++ (selected ? "bg-secondary" : "hover:bg-accent")}
          disabled={!prepared}
          render={<button type_="button" ariaPressed={selected ? #"true" : #"false"} />}
          onClick={() => restart(value)}
        >
          {React.string(label(key))}
        </Button>
      })
      ->React.array}
    </div>
    <div className="flex max-w-4xl flex-wrap items-center gap-3">
      <div className="flex flex-wrap gap-2">
        <Button
          className={buttonStyle ++ " size-9 bg-primary text-primary-foreground hover:bg-primary/90"}
          disabled={!prepared}
          render={<button type_="button" title=toggleLabel ariaLabel=toggleLabel />}
          onClick=toggle
        >
          {playing ? icons.pause : icons.play}
        </Button>
        <Button
          className={buttonStyle ++ " size-9 border hover:bg-accent"}
          disabled={!prepared}
          render={<button type_="button" title=restartLabel ariaLabel=restartLabel />}
          onClick={() => restart(state.scene)}
        >
          {icons.restart}
        </Button>
        <Button
          className={buttonStyle ++ " min-h-9 min-w-32 border px-3 hover:bg-accent"}
          disabled={!TrainingPlayback.active(state)}
          render={<button type_="button" />}
          onClick={() => stop(~updateDisplay=true)}
        >
          {React.string(label("training.stop"))}
        </Button>
      </div>
    </div>
    {switch display.frame {
    | Some(presentation) =>
      <div className="flex flex-wrap items-start gap-3">
        <OverlayPreview
          label={label("overlay.timelineLabel")}
          errorText={label("overlay.previewFailed")}
          presentation
          surface=Timeline
          width={port.width(presentation, Timeline)}
          openPainter={port.openPainter}
        />
        <OverlayPreview
          label={label("overlay.alerts")}
          errorText={label("overlay.previewFailed")}
          presentation
          surface=Alerts
          width={port.width(presentation, Alerts)}
          openPainter={port.openPainter}
        />
      </div>
    | None => React.null
    }}
    <p
      className="sr-only"
      role="status"
      ariaLabel={label("training.scene.diagrams")}
      lang=contentLanguage
    >
      {React.string(display.frame->Option.map(port.diagramGuidance)->Option.getOr(""))}
    </p>
    {failed ? <p role="alert"> {React.string(label("training.failed"))} </p> : React.null}
  </section>
}
