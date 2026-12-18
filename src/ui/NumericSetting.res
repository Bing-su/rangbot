@get external readNumber: Dom.element => float = "valueAsNumber"
@set external writeText: (Dom.element, string) => unit = "value"
@send external listen: (Dom.element, string, unit => unit) => unit = "addEventListener"
@send external unlisten: (Dom.element, string, unit => unit) => unit = "removeEventListener"

@react.component
let make = (
  ~id: string,
  ~value: float,
  ~minimum: option<float>,
  ~maximum: option<float>,
  ~disabled: bool,
  ~commit: float => bool,
  ~className="",
) => {
  let input = React.useRef(Nullable.null)

  let current = React.useRef((value, disabled, commit))

  React.useLayoutEffect3(() => {
    current.current = (value, disabled, commit)
    None
  }, (value, disabled, commit))

  React.useLayoutEffect2(() => {
    input.current
    ->Nullable.toOption
    ->Option.forEach(element => writeText(element, Float.toString(value)))
    None
  }, (value, disabled))

  React.useLayoutEffect0(() =>
    switch input.current->Nullable.toOption {
    | None => None
    | Some(element) =>
      // Native change commits after editing. React's onChange fires for every keystroke.
      let onCommit = () => {
        let (value, disabled, commit) = current.current
        let candidate = readNumber(element)
        let canonical = !disabled && commit(candidate) ? candidate : value
        writeText(element, Float.toString(canonical))
      }
      listen(element, "change", onCommit)
      Some(() => unlisten(element, "change", onCommit))
    }
  )

  <input
    ref={ReactDOM.Ref.domRef(input)}
    id
    type_="number"
    min=?{minimum->Option.map(value => Float.toString(value))}
    max=?{maximum->Option.map(value => Float.toString(value))}
    step=1.0
    defaultValue={Float.toString(value)}
    disabled
    className={"h-9 w-full min-w-0 rounded-md border border-input bg-transparent px-2.5 py-1 text-base shadow-xs outline-none transition-[color,box-shadow] focus-visible:border-ring focus-visible:ring-3 focus-visible:ring-ring/50 disabled:pointer-events-none disabled:opacity-50 md:text-sm " ++
    className}
  />
}
