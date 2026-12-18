type iconAttributes
type icon = array<(string, iconAttributes)>
type iconKey = {key: int}
@val @scope("Object")
external iconProps: (dict<unit>, iconAttributes, iconKey) => iconAttributes = "assign"
@module("react")
external iconPart: (string, iconAttributes) => React.element = "createElement"
let render = (nodes: icon, ~className="") =>
  <svg
    ariaHidden=true
    className={"size-4 shrink-0 " ++ className}
    viewBox="0 0 24 24"
    fill="none"
    stroke="currentColor"
    strokeWidth="2"
    strokeLinecap="round"
    strokeLinejoin="round"
  >
    {nodes
    ->Array.mapWithIndex(((tag, attributes), key) =>
      iconPart(tag, iconProps(Dict.make(), attributes, {key: key}))
    )
    ->React.array}
  </svg>

type element = React.element

let shellIcon = (icon): element => render(icon)
