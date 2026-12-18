module Root = {
  @module("@base-ui/react/switch") @scope("Switch") @react.component
  external make: (
    ~id: string,
    ~checked: bool,
    ~onCheckedChange: bool => unit,
    ~disabled: bool,
    ~nativeButton: bool,
    ~render: React.element,
    ~className: string,
    ~children: React.element,
    ~ariaDescribedBy: string=?,
    ~ariaInvalid: bool=?,
  ) => React.element = "Root"
}

module Thumb = {
  @module("@base-ui/react/switch") @scope("Switch") @react.component
  external make: (~className: string) => React.element = "Thumb"
}

@react.component
let make = (~id, ~checked, ~change, ~disabled, ~className, ~description, ~invalid) =>
  <Root
    id
    checked
    onCheckedChange=change
    disabled
    nativeButton=true
    render={<button
      type_="button"
      ariaDescribedby=?description
      ariaInvalid=?{invalid->Option.map(value => value ? #"true" : #"false")}
    />}
    className={"inline-flex h-[18.4px] w-8 shrink-0 items-center rounded-full border border-transparent shadow-xs outline-none transition-colors focus-visible:ring-2 focus-visible:ring-ring data-checked:bg-primary data-unchecked:bg-input data-disabled:cursor-not-allowed data-disabled:opacity-50 " ++
    className}
  >
    <Thumb
      className="pointer-events-none block size-4 rounded-full bg-background transition-transform data-checked:translate-x-[calc(100%_-_2px)] rtl:data-checked:-translate-x-[calc(100%_-_2px)]"
    />
  </Root>
