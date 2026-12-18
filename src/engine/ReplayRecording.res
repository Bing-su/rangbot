type context = ReplayTypes.context
type metadata = ReplayTypes.metadata
type change = ReplayTypes.change
type input = ReplayTypes.input
type recording = ReplayTypes.recording
type contents
type body = {inputs: array<input>, logLanguageChanges?: array<change>}
type logPatch = {line: string}
type eventPatch = {payload: string}
type status =
  | @as("recording") Recording
  | @as("stopped") Stopped
  | @as("limit") Limit
  | @as("invalidInput") InvalidInput
type methods = {
  append: (unknown, option<string>) => status,
  stop: unit => unit,
  snapshot: unit => recording,
}
type recorder = {...methods, status: status, bytes: float}
type getter<'value> = {get: unit => 'value, enumerable: bool, configurable: bool}
type getters = {status: getter<status>, bytes: getter<float>}
type encoder
@new external createEncoder: unit => encoder = "TextEncoder"
@send external encode: (encoder, string) => Js.TypedArray2.Uint8Array.t = "encode"
@get external byteLength: Js.TypedArray2.Uint8Array.t => float = "byteLength"
@val @scope("JSON") external stringify: 'value => string = "stringify"
@val @scope("Object")
external recordingContents: (dict<unit>, metadata, body) => contents = "assign"
@val @scope("Object") external patchLog: (dict<unit>, input, logPatch) => input = "assign"
@val @scope("Object") external patchEvent: (dict<unit>, input, eventPatch) => input = "assign"
@val @scope("Object") external withGetters: (methods, getters) => recorder = "defineProperties"
let codecs = ReplayCodecs.replayRecordingSchemas
let read = input => ZodSchema.parse(codecs.recording, input)

let encoder = createEncoder()
let bytesIn = value => encoder->encode(value)->byteLength
let getter = get => {get, enumerable: true, configurable: true}

let withoutImportedPayload = (input: input) =>
  switch (input.kind, input.imported) {
  | ("log", Some(true)) => patchLog(Dict.make(), input, {line: ""})
  | ("overlayEvent", Some(true)) => patchEvent(Dict.make(), input, {payload: ""})
  | _ => input
  }
let changeSize = (change, first) =>
  bytesIn(
    first ? ",\"logLanguageChanges\":[" ++ stringify(change) ++ "]" : "," ++ stringify(change),
  )

let createReplayRecorder = (metadata: metadata, ~maximumBytes=8_388_608.0): recorder => {
  let header = ZodSchema.parse(codecs.metadata, metadata)
  let limit = ZodSchema.parse(codecs.sizeLimit, maximumBytes)
  let inputs = []
  let changes = []
  let lastLanguage = ref(header.context.logLanguage)
  let empty = recordingContents(Dict.make(), header, {inputs: inputs})
  let startBytes = bytesIn(stringify(empty))
  if startBytes > limit {
    JsError.RangeError.throwWithMessage("Replay metadata exceeds the recording limit")
  }
  let bytes = ref(startBytes)
  let status = ref(Recording)
  let invalidate = () => {
    status := InvalidInput
    InvalidInput
  }

  let commit = (input, logLanguage) => {
    let recorded = withoutImportedPayload(input)
    let inputBytes = bytesIn(stringify(recorded)) +. (inputs->Array.length == 0 ? 0.0 : 1.0)
    // Validate and commit the language observation with its first affected input.
    let change =
      logLanguage == lastLanguage.contents
        ? Ok(None)
        : switch ZodSchema.safeParse(
            codecs.languageChange,
            {ReplayTypes.inputIndex: inputs->Array.length, logLanguage},
          ).data {
          | None => Error()
          | Some(change) => Ok(Some(change))
          }
    switch change {
    | Error() => invalidate()
    | Ok(change) =>
      let size =
        inputBytes +.
        change
        ->Option.map(change => changeSize(change, changes->Array.length == 0))
        ->Option.getOr(0.0)
      if bytes.contents +. size > limit {
        status := Limit
      } else {
        change->Option.forEach(change => {
          changes->Array.push(change)->ignore
          lastLanguage := logLanguage
        })
        inputs->Array.push(recorded)->ignore
        if recorded.kind == "sourceLost" {
          status := Stopped
        }
        bytes := bytes.contents +. size
      }
      status.contents
    }
  }
  let append = (raw, language) => {
    if status.contents != Recording {
      status.contents
    } else {
      switch ZodSchema.safeParse(OrderedInputCodec.inputProtocol, raw).data {
      | Some(parsed) if parsed.sourceId == header.sourceId =>
        let observation: InputOrder.observation = {
          sequence: parsed.sequence,
          elapsedMs: parsed.elapsedMs,
        }
        switch inputs->Array.get(inputs->Array.length - 1) {
        | Some(previous)
          if InputOrder.regressed(
            {sequence: Some(previous.sequence), elapsedMs: previous.elapsedMs},
            observation,
          ) =>
          invalidate()
        | _ => commit(parsed, language->Option.getOr(lastLanguage.contents))
        }
      | _ => invalidate()
      }
    }
  }

  withGetters(
    {
      append,
      stop: () => {
        if status.contents == Recording {
          status := Stopped
        }
      },
      // Parsing on export transfers an independent snapshot without copying on every input.
      snapshot: () =>
        ZodSchema.parse(
          codecs.recording,
          recordingContents(
            Dict.make(),
            header,
            {
              inputs,
              logLanguageChanges: ?(changes->Array.length == 0 ? None : Some(changes)),
            },
          ),
        ),
    },
    {
      status: getter(() => status.contents),
      bytes: getter(() => bytes.contents),
    },
  )
}
