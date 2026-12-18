module Surface = OverlayPreview

type channel = | @as("timeline") Timeline | @as("alerts") Alerts | @as("diagnostic") Diagnostic

type diagnosticStatus =
  | @as("displayed") Displayed
  | @as("unavailable") Unavailable
  | @as("failed") Failed

type checkpoint = {
  sourceId: string,
  sequence: float,
  expiresMs: Null.t<float>,
  preview: bool,
}
type canvas

type arrayBuffer
type bytes
type clampedBytes
type pixelContext
type imageData = {data: clampedBytes}
type dimensions = {width: float, height: float}
type timer
type reply = diagnosticStatus => unit
type copySample = {copyMs: float, width: float, height: float, preview: bool, sourceId: string}
type sample = {record: TimelineDelivery.recorder, copy: copySample}
type pending = {id: float, at: float, reply: option<reply>, sample: option<sample>}
type surfaceState = {
  buffer: bytes,
  mutable pending: option<pending>,
  mutable empty: bool,
  mutable dimensions: option<dimensions>,
  mutable waiting: bool,
}
type frameMessage = {
  ...checkpoint,
  surface: channel,
  frameId: float,
  width: float,
  height: float,
}

@new external bytes: arrayBuffer => bytes = "Uint8Array"
@get external length: bytes => float = "byteLength"
@send external updateBuffer: (bytes, clampedBytes) => unit = "set"
@send external hasPixel: (clampedBytes, (int, int) => bool) => bool = "some"
@send external context2d: (canvas, @as("2d") _) => Null.t<pixelContext> = "getContext"
@send external pixels: (pixelContext, float, float, float, float) => imageData = "getImageData"
@get external width: canvas => float = "width"
@get external height: canvas => float = "height"
@val @scope("performance") external now: unit => float = "now"
@val external setTimeout: (unit => unit, float) => timer = "setTimeout"
@val external cancelTimeout: timer => unit = "clearTimeout"

@module("../../host/HostClient.res.js") @scope("hostClient")
external connect: (
  (channel, arrayBuffer) => unit,
  (channel, float, bool, Nullable.t<diagnosticStatus>) => unit,
  unit => unit,
) => unit => unit = "connectSurfaces"
@module("../../host/HostClient.res.js") @scope("hostClient")
external clearSurface: channel => unit = "clearOverlays"
@module("../../host/HostClient.res.js") @scope("hostClient")
external post: frameMessage => option<bool> = "postSurface"

external fromElement: OverlayCanvas.element => canvas = "%identity"

type stream = {
  dispose: unit => unit,
  ready: Surface.surface => bool,
  send: (Surface.surface, canvas, checkpoint, bool) => unit,
  deadline: unit => option<float>,
  previewDiagnostic: canvas => promise<diagnosticStatus>,
}

let asChannel = surface =>
  switch surface {
  | Surface.Timeline => Timeline
  | Surface.Alerts => Alerts
  }

let copyPixels = (state, canvas, changed, diagnostic) => {
  let dimensions = {width: width(canvas), height: height(canvas)}
  switch context2d(canvas)->Null.toOption {
  | None => false
  | Some(_) if dimensions.width *. dimensions.height *. 4.0 > length(state.buffer) => false
  | Some(context) =>
    if changed || state.dimensions != Some(dimensions) {
      let frame = pixels(context, 0.0, 0.0, dimensions.width, dimensions.height)
      if diagnostic && !(frame.data->hasPixel((byte, index) => mod(index, 4) == 3 && byte != 0)) {
        false
      } else {
        updateBuffer(state.buffer, frame.data)
        state.dimensions = Some(dimensions)
        true
      }
    } else {
      true
    }
  }
}

let captureDelivery = (sample, sent, received) => {
  let copy = sample.copy
  sample.record({
    copyMs: copy.copyMs,
    width: copy.width,
    height: copy.height,
    preview: copy.preview,
    sourceId: copy.sourceId,
    atMs: received,
    acknowledgementMs: received -. sent,
  })
}

let response = (reply, status) => reply->Option.forEach(receive => receive(status))

let createSurfaceStream = (fail, wake, recorder): stream => {
  let surfaces = Map.make()
  let serial = ref(0.0)
  let wakeAfterChange = () => wake->Option.forEach(notify => notify())

  let disable = surface => {
    surfaces->Map.delete(surface)->ignore
    // Stop the failed surface even when another one still consumes the same input.
    clearSurface(surface)
    fail()
  }

  let rejectFrame = (surface, state, reply) => {
    if surface == Diagnostic {
      state.pending = None
      response(reply, Failed)
    } else {
      disable(surface)
    }
  }

  let writable = surface =>
    switch surfaces->Map.get(surface) {
    | Some(state) as writable =>
      switch state.pending {
      | Some(pending) =>
        state.waiting = true
        if surface != Diagnostic && now() -. pending.at > 3000.0 {
          disable(surface)
        }
        None
      | None => writable
      }
    | None => None
    }

  let receive = (surface, buffer) => {
    surfaces
    ->Map.get(surface)
    ->Option.flatMap(state => state.pending)
    ->Option.forEach(pending => response(pending.reply, Failed))
    surfaces->Map.set(
      surface,
      {
        buffer: bytes(buffer),
        pending: None,
        dimensions: None,
        empty: false,
        waiting: false,
      },
    )
    wakeAfterChange()
  }

  let acknowledge = (surface, frameId, ok, diagnostic) =>
    surfaces
    ->Map.get(surface)
    ->Option.forEach(state => {
      switch state.pending {
      | Some(pending) if pending.id == frameId =>
        let waiting = state.waiting
        if ok {
          pending.sample->Option.forEach(sample => captureDelivery(sample, pending.at, now()))
        }
        let status = ok ? diagnostic->Nullable.toOption->Option.getOr(Failed) : Failed
        response(pending.reply, status)
        state.pending = None
        state.waiting = false
        if surface != Diagnostic && !ok {
          disable(surface)
        }
        if waiting || !ok {
          wakeAfterChange()
        }
      | _ => ()
      }
    })
  let disconnect = connect(receive, acknowledge, fail)

  let send = (surface, canvas, checkpoint: checkpoint, pixelsChanged, reply) =>
    switch writable(surface) {
    | None => response(reply, Unavailable)
    | Some(state) if height(canvas) <= 2.0 && (state.empty || surface == Diagnostic) =>
      response(reply, Failed)
    | Some(state) =>
      let record =
        surface == Timeline && pixelsChanged && height(canvas) > 2.0
          ? recorder->Option.flatMap(record => record())
          : None
      let timing = Option.isNone(record) ? 0.0 : now()
      if !copyPixels(state, canvas, pixelsChanged, surface == Diagnostic) {
        rejectFrame(surface, state, reply)
      } else {
        // Publish one frame per acknowledgement so the host never reads partially copied pixels.
        serial := serial.contents +. 1.0
        let at = now()
        let sample = record->Option.map(record => {
          record,
          copy: {
            copyMs: at -. timing,
            width: width(canvas),
            height: height(canvas),
            preview: checkpoint.preview,
            sourceId: checkpoint.sourceId,
          },
        })
        state.pending = Some({id: serial.contents, at, reply, sample})
        let posted = post({
          sourceId: checkpoint.sourceId,
          sequence: checkpoint.sequence,
          expiresMs: checkpoint.expiresMs,
          preview: checkpoint.preview,
          surface,
          frameId: serial.contents,
          width: width(canvas),
          height: height(canvas),
        })
        state.empty = height(canvas) <= 2.0
        if posted != Some(true) {
          rejectFrame(surface, state, reply)
        }
      }
    }

  {
    dispose: () => {
      surfaces->Map.forEach(state =>
        state.pending->Option.forEach(pending => response(pending.reply, Unavailable))
      )
      surfaces->Map.clear
      disconnect()
    },
    ready: surface => surface->asChannel->writable->Option.isSome,
    deadline: () => {
      let deadlines = []
      surfaces->Map.forEachWithKey((state, surface) => {
        if surface != Diagnostic {
          state.pending->Option.forEach(pending => deadlines->Array.push(pending.at +. 3001.0))
        }
      })
      deadlines->Array.length == 0 ? None : Some(Math.minMany(deadlines))
    },
    send: (surface, canvas, checkpoint, changed) =>
      send(asChannel(surface), canvas, checkpoint, changed, None),
    previewDiagnostic: async canvas =>
      await Promise.make((resolve, _) => {
        // A missing reply times out the UI only. The host may still be reading the buffer.
        let timer = setTimeout(() => resolve(Failed), 3000.0)
        let report = status => {
          cancelTimeout(timer)
          resolve(status)
        }
        let checkpoint = {
          sourceId: "diagnostic",
          sequence: 0.0,
          expiresMs: Null.null,
          preview: true,
        }
        send(Diagnostic, canvas, checkpoint, true, Some(report))
      }),
  }
}
