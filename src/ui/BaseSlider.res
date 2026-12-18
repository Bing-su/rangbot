@module("react")
external elementWithSlot: (string, {"data-slot": string}) => React.element = "createElement"

module Root = {
  @module("@base-ui/react/slider") @scope("Slider") @react.component
  external make: (
    ~min: float,
    ~max: float,
    ~value: float,
    ~onValueChange: float => unit,
    ~className: string,
    ~thumbAlignment: string,
    ~render: React.element,
    ~children: React.element,
  ) => React.element = "Root"
}
module Control = {
  @module("@base-ui/react/slider") @scope("Slider") @react.component
  external make: (~className: string, ~children: React.element) => React.element = "Control"
}
module Track = {
  @module("@base-ui/react/slider") @scope("Slider") @react.component
  external make: (~className: string, ~children: React.element) => React.element = "Track"
}
module Indicator = {
  @module("@base-ui/react/slider") @scope("Slider") @react.component
  external make: (~className: string) => React.element = "Indicator"
}
module Thumb = {
  @module("@base-ui/react/slider") @scope("Slider") @react.component
  external make: (~getAriaLabel: int => string, ~className: string) => React.element = "Thumb"
}

@react.component
let make = (~min, ~max, ~value, ~label, ~onValueChange, ~compact=false) =>
  <Root
    min
    max
    value
    onValueChange
    className="mx-2"
    thumbAlignment={compact ? "edge" : "center"}
    render={elementWithSlot("div", {"data-slot": "slider"})}
  >
    <Control
      className={compact ? "flex h-5 touch-none items-center" : "flex h-6 touch-none items-center"}
    >
      <Track className="relative h-1.5 w-full rounded-full bg-muted">
        <Indicator className="rounded-full bg-primary" />
        <Thumb
          getAriaLabel={_ => label}
          className="size-4 rounded-full border border-primary bg-background outline-none focus-visible:ring-2 focus-visible:ring-ring"
        />
      </Track>
    </Control>
  </Root>
