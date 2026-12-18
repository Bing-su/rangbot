type appearance = {
  overlayScale: int,
  timelineDensity: string,
  timelineOptions: TimelineSettings.options,
  overlayStyle: string,
  surfaceSizes: SurfacePosition.surfaces<SurfacePosition.size>,
  opacitySettings: SurfacePosition.surfaces<SurfaceGeometry.opacity>,
  sizeFailed: bool,
}

type controls = {
  select: OverlayPreview.surface => unit,
  setVisibility: (OverlayPreview.surface, bool) => unit,
  preview: unit => unit,
  togglePositioning: unit => unit,
  cancel: unit => unit,
  scale: int => unit,
  density: string => unit,
  timelineOptions: TimelineSettings.options => unit,
  style: string => unit,
  resize: (SurfaceGeometry.dimension, float) => bool,
  setOpacity: (SurfaceGeometry.layer, float) => bool,
  reset: unit => unit,
}

type icons = {position: OverlayPositionControls.icons, legend: SurfaceGeometry.legendIcons}

@module("#src/settings/SurfaceOptions.res.js") @scope("overlayScale")
external scales: array<int> = "values"
@module("#src/settings/SurfaceOptions.res.js") @scope(("presentation", "timelineDensity"))
external densities: array<string> = "options"
@module("#src/settings/SurfaceOptions.res.js") @scope(("presentation", "style"))
external styles: array<string> = "options"
@module("#src/settings/SurfaceOptions.res.js") @scope("surfaceSize")
external limits: SurfaceGeometry.dimensionBounds = "limits"
@module("#src/settings/SurfaceOptions.res.js") @scope("surfaceOpacity")
external opacityMinimum: float = "minimum"
@module("#src/settings/SurfaceOptions.res.js") @scope("surfaceOpacity")
external opacityMaximum: float = "maximum"

let scaleChoices = scales->Array.map(scale => {
  let value = Int.toString(scale)
  ({value, label: value ++ "%"}: SettingSelect.choice)
})

let translatedChoices = (values, text, prefix) =>
  values->Array.map((value): SettingSelect.choice => {value, label: text(prefix ++ value)})

type trainingPanel = {
  presentation: SummerfordPort.presentation,
  icons: OverlayTraining.icons,
  delivery: OverlayTraining.delivery,
}

@react.component
let make = (
  ~position: OverlayPositionControls.state,
  ~appearance: appearance,
  ~controls: controls,
  ~canControl: bool,
  ~training: bool,
  ~text: string => string,
  ~previewFrame: OverlayPreview.frame,
  ~openPainter,
  ~icons: icons,
  ~trainingPanel: trainingPanel,
) => {
  let surface = position.selectedSurface
  let busy = SurfacePosition.isBusy(position.positioningPending, position.surfacePositioning)
  let scale = selected => selected->Int.fromString->Option.forEach(controls.scale)
  <>
    <OverlayPositionControls
      state=position
      canControl
      training
      text
      select={controls.select}
      setVisibility={controls.setVisibility}
      preview={controls.preview}
      togglePositioning={controls.togglePositioning}
      cancel={controls.cancel}
      previewFrame
      previewWidth={OverlayPreview.width(previewFrame, surface)}
      openPainter
      icons={icons.position}
    />
    <section
      className="grid items-start gap-4 border-t pt-2 min-[900px]:grid-cols-2"
      ariaLabel={text("navigation.overlay")}
    >
      <div>
        <SettingSelect.Row
          id="overlay-scale"
          label={text("overlay.appearance.scale")}
          value={Int.toString(appearance.overlayScale)}
          choices=scaleChoices
          change=scale
        />
        <SettingSelect.Row
          id="timeline-density"
          label={text("overlay.timeline.density")}
          value={appearance.timelineDensity}
          choices={translatedChoices(densities, text, "overlay.timeline.")}
          change={controls.density}
        />
        <TimelineSettings
          value={appearance.timelineOptions} change={controls.timelineOptions} text
        />
        <SettingSelect.Row
          id="overlay-style"
          label={text("overlay.appearance.style")}
          value={appearance.overlayStyle}
          choices={translatedChoices(styles, text, "overlay.appearance.theme.")}
          change={controls.style}
        />
      </div>
      <SurfaceGeometry
        surface
        size={SurfacePosition.forSurface(appearance.surfaceSizes, surface)}
        opacity={SurfacePosition.forSurface(appearance.opacitySettings, surface)}
        limits
        opacityMinimum
        opacityMaximum
        disabled=busy
        sizeFailed={appearance.sizeFailed}
        resize={controls.resize}
        setOpacity={controls.setOpacity}
        reset={controls.reset}
        text
        icons={icons.legend}
      />
    </section>
    <OverlayTraining
      disabled=busy
      canMeasure=canControl
      presentation={trainingPanel.presentation}
      label=text
      icons={trainingPanel.icons}
      delivery={trainingPanel.delivery}
    />
  </>
}
