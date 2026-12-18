open BrowserTest

type event
type listener = event => unit
type mode =
  | @as("noPost") NoPost
  | @as("quiet") Quiet
  | @as("replyToPosition") ReplyToPosition

@val external global: 'global = "globalThis"
@val @scope("Object") external define: ('global, string, 'property) => unit = "defineProperty"
@val @scope("Reflect") external set: ('global, string, 'value) => bool = "set"
@val @scope("globalThis") external commands: array<string> = "rangbotBridgeCommands"
@val external listen: (string, listener) => unit = "addEventListener"
@val external unlisten: (string, listener) => unit = "removeEventListener"
@val external dispatch: event => bool = "dispatchEvent"
@new external messageEvent: (@as("message") _, {"data": 'value}) => event = "MessageEvent"

let install = mode => {
  let sent = []
  set(global, "rangbotBridgeCommands", sent)->ignore
  let add = (kind, handler) => listen(kind, handler)
  let remove = (kind, handler) => unlisten(kind, handler)
  let post = message => {
    sent->Array.push(message)->ignore
    if mode == ReplyToPosition && message->String.startsWith("rangbot:position:") {
      dispatch(
        messageEvent({
          "data": {
            "kind": "positionStatus",
            "surface": "timeline",
            "enabled": message->String.endsWith(":on"),
          },
        }),
      )->ignore
    }
  }
  switch mode {
  | NoPost =>
    define(
      global,
      "chrome",
      {
        "configurable": true,
        "value": {
          "webview": {
            "addEventListener": add,
            "removeEventListener": remove,
          },
        },
      },
    )
  | Quiet | ReplyToPosition =>
    define(
      global,
      "chrome",
      {
        "configurable": true,
        "value": {
          "webview": {
            "addEventListener": add,
            "removeEventListener": remove,
            "postMessage": post,
          },
        },
      },
    )
  }
}
let setup = (page, mode) => Page.initWith(page, install, mode)
let posted = () => commands
let starts = () =>
  commands->Array.filter(command => command->String.startsWith("rangbot:start:"))->Array.length
