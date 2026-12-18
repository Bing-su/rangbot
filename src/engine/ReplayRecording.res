type context = {logLanguage: string, options?: dict<string>}
type metadata = {
  formatVersion: int,
  revision: string,
  encounterIds: array<string>,
  sourceId: string,
  context: context,
  contentLanguage: string,
}
type change = {inputIndex: int, logLanguage: string}
type input = {
  sourceId: string,
  sequence: float,
  elapsedMs: float,
  kind: string,
  imported?: bool,
  line?: string,
  payload?: string,
}
type recording = {
  ...metadata,
  inputs: array<input>,
  logLanguageChanges?: array<change>,
}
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
type schema<'input, 'output>
type validation<'value> = {data: option<'value>}
type codecs = {
  metadata: schema<metadata, metadata>,
  languageChange: schema<change, change>,
  sizeLimit: schema<float, float>,
  recording: schema<contents, recording>,
}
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
@module("./session/ReplayCodecs.res.js")
external codecs: codecs = "replayRecordingSchemas"
@module("./input/OrderedInputCodec.res.js")
external inputProtocol: schema<unknown, input> = "inputProtocol"
@send external parse: (schema<'input, 'output>, 'input) => 'output = "parse"
@send external safeParse: (schema<'input, 'output>, 'input) => validation<'output> = "safeParse"

@module("./session/ReplayCodecs.res.js")
external recordingCodec: schema<unknown, recording> = "replayRecordingSchema"
let read = input => parse(recordingCodec, input)

let encoder = createEncoder()
let bytesIn = value => encoder->encode(value)->byteLength
let getter = get => {get, enumerable: true, configurable: true}

let withoutImportedPayload = input =>
  switch (input.kind, input.imported) {
  | ("log", Some(true)) => patchLog(Dict.make(), input, {line: ""})
  | ("overlayEvent", Some(true)) => patchEvent(Dict.make(), input, {payload: ""})
  | _ => input
  }
let changeSize = (change, first) =>
  bytesIn(
    first ? ",\"logLanguageChanges\":[" ++ stringify(change) ++ "]" : "," ++ stringify(change),
  )

let createReplayRecorder = (metadata, ~maximumBytes=8_388_608.0): recorder => {
  let header = parse(codecs.metadata, metadata)
  let limit = parse(codecs.sizeLimit, maximumBytes)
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
        : switch safeParse(
            codecs.languageChange,
            {inputIndex: inputs->Array.length, logLanguage},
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
      switch safeParse(inputProtocol, raw).data {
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
        parse(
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
