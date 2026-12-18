module Root = {
  @module("@base-ui/react/alert-dialog") @scope("AlertDialog") @react.component
  external make: (~children: React.element) => React.element = "Root"
}
module Trigger = {
  @module("@base-ui/react/alert-dialog") @scope("AlertDialog") @react.component
  external make: (
    ~render: React.element,
    ~className: string,
    ~disabled: bool,
    ~children: React.element,
  ) => React.element = "Trigger"
}
module Portal = {
  @module("@base-ui/react/alert-dialog") @scope("AlertDialog") @react.component
  external make: (~children: React.element) => React.element = "Portal"
}
module Backdrop = {
  @module("@base-ui/react/alert-dialog") @scope("AlertDialog") @react.component
  external make: (~className: string) => React.element = "Backdrop"
}
module Popup = {
  @module("@base-ui/react/alert-dialog") @scope("AlertDialog") @react.component
  external make: (~className: string, ~children: React.element) => React.element = "Popup"
}
module Title = {
  @module("@base-ui/react/alert-dialog") @scope("AlertDialog") @react.component
  external make: (~className: string, ~children: React.element) => React.element = "Title"
}
module Description = {
  @module("@base-ui/react/alert-dialog") @scope("AlertDialog") @react.component
  external make: (~className: string, ~children: React.element) => React.element = "Description"
}
module Close = {
  @module("@base-ui/react/alert-dialog") @scope("AlertDialog") @react.component
  external make: (
    ~className: string,
    ~onClick: unit => unit=?,
    ~children: React.element,
  ) => React.element = "Close"
}
