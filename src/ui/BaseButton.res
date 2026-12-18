@module("@base-ui/react/button") @react.component
external make: (
  ~className: string,
  ~onClick: unit => unit,
  ~disabled: bool=?,
  ~render: React.element=?,
  ~children: React.element,
) => React.element = "Button"
