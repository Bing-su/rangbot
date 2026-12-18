// React 19 exposes render-error boundaries through its class component API.
%%raw(`
import { Component } from "react";

class PanelBoundary extends Component {
  state = { failed: false };

  static getDerivedStateFromError() {
    return { failed: true };
  }

  render() {
    return this.state.failed ? this.props.fallback : this.props.children;
  }
}
`)
type boundaryProps = {fallback: React.element, children: React.element}
@val external boundary: React.component<boundaryProps> = "PanelBoundary"
type loaded<'props> = {make: React.component<'props>}

type panel<'props> = Pending | Ready(React.component<'props>) | Failed

let create = load => {
  let request = ref(None)
  let loadOnce = () =>
    switch request.contents {
    | Some(request) => request
    | None =>
      let pending = load()
      request := Some(pending)
      pending
    }
  (input, translate: LocalizedText.t) => {
    let (panel, setPanel) = React.useState(() => Pending)
    React.useEffect0(() => {
      let mounted = ref(true)
      let resolve = async () => {
        try {
          let {make} = await loadOnce()
          if mounted.contents {
            setPanel(_ => Ready(make))
          }
        } catch {
        | _ =>
          if mounted.contents {
            setPanel(_ => Failed)
          }
        }
      }
      resolve()->ignore
      Some(() => mounted := false)
    })
    let error =
      <p role="alert"> {React.string(LocalizedText.text(translate, "diagnosticLog.error"))} </p>
    switch panel {
    | Failed => error
    | Pending =>
      <p role="status">
        {React.string(LocalizedText.text(translate, "diagnostics.result.pending"))}
      </p>
    | Ready(component) =>
      React.createElement(
        boundary,
        {fallback: error, children: React.createElement(component, input)},
      )
    }
  }
}
