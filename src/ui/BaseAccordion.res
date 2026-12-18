module Root = {
  @module("@base-ui/react/accordion") @scope("Accordion") @react.component
  external make: (
    ~onValueChange: array<string> => unit=?,
    ~children: React.element,
  ) => React.element = "Root"
}

module Item = {
  @module("@base-ui/react/accordion") @scope("Accordion") @react.component
  external make: (~value: string, ~disabled: bool=?, ~children: React.element) => React.element =
    "Item"
}

module Header = {
  @module("@base-ui/react/accordion") @scope("Accordion") @react.component
  external make: (~render: React.element, ~children: React.element) => React.element = "Header"
}

module Trigger = {
  @module("@base-ui/react/accordion") @scope("Accordion") @react.component
  external make: (
    ~className: string,
    ~render: React.element=?,
    ~children: React.element,
  ) => React.element = "Trigger"
}

module Panel = {
  @module("@base-ui/react/accordion") @scope("Accordion") @react.component
  external make: (
    ~className: string,
    ~keepMounted: bool=?,
    ~children: React.element,
  ) => React.element = "Panel"
}
