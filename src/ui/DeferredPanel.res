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

type panel<'props> = Pending | Ready(React.component<'props>) | Failed

let create = load => {
  (input, translate: LocalizedText.t) => {
    let (panel, setPanel) = React.useState(() => Pending)
    let (attempt, setAttempt) = React.useState(() => 0)
    let retry = () => {
      setPanel(_ => Pending)
      setAttempt(previous => previous + 1)
    }
    React.useEffect(() => {
      let mounted = ref(true)
      let resolve = async () => {
        try {
          let make = await load()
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
    }, [attempt])
    let error =
      <div className="flex items-center gap-2">
        <p role="alert"> {React.string(LocalizedText.text(translate, "deferredPanel.failed"))} </p>
        <BaseButton
          className="inline-flex min-h-8 items-center justify-center rounded-md border px-2 text-sm font-medium outline-none hover:bg-accent focus-visible:ring-2 focus-visible:ring-ring"
          onClick=retry
        >
          {React.string(LocalizedText.text(translate, "deferredPanel.retry"))}
        </BaseButton>
      </div>
    switch panel {
    | Failed => error
    | Pending =>
      <p role="status"> {React.string(LocalizedText.text(translate, "deferredPanel.loading"))} </p>
    | Ready(component) =>
      React.createElement(
        boundary,
        {fallback: error, children: React.createElement(component, input)},
      )
    }
  }
}
