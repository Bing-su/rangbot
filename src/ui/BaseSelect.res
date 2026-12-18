// Only bind the single-value string controls used by Rangbot.
module Root = {
  @module("@base-ui/react/select") @scope("Select") @react.component
  external make: (
    ~value: string,
    ~disabled: bool,
    ~onValueChange: Nullable.t<string> => unit,
    ~children: React.element,
  ) => React.element = "Root"
}

module Trigger = {
  @module("@base-ui/react/select") @scope("Select") @react.component
  external make: (
    ~id: string,
    ~className: string,
    ~render: React.element,
    ~children: React.element,
  ) => React.element = "Trigger"
}

module Portal = {
  @module("@base-ui/react/select") @scope("Select") @react.component
  external make: (~children: React.element) => React.element = "Portal"
}

module Positioner = {
  @module("@base-ui/react/select") @scope("Select") @react.component
  external make: (
    ~className: string,
    ~sideOffset: int,
    ~alignItemWithTrigger: bool,
    ~children: React.element,
  ) => React.element = "Positioner"
}

module Popup = {
  @module("@base-ui/react/select") @scope("Select") @react.component
  external make: (~className: string, ~children: React.element) => React.element = "Popup"
}

module Item = {
  @module("@base-ui/react/select") @scope("Select") @react.component
  external make: (
    ~value: string,
    ~label: string,
    ~disabled: bool,
    ~render: React.element,
    ~className: string,
    ~children: React.element,
  ) => React.element = "Item"
}
