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
type reader = {
  inputs: cursor,
  current: unit => Routed.state,
  next: unit => option<entry>,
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
external raw: 'a => unknown = "%identity"
let run = (encounter, input, context): directRun => {
  let events = ZodSchema.parse(ReplayCodecs.replayInputs, input)
  let current = ref(CombatSession.create(encounter, context))
  let frames = events->Array.map(event => {
    current := CombatSession.step(current.contents, event)
    current.contents
  })
  {current: current.contents, frames}
}

let runOrdered = (encounter, sourceId, input, context): orderedRun => {
  let events = ZodSchema.parse(ReplayCodecs.replayInputs, raw(input))
  let current = ref(InputAdapter.create(encounter, sourceId, context))
  let frames = events->Array.map(event => {
    let frame = InputAdapter.step(current.contents, event)
    current := frame.state
    frame
  })
  {current: current.contents, frames}
}
let runRouted = (encounters, sourceId, input, context): routedRun => {
  let events = ZodSchema.parse(ReplayCodecs.replayInputs, raw(input))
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
    changes->Array.forEach(change => languages->Map.set(change.inputIndex, change.logLanguage))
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

let openRecording = (encounters: routes, recording: Recording.recording): reader => {
  let available = Map.make()
  encounters->Array.forEach(entry => available->Map.set(entry.id, entry))
  if available->Map.size != encounters->Array.length {
    JsError.throwWithMessage("Available encounter IDs must be unique")
  }
  let ordered = recording.encounterIds->Array.map(id =>
    switch available->Map.get(id) {
    | None => JsError.throwWithMessage("Recording encounter is unavailable: " ++ id)
    | Some(entry) => entry
    }
  )
  let current = ref(Router.create(ordered, recording.sourceId, Some(recording.context)))
  let inputs = recordedInputs((recording :> inputs))
  let index = ref(0)
  let next = () => {
    switch recording.inputs->Array.get(index.contents) {
    | None => None
    | Some(input) =>
      let frame = inputs.step(current.contents, index.contents)
      current := frame.state
      index := index.contents + 1
      Some({input, frame})
    }
  }
  {inputs, next, current: () => current.contents}
}

// JavaScript iterators prepare lazily and yield the final state on exhaustion.
let recordingFrames = (encounters, recording: Recording.recording) => {
  let playback = ref(Waiting({encounters, recording}))
  let self = ref(None)
  let finish = value => {
    playback := Done
    {done: true, value}
  }
  let read = (reader: reader) =>
    switch reader.next() {
    | None => finish(raw(reader.current()))
    | Some(value) => {done: false, value: raw(value)}
    }
  let next = () =>
    try {
      switch playback.contents {
      | Done => finish(raw(None))
      | Reading(reader) => read(reader)
      | Waiting({encounters, recording}) =>
        let reader = openRecording(encounters, recording)
        playback := Reading(reader)
        read(reader)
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
  generator
}

let runRecording = (encounters, input): routedRun => {
  let reader = openRecording(encounters, Recording.read(input))
  let frames = Array.fromInitializer(~length=reader.inputs.length, _ =>
    (reader.next()->Option.getOrThrow).frame
  )
  {current: reader.current(), frames}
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
