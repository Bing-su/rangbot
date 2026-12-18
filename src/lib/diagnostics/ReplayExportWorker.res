type blob
type message = {data: unknown}
type blobOptions = {@as("type") mime: string}

@new external blob: (array<string>, blobOptions) => blob = "Blob"
@val @scope("JSON") external stringify: ReplayRecording.recording => string = "stringify"
@val @scope("globalThis")
external onMessage: (@as("message") _, message => unit) => unit = "addEventListener"
@val @scope("globalThis") external send: Null.t<blob> => unit = "postMessage"

let () = onMessage(message => {
  try {
    let recording = ReplayRecording.read(message.data)
    send(Null.make(blob([stringify(recording)], {mime: "application/json"})))
  } catch {
  | _ =>
    // Only the file or an empty rejection crosses back to the window.
    send(Null.null)
  }
})
