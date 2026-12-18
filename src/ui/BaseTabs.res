type element = React.element

module Root = {
  @module("@base-ui/react/tabs") @scope("Tabs") @react.component
  external make: (
    ~value: string,
    ~onValueChange: Nullable.t<string> => unit,
    ~orientation: string,
    ~className: string,
    ~children: React.element,
  ) => React.element = "Root"
}

module List = {
  @module("@base-ui/react/tabs") @scope("Tabs") @react.component
  external make: (
    ~render: React.element,
    ~activateOnFocus: bool,
    ~className: string,
    ~children: React.element,
  ) => React.element = "List"
}

module Tab = {
  @module("@base-ui/react/tabs") @scope("Tabs") @react.component
  external make: (
    ~value: string,
    ~render: React.element,
    ~className: string,
    ~children: React.element,
  ) => React.element = "Tab"
}

module Panel = {
  @module("@base-ui/react/tabs") @scope("Tabs") @react.component
  external make: (~value: string, ~className: string, ~children: React.element) => React.element =
    "Panel"
}
