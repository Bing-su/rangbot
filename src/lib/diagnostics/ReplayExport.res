type signal
type worker
type blob
type event
type listener = event => unit
type workerResponse = {data: unknown}
type eventOptions = {once: bool}
type blobConstructor
type blobSchema
type parsed = {data: option<blob>}
type link
type timer

// Vite recognizes this literal as a dedicated module worker.
let createWorker: unit => worker = %raw(
  "() => new Worker(new URL('./ReplayExportWorker.res.js', import.meta.url), {type: 'module'})"
)

@send external throwIfAborted: signal => unit = "throwIfAborted"
@send
external onAbort: (signal, @as("abort") _, unit => unit, eventOptions) => unit = "addEventListener"
@send external removeAbort: (signal, @as("abort") _, unit => unit) => unit = "removeEventListener"
@send external watch: (worker, string, listener) => unit = "addEventListener"
@send
external onMessage: (worker, @as("message") _, workerResponse => unit) => unit = "addEventListener"
@send external send: (worker, ReplayRecording.recording) => unit = "postMessage"
@send external terminate: worker => unit = "terminate"
@val external blob: blobConstructor = "Blob"
@module("zod") @scope("z") external instanceOf: blobConstructor => blobSchema = "instanceof"
@send external parseBlob: (blobSchema, unknown) => parsed = "safeParse"
@val @scope("URL") external createUrl: blob => string = "createObjectURL"
@val @scope("URL") external revokeUrl: string => unit = "revokeObjectURL"
@val @scope("document") external createLink: @as("a") _ => link = "createElement"
@set external href: (link, string) => unit = "href"
@set external download: (link, string) => unit = "download"
@send external click: link => unit = "click"
@val external later: (unit => unit, int) => timer = "setTimeout"

let prepare = async (recording, signal) => {
  throwIfAborted(signal)
  let worker = createWorker()
  let removeListener = ref(None)
  let result = Promise.make((resolve, reject) => {
    let abort = () => reject(JsError.make("Replay export cancelled"))
    removeListener := Some(abort)
    onAbort(signal, abort, {once: true})
    watch(worker, "error", _ => reject(JsError.make("Replay export worker failed")))
    watch(worker, "messageerror", _ => reject(JsError.make("Invalid replay export response")))
    onMessage(worker, response =>
      switch parseBlob(instanceOf(blob), response.data).data {
      | Some(blob) => resolve(blob)
      | None => reject(JsError.make("Replay export refused"))
      }
    )
    send(worker, recording)
  })
  await result->Promise.finally(() => {
    removeListener.contents->Option.forEach(removeAbort(signal, _))
    terminate(worker)
  })
}

let downloadBlob = (blob, filename) => {
  let url = createUrl(blob)
  let release = () => {
    // The browser can consume the download asynchronously.
    later(() => revokeUrl(url), 1000)->ignore
  }
  try {
    let link = createLink()
    href(link, url)
    download(link, filename)
    click(link)
    release()
  } catch {
  | error =>
    release()
    throw(error)
  }
}

let save = async (connection: LiveConnection.t, signal) =>
  switch connection.recordingSnapshot() {
  | None => ()
  | Some(recording) =>
    let blob = await prepare(recording, signal)
    throwIfAborted(signal)
    downloadBlob(blob, "rangbot-replay-raw.json")
  }
