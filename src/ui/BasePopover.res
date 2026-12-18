module Root = {
  @module("@base-ui/react/popover") @scope("Popover") @react.component
  external make: (~children: React.element) => React.element = "Root"
}
module Trigger = {
  @module("@base-ui/react/popover") @scope("Popover") @react.component
  external make: (
    ~render: React.element,
    ~className: string,
    ~children: React.element,
  ) => React.element = "Trigger"
}
module Portal = {
  @module("@base-ui/react/popover") @scope("Popover") @react.component
  external make: (~children: React.element) => React.element = "Portal"
}
module Positioner = {
  @module("@base-ui/react/popover") @scope("Popover") @react.component
  external make: (
    ~align: string,
    ~sideOffset: int,
    ~collisionPadding: int,
    ~className: string,
    ~children: React.element,
  ) => React.element = "Positioner"
}
module Popup = {
  @module("@base-ui/react/popover") @scope("Popover") @react.component
  external make: (
    ~render: React.element,
    ~className: string,
    ~children: React.element,
  ) => React.element = "Popup"
}
