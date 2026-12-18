module Content = {
  @react.component
  let make = (~label) => <p> {React.string(label)} </p>
}

module Panel = {
  external translation: (string => string) => LocalizedText.t = "%identity"
  let attempts = ref(0)
  let load = async () => {
    attempts := attempts.contents + 1
    if attempts.contents == 1 {
      JsError.throwWithMessage("Temporary loading failure")
    }
    {DeferredPanel.make: Content.make}
  }
  let render = DeferredPanel.create(load)
  @react.component
  let make = () => render({Content.label: "Loaded"}, translation(key => key))
}

module Fixture = {
  @react.component
  let make = () => {
    let (openPanel, setOpen) = React.useState(() => true)
    <div>
      <button onClick={_ => setOpen(previous => !previous)}> {React.string("Toggle")} </button>
      {openPanel ? <Panel /> : React.null}
    </div>
  }
}
BrowserFixture.mount(<Fixture />)
