type dimension = | @as("width") Width | @as("height") Height

type layer = | @as("background") Background | @as("content") Content

type bounds = {min: option<float>, max: option<float>}

type dimensionBounds = {width: bounds, height: bounds}

type opacity = {background: float, content: float}

type legendIcons = {
  timer: BaseTabs.element,
  clock: BaseTabs.element,
  branch: BaseTabs.element,
}

module Button = {
  @module("@base-ui/react/button") @react.component
  external make: (
    ~disabled: bool,
    ~className: string,
    ~onClick: unit => unit,
    ~children: React.element,
  ) => React.element = "Button"
}

module OpacityControl = {
  @react.component
  let make = (~id, ~label, ~value, ~change, ~minimum, ~maximum) => {
    let commit = value => change(value)
    <div className="@container grid min-w-0 content-start gap-2">
      <div
        className="grid items-center gap-x-3 gap-y-2 @min-[16rem]:grid-cols-[minmax(0,1fr)_6rem]"
      >
        <label htmlFor=id className="min-h-10 text-sm leading-5 @min-[16rem]:min-h-0">
          {React.string(label)}
        </label>
        <div className="flex w-24 max-w-full items-center gap-1.5 text-sm text-muted-foreground">
          <NumericSetting
            id
            value
            minimum={Some(minimum)}
            maximum={Some(maximum)}
            disabled=false
            commit
            className="text-right tabular-nums"
          />
          <span ariaHidden=true> {React.string("%")} </span>
        </div>
      </div>
      <BaseSlider
        min=minimum
        max=maximum
        value
        label
        compact=true
        onValueChange={value => change(value)->ignore}
      />
    </div>
  }
}

module Legend = {
  @react.component
  let make = (~text, ~icons: legendIcons) => {
    let title = text("overlay.timeline.legend.title")
    let entries = [
      ("elapsed", "00:10", Some(icons.timer)),
      ("remaining", "5.0", Some(icons.clock)),
      ("relative", "+3.5", Some(icons.branch)),
      ("scheduled", "~3.5", None),
    ]
    <BaseAccordion.Root>
      <BaseAccordion.Item value="legend">
        <BaseAccordion.Header render={<h3 />}>
          <BaseAccordion.Trigger
            className="w-full rounded-md py-3 text-left text-sm font-medium outline-none hover:underline focus-visible:ring-2 focus-visible:ring-ring"
          >
            {React.string(title)}
          </BaseAccordion.Trigger>
        </BaseAccordion.Header>
        <BaseAccordion.Panel className="pb-2">
          <ul
            className="flex flex-wrap gap-x-4 gap-y-2 text-xs text-muted-foreground" ariaLabel=title
          >
            {entries
            ->Array.map(((key, unit, icon)) =>
              <li key className="flex items-center gap-1.5">
                {icon->Option.getOr(React.null)}
                {React.string(unit ++ " · " ++ text("overlay.timeline.legend." ++ key))}
              </li>
            )
            ->React.array}
          </ul>
        </BaseAccordion.Panel>
      </BaseAccordion.Item>
    </BaseAccordion.Root>
  }
}

@react.component
let make = (
  ~surface: OverlayPreview.surface,
  ~size: SurfacePosition.size,
  ~opacity: opacity,
  ~limits: dimensionBounds,
  ~opacityMinimum: float,
  ~opacityMaximum: float,
  ~disabled: bool,
  ~sizeFailed: bool,
  ~resize: (dimension, float) => bool,
  ~setOpacity: (layer, float) => bool,
  ~reset: unit => unit,
  ~text: string => string,
  ~icons: legendIcons,
) => {
  let dimensions = [
    ("width", Width, size.width, limits.width),
    ("height", Height, size.height, limits.height),
  ]
  let surfaceKey = surface == Timeline ? "timeline" : "alerts"
  <div className="space-y-4 rounded-lg bg-muted/50 p-4">
    <div className="grid grid-cols-2 gap-3" key={surfaceKey ++ "-size"}>
      {dimensions
      ->Array.map(((key, dimension, value, limit)) => {
        let id = "surface-" ++ key
        <label key htmlFor=id className="grid min-w-0 gap-1.5 text-sm">
          {React.string(text("overlay.position." ++ key))}
          <NumericSetting
            id
            value
            minimum={limit.min}
            maximum={limit.max}
            disabled
            commit={value => resize(dimension, value)}
          />
        </label>
      })
      ->React.array}
    </div>
    {if sizeFailed {
      <p role="alert" className="text-sm"> {React.string(text("overlay.position.invalidSize"))} </p>
    } else {
      React.null
    }}
    <fieldset
      key={surfaceKey ++ "-opacity"} className="grid grid-cols-2 gap-x-4 gap-y-2 border-y py-3"
    >
      <legend className="sr-only"> {React.string(text("overlay.appearance.opacity"))} </legend>
      <OpacityControl
        id="opacity-background"
        label={text("overlay.appearance.backgroundOpacity")}
        value={opacity.background}
        change={value => setOpacity(Background, value)}
        minimum=opacityMinimum
        maximum=opacityMaximum
      />
      <OpacityControl
        id="opacity-content"
        label={text("overlay.appearance.contentOpacity")}
        value={opacity.content}
        change={value => setOpacity(Content, value)}
        minimum=opacityMinimum
        maximum=opacityMaximum
      />
    </fieldset>
    <Button
      className="inline-flex min-h-9 items-center rounded-md border px-3 text-sm font-medium outline-none hover:bg-accent focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50"
      disabled
      onClick=reset
    >
      {React.string(text("overlay.position.reset"))}
    </Button>
    {surface == Timeline ? <Legend text icons /> : React.null}
  </div>
}
