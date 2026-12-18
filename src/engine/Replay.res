module Router = EncounterRouter
module Routed = RoutedSession
module Recording = ReplayRecording

type directRun = {current: SessionFrame.t, frames: array<SessionFrame.t>}
type orderedRun = {current: InputAdapter.state, frames: array<InputAdapter.result>}
type routedRun = {current: Routed.state, frames: array<Routed.stepResult>}

type cursor = {length: int, step: (Routed.state, int) => Routed.stepResult}
type inputs = {
  inputs: array<Recording.input>,
  logLanguageChanges?: array<Recording.change>,
}
type entry = {input: Recording.input, frame: Routed.stepResult}
type iteration = {done: bool, value: unknown}
type methods = {
  next: unit => iteration,
  @as("return") close: unknown => iteration,
  @as("throw") abandon: unknown => iteration,
}
type start = {current: Routed.state, inputs: cursor}
type reader = {
  current: Routed.state,
  inputs: cursor,
  observations: array<Recording.input>,
  index: int,
}
type pending = {encounters: array<Router.route>, recording: Recording.recording}
type playback = Waiting(pending) | Reading(reader) | Done
type generator
type symbol
type symbolMethod = {value: unit => generator}
type routes = array<Router.route>

@val @scope("Symbol") external iteratorSymbol: symbol = "iterator"
@val @scope("Object")
external withIterator: (methods, symbol, symbolMethod) => generator = "defineProperty"
type rawInputs
@module("./session/ReplayCodecs.res.js") external replayInputs: rawInputs = "replayInputs"
@send external parseInputs: (rawInputs, unknown) => array<unknown> = "parse"
external raw: 'a => unknown = "%identity"
external inputList: Recording.recording => inputs = "%identity"
external rawFrame: unknown => entry = "%identity"
external rawState: unknown => Routed.state = "%identity"

let run = (encounter, input, context): directRun => {
  let events = parseInputs(replayInputs, input)
  let current = ref(CombatSession.create(encounter, context))
  let frames = events->Array.map(event => {
    current := CombatSession.step(current.contents, event)
    current.contents
  })
  {current: current.contents, frames}
}

let runOrdered = (encounter, sourceId, input, context): orderedRun => {
  let events = parseInputs(replayInputs, raw(input))
  let current = ref(InputAdapter.create(encounter, sourceId, context))
  let frames = events->Array.map(event => {
    let frame = InputAdapter.step(current.contents, event)
    current := frame.state
    frame
  })
  {current: current.contents, frames}
}
let runRouted = (encounters, sourceId, input, context): routedRun => {
  let events = parseInputs(replayInputs, raw(input))
  let current = ref(Router.create(encounters, sourceId, context))
  let frames = events->Array.map(event => {
    let frame = Routed.step(current.contents, event)
    current := frame.state
    frame
  })
  {current: current.contents, frames}
}

let recordedInputs = (recording: inputs): cursor => {
  let languages = Map.make()
  recording.logLanguageChanges->Option.forEach(changes =>
    changes->Array.forEach(change =>
      languages->Map.set(change.Recording.inputIndex, change.logLanguage)
    )
  )
  {
    length: recording.inputs->Array.length,
    step: (state, index) => {
      // Only explicit source loss ends a recording. A gap keeps the valid prefix available.
      switch recording.inputs->Array.get(index - 1) {
      | Some(input) if input.kind == "sourceLost" =>
        JsError.RangeError.throwWithMessage(
          "Recording input at index " ++ Int.toString(index) ++ " follows sourceLost",
        )
      | _ => ()
      }
      let current = switch languages->Map.get(index) {
      | None => state
      | Some(logLanguage) =>
        let context = state.sourceSession.context
        Routed.updateContext(state, {...context, logLanguage})
      }
      Routed.step(current, raw(recording.inputs->Array.get(index)))
    },
  }
}

let start = (encounters: routes, recording: Recording.recording): start => {
  let available = Map.make()
  encounters->Array.forEach(entry => available->Map.set(entry.Router.id, entry))
  if available->Map.size != encounters->Array.length {
    JsError.throwWithMessage("Available encounter IDs must be unique")
  }
  let ordered = recording.encounterIds->Array.map(id =>
    switch available->Map.get(id) {
    | None => JsError.throwWithMessage("Recording encounter is unavailable: " ++ id)
    | Some(entry) => {Router.id, encounter: entry.encounter, zoneIds: ?entry.zoneIds}
    }
  )
  {
    current: Router.create(ordered, recording.sourceId, Some(recording.context)),
    inputs: recordedInputs(inputList(recording)),
  }
}

let iterator = (encounters, recording: Recording.recording) => {
  let playback = ref(Waiting({encounters, recording}))
  let self = ref(None)
  let finish = value => {
    playback := Done
    {done: true, value}
  }
  let read = (reader: reader) => {
    let {current, inputs, index} = reader
    if index >= inputs.length {
      finish(raw(current))
    } else {
      let input = reader.observations->Array.get(index)->Option.getOrThrow
      let frame = inputs.step(current, index)
      playback := Reading({...reader, index: index + 1, current: frame.state})
      let value: entry = {input, frame}
      {done: false, value: raw(value)}
    }
  }
  let next = () =>
    try {
      switch playback.contents {
      | Done => finish(raw(None))
      | Reading(reader) => read(reader)
      | Waiting({encounters, recording}) =>
        let {current, inputs} = start(encounters, recording)
        read({index: 0, current, inputs, observations: recording.inputs})
      }
    } catch {
    | JsExn(error) =>
      playback := Done
      JsExn.throw(error)
    | error =>
      playback := Done
      throw(error)
    }
  let generator = withIterator(
    {
      next,
      close: finish,
      abandon: error => {
        playback := Done
        JsExn.throw(error)
      },
    },
    iteratorSymbol,
    {value: () => self.contents->Option.getOrThrow},
  )
  self := Some(generator)
  (generator, next)
}

let recordingFrames = (encounters, recording) => {
  let (generator, _) = iterator(encounters, recording)
  generator
}
let runRecording = (encounters, input): routedRun => {
  let (_, next) = iterator(encounters, Recording.read(input))
  let frames = []
  let item = ref(next())
  while !item.contents.done {
    frames->Array.push(rawFrame(item.contents.value).frame)->ignore
    item := next()
  }
  {current: rawState(item.contents.value), frames}
}

type direct = (unknown, unknown, option<ReplayRecording.context>) => directRun
type ordered = (unknown, string, array<unknown>, option<ReplayRecording.context>) => orderedRun
type routed = (routes, string, array<unknown>, option<ReplayRecording.context>) => routedRun

type api = {
  run: direct,
  runOrdered: ordered,
  runRouted: routed,
  runRecording: (routes, unknown) => routedRun,
  recordingFrames: (routes, Recording.recording) => generator,
  recordedInputs: inputs => cursor,
}
let replay: api = {run, runOrdered, runRouted, runRecording, recordingFrames, recordedInputs}
