type port
type channel = {port1: port, port2: port}
type listenerOptions = {once: bool}

@new external createChannel: unit => channel = "MessageChannel"
@send
external onMessage: (port, @as("message") _, unit => unit, listenerOptions) => unit =
  "addEventListener"
@send external start: port => unit = "start"
@send external close: port => unit = "close"
@send external postMessage: (port, @as(json`null`) _) => unit = "postMessage"

// A queued browser task lets pending layout and input run before further work.
let yieldToBrowser = async () =>
  await Promise.make((resolve, _) => {
    let {port1, port2} = createChannel()
    onMessage(
      port1,
      () => {
        close(port1)
        close(port2)
        resolve()
      },
      {once: true},
    )
    start(port1)
    postMessage(port2)
  })
