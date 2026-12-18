type sampleStatus = | @as("idle") Idle | @as("unavailable") Unavailable

type state = {
  selectedSurface: OverlayPreview.surface,
  positioningPending: option<SurfacePosition.pending>,
  surfacePositioning: SurfacePosition.flags,
  positionRestoreFailed: SurfacePosition.flags,
  overlayTimeline: bool,
  overlayAlerts: bool,
  overlaySample: sampleStatus,
  overlayScaleFailed: bool,
}

type icons = {
  preview: BaseTabs.element,
  move: BaseTabs.element,
  finish: BaseTabs.element,
  cancel: BaseTabs.element,
}

module Button = {
  @module("@base-ui/react/button") @react.component
  external make: (
    ~disabled: bool,
    ~className: string,
    ~render: React.element=?,
    ~onClick: unit => unit,
    ~children: React.element,
  ) => React.element = "Button"
}

let buttonClass = "inline-flex min-h-9 items-center justify-center gap-2 rounded-md px-3 text-sm font-medium transition-colors outline-none focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50"

@react.component
let make = (
  ~state: state,
  ~canControl: bool,
  ~training: bool,
  ~text: string => string,
  ~select: OverlayPreview.surface => unit,
  ~setVisibility: (OverlayPreview.surface, bool) => unit,
  ~preview: unit => unit,
  ~togglePositioning: unit => unit,
  ~cancel: unit => unit,
  ~previewFrame: OverlayPreview.frame,
  ~previewWidth: float,
  ~openPainter,
  ~icons: icons,
) => {
  let positioning = switch state.selectedSurface {
  | Timeline => state.surfacePositioning.timeline
  | Alerts => state.surfacePositioning.alerts
  }
  let busy = SurfacePosition.isBusy(state.positioningPending, state.surfacePositioning)
  let positionPending = state.positioningPending->Option.isSome
  let rows = [
    (
      OverlayPreview.Timeline,
      "overlayTimeline",
      text("overlay.timelineLabel"),
      state.overlayTimeline,
      state.positionRestoreFailed.timeline,
    ),
    (
      OverlayPreview.Alerts,
      "overlayAlerts",
      text("overlay.alerts"),
      state.overlayAlerts,
      state.positionRestoreFailed.alerts,
    ),
  ]
  <>
    <div className="grid items-start gap-4 min-[900px]:grid-cols-2">
      <div className="space-y-2">
        <div
          role="group"
          ariaLabel={text("overlay.position.surface")}
          className="grid min-w-0 grid-cols-2 gap-1 rounded-lg border bg-background/60 p-1"
        >
          {rows
          ->Array.map(((surface, id, label, _, _)) => {
            let selected = state.selectedSurface == surface
            <Button
              key=id
              render={<button type_="button" ariaPressed={selected ? #"true" : #"false"} />}
              className={buttonClass ++ " w-full " ++ (selected ? "bg-accent" : "hover:bg-accent")}
              disabled=busy
              onClick={() => select(surface)}
            >
              {React.string(label)}
            </Button>
          })
          ->React.array}
        </div>
        <fieldset>
          <legend className="text-xs text-muted-foreground">
            {React.string(text("overlay.visibility"))}
          </legend>
          {rows
          ->Array.map(((surface, id, label, checked, _)) =>
            <label
              key=id
              htmlFor=id
              className="flex items-center justify-between gap-2 border-b py-2 text-sm"
            >
              <SwitchControl
                id
                className="order-last"
                disabled=false
                checked
                description=None
                invalid=None
                change={checked => setVisibility(surface, checked)}
              />
              {React.string(label)}
            </label>
          )
          ->React.array}
        </fieldset>
        <div className="flex flex-wrap items-start gap-2">
          <Button
            className={buttonClass ++ " border hover:bg-accent"}
            disabled={!canControl || training || busy}
            onClick=preview
          >
            {icons.preview}
            {React.string(text("overlay.previewInGame"))}
          </Button>
          <div className="flex min-w-[min(12rem,100%)] flex-1 flex-wrap items-center gap-2">
            <Button
              className={buttonClass ++ " min-w-48 bg-primary text-primary-foreground hover:bg-primary/90"}
              disabled={!canControl || training || positionPending}
              onClick=togglePositioning
            >
              {positioning ? icons.finish : icons.move}
              {React.string(
                text(positioning ? "overlay.position.done" : "overlay.position.moveResize"),
              )}
            </Button>
            {if busy {
              <Button
                className={buttonClass ++ " border hover:bg-accent"}
                disabled={positionPending &&
                !SurfacePosition.needsCancel(state.positioningPending, positioning)}
                onClick=cancel
              >
                {icons.cancel}
                {React.string(text("common.cancel"))}
              </Button>
            } else {
              React.null
            }}
          </div>
          {if positioning || !canControl {
            <p className="text-sm text-muted-foreground" role="status">
              {React.string(
                text(positioning ? "overlay.position.help" : "overlay.position.needsHost"),
              )}
            </p>
          } else {
            React.null
          }}
        </div>
        {if state.overlaySample == Unavailable {
          <p role="status" className="text-sm">
            {React.string(text("overlay.previewUnavailable"))}
          </p>
        } else {
          React.null
        }}
      </div>
      <div className="min-w-0 rounded-lg bg-muted/50 p-3">
        <div className="max-h-44 overflow-auto">
          <OverlayPreview
            label={text("overlay.sample")}
            errorText={text("overlay.previewFailed")}
            presentation=previewFrame
            surface={state.selectedSurface}
            width=previewWidth
            openPainter
          />
        </div>
      </div>
    </div>
    <div className="space-y-2 text-sm">
      {rows
      ->Array.map(((_, id, label, _, failed)) =>
        failed
          ? <p key=id role="status">
              <strong> {React.string(label)} </strong>
              {React.string(" " ++ text("overlay.position.restoreFailed"))}
            </p>
          : React.null
      )
      ->React.array}
      {if state.overlayScaleFailed {
        <p role="status"> {React.string(text("overlay.appearance.scaleFailed"))} </p>
      } else {
        React.null
      }}
    </div>
  </>
}
