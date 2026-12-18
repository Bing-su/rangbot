module Root = {
  @module("@base-ui/react/checkbox") @scope("Checkbox") @react.component
  external make: (
    ~checked: bool,
    ~indeterminate: bool,
    ~disabled: bool,
    ~onCheckedChange: bool => unit,
    ~className: string,
    ~render: React.element,
    ~children: React.element,
  ) => React.element = "Root"
}

module Indicator = {
  @module("@base-ui/react/checkbox") @scope("Checkbox") @react.component
  external make: (~className: string, ~children: React.element) => React.element = "Indicator"
}

@react.component
let make = (~label, ~checked, ~indeterminate=false, ~disabled, ~change) =>
  <Root
    checked
    indeterminate
    disabled
    onCheckedChange=change
    render={<span ariaLabel=label />}
    className="inline-flex size-4 shrink-0 cursor-default items-center justify-center rounded-sm border border-input outline-none focus-visible:ring-2 focus-visible:ring-ring data-checked:border-primary data-checked:bg-primary data-checked:text-primary-foreground data-disabled:opacity-50 data-indeterminate:bg-primary data-indeterminate:text-primary-foreground"
  >
    <Indicator className="text-xs leading-none">
      {React.string(indeterminate ? "−" : "✓")}
    </Indicator>
  </Root>
