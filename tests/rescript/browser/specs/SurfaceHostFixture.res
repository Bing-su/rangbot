open BrowserTest

type surface = | @as("timeline") Timeline | @as("alerts") Alerts
type descriptor = {
  surface: surface,
  sourceId: string,
  sequence: float,
  frameId: float,
  width: float,
  height: float,
  preview: bool,
}
type buffer
type bytes
type image
type context
type event
type listener = event => unit
type position = {data: unknown}

@val @scope("JSON") external parse: string => unknown = "parse"
@val @scope("JSON") external stringify: 'value => string = "stringify"
external asEvent: 'value => event = "%identity"
external raw: 'value => unknown = "%identity"
external decode: unknown => descriptor = "%identity"
external surfaceName: surface => string = "%identity"
@val @scope("document") external byId: string => Nullable.t<node> = "getElementById"
@val @scope("document") external createCanvas: @as("canvas") _ => node = "createElement"
@val @scope("document") external body: node = "body"
@val external global: 'value = "globalThis"
@val @scope("Reflect") external set: ('target, string, 'value) => bool = "set"
@val external listen: (string, event => unit) => unit = "addEventListener"
@val external dispatch: event => bool = "dispatchEvent"
@get external detail: event => unknown = "detail"
@new external messageEvent: (@as("message") _, position) => event = "MessageEvent"
@get external dataset: node => dict<string> = "dataset"
@set external identify: (node, string) => unit = "id"
@set external hide: (node, bool) => unit = "hidden"
@set external widthTo: (node, float) => unit = "width"
@set external heightTo: (node, float) => unit = "height"
@get external width: node => float = "width"
@get external height: node => float = "height"
@send external append: (node, node) => unit = "append"
@send external context: (node, @as("2d") _) => Nullable.t<context> = "getContext"
@send external paint: (context, image, float, float) => unit = "putImageData"
@send external clear: (context, float, float, float, float) => unit = "clearRect"
@new external buffer: float => buffer = "ArrayBuffer"
@get external capacity: buffer => float = "byteLength"
@send external slice: (buffer, float, float) => buffer = "slice"
@new external clamped: buffer => bytes = "Uint8ClampedArray"
@new external imageData: (bytes, float, float) => image = "ImageData"
@send external attribute: (locator, string) => promise<Null.t<string>> = "getAttribute"
@val @scope("globalThis") external held: unknown = "holdSurfaceAck"
@val @scope("globalThis") external messages: array<string> = "surfaceMessages"
@val @scope("Object") external has: (unknown, string) => bool = "hasOwn"
@new external jsError: string => exn = "Error"
@send external bufferFor: (Map.t<string, buffer>, string) => buffer = "get"

let install = rejected => {
  let listeners: Map.t<string, Set.t<listener>> = Map.make()
  let buffers: Map.t<string, buffer> = Map.make()
  let messages = []
  let surfaces = ["timeline", "alerts"]
  let notify = (kind, event) =>
    switch listeners->Map.get(kind) {
    | Some(handlers) => handlers->Set.forEach(listener => listener(event))
    | None => ()
    }
  let reply = input => notify("message", asEvent({"data": input}))
  let canvasFor = name => byId("native-" ++ name)
  let framePrefix = "rangbot:surface:"
  let previewPrefix = "rangbot:surface-preview:"
  let clearPrefix = "rangbot:surface-clear:"
  let present = message => {
    let wire = message->String.slice(~start=framePrefix->String.length)->parse
    if (
      !has(wire, "surface") || !has(wire, "width") || !has(wire, "height") || !has(wire, "frameId")
    ) {
      throw(jsError("Missing descriptor"))
    }
    let data = decode(wire)
    let name = surfaceName(data.surface)
    switch canvasFor(name)->Nullable.toOption {
    | Some(canvas) if buffers->Map.has(name) =>
      let buffer = bufferFor(buffers, name)
      widthTo(canvas, data.width)
      heightTo(canvas, data.height)
      switch context(canvas)->Nullable.toOption {
      | Some(painter) =>
        let pixels = slice(buffer, 0.0, data.width *. data.height *. 4.0)->clamped
        paint(painter, imageData(pixels, data.width, data.height), 0.0, 0.0)
      | None => ()
      }
      dataset(canvas)->Dict.set("frame", stringify(wire))
      if held !== raw(true) && held !== raw(name) {
        reply(
          raw({"kind": "surfacePresented", "surface": name, "frameId": data.frameId, "ok": true}),
        )
      }
    | _ => throw(jsError("Missing buffer"))
    }
  }
  let connect = () =>
    surfaces->Array.forEach(surface => {
      let buffer = buffer(5760000.0)
      let canvas = createCanvas()
      identify(canvas, "native-" ++ surface)
      hide(canvas, true)
      append(body, canvas)
      buffers->Map.set(surface, buffer)
      notify(
        "sharedbufferreceived",
        asEvent({
          "additionalData": {
            "kind": "overlayBuffer",
            "surface": surface,
            "capacity": capacity(buffer),
          },
          "getBuffer": () => buffer,
        }),
      )
    })
  let clearCanvas = name => {
    switch canvasFor(name)->Nullable.toOption {
    | Some(canvas) =>
      switch context(canvas)->Nullable.toOption {
      | Some(painter) => clear(painter, 0.0, 0.0, width(canvas), height(canvas))
      | None => ()
      }
    | None => ()
    }
  }
  let post = message => {
    messages->Array.push(message)->ignore
    if Some(message) === rejected {
      throw(jsError("Mock host rejected the overlay command"))
    }
    if message == "rangbot:surfaces:connect" {
      connect()
    } else if message->String.startsWith(framePrefix) {
      present(message)
    } else if message->String.startsWith(previewPrefix) {
      let surface = message->String.slice(~start=previewPrefix->String.length)
      reply(raw({"kind": "surfacePreviewStatus", "surface": surface, "ok": true}))
    } else if message->String.startsWith(clearPrefix) {
      clearCanvas(message->String.slice(~start=clearPrefix->String.length))
    } else if message == "rangbot:clear" {
      surfaces->Array.forEach(clearCanvas)
    }
  }
  set(global, "surfaceMessages", messages)->ignore
  listen("native-ack", event => {
    let data = detail(event)
    if data !== raw(None) {
      reply(data)
    }
  })
  listen("message", event => notify("message", event))
  set(
    global,
    "chrome",
    {
      "webview": {
        "addEventListener": (kind, listener) => {
          let handlers = switch listeners->Map.get(kind) {
          | Some(handlers) => handlers
          | None => Set.make()
          }
          handlers->Set.add(listener)
          listeners->Map.set(kind, handlers)
        },
        "removeEventListener": (kind, listener) =>
          switch listeners->Map.get(kind) {
          | Some(handlers) => handlers->Set.delete(listener)->ignore
          | None => ()
          },
        "postMessage": post,
        "releaseBuffer": () => buffers->Map.clear,
      },
    },
  )->ignore
}

let installSurfaceHost = (page, rejected) => Page.initWith(page, install, rejected)
let publish = data => dispatch(messageEvent({data: data}))
let sendInput = async (page, input: unknown) => {
  let _ = await Page.evaluateWith(page, publish, input)
}
let dispatchInputs = inputs =>
  inputs->Array.forEach(data => dispatch(messageEvent({data: data}))->ignore)
let sendInputs = (page, inputs) => Page.evaluateWith(page, dispatchInputs, inputs)

let schema: ZodSchema.t<descriptor> = ZodSchema.object({
  "surface": ZodSchema.enumeration([Timeline, Alerts]),
  "sourceId": ZodSchema.text(),
  "sequence": ZodSchema.finiteNumber(),
  "frameId": ZodSchema.finiteNumber(),
  "width": ZodSchema.finiteNumber(),
  "height": ZodSchema.finiteNumber(),
  "preview": ZodSchema.boolean(),
})
let surfaceFrame = async (page, surface) => {
  // The first frame arrives after the connection creates its canvas.
  let descriptor = await Page.locate(
    page,
    "#native-" ++ surfaceName(surface) ++ "[data-frame]",
  )->attribute("data-frame")
  ZodSchema.parse(schema, descriptor->Null.toOption->Option.getOr("null")->parse)
}
let messageList = () => messages
let messageSchema = ZodSchema.array(ZodSchema.text())
let surfaceMessages = async page =>
  ZodSchema.parse(messageSchema, await Page.evaluate(page, messageList))
