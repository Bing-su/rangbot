module Driver = EncounterDriver
module Input = CombatInputFixture
module Compiler = EncounterCompiler
type state = {count: float}
type stateContext = {state: state}
type cast = {castTimeMs: float}
type castContext = {event: cast}
type castCapture = {end: float}
type chatCapture = {label: string}
type captured<'value> = {capture: 'value}
type decision = {state: state}
type alert = {messageKey: string}
type cue = {alerts: array<alert>}
type response<'value> = {evaluate: captured<'value> => cue}
type group = {id: string, eventGroup: string, events: unknown}
type reused = {
  id: string,
  eventKind: string,
  capture: unit => chatCapture,
  response: response<chatCapture>,
}
@get external leakedLabel: castCapture => option<string> = "label"
external group: group => Compiler.trigger = "%identity"
external reused: reused => Compiler.trigger = "%identity"
let equal = LogTest.equal
let partial = EncounterScenario.partial
let init = (count): state => {count: count}
let boss: Input.actor = {id: "40000001", name: "Boss"}
let catalog = "[messages]\nwarning=\"Warning\""
let compile = (id, count, triggers) =>
  Compiler.compileEncounter(
    {
      id,
      zoneId: One("123"),
      initialState: Replay.raw(() => init(count)),
      triggers,
    },
    None,
    {en: catalog, ko: catalog},
  )
let run = (registration: Compiler.registration, inputs) =>
  Driver.runEncounter(
    Replay.raw(registration.encounter),
    [Input.zone(1.0, 0.0, "123")->Driver.wire]->Array.concat(inputs),
    None,
    None,
  )

Vitest.verify(
  "isolates grouped handlers and executes their captures through the existing engine",
  () => {
    let chatResponse: response<chatCapture> = {
      evaluate: ({capture}) => {alerts: [{messageKey: capture.label}]},
    }
    let dispatch = group({
      id: "grouped",
      eventGroup: "observations",
      events: Replay.raw({
        "gameLog": {
          "match": {"code": "0038", "text": "observe"},
          "capture": (): chatCapture => {label: "warning"},
          "delayMs": 10.0,
          "response": chatResponse,
          "postRun": ({state}: stateContext): decision => {state: init(state.count +. 1.0)},
        },
        "StartsUsing": {
          "capture": ({event}: castContext): castCapture => {end: event.castTimeMs},
          "delayMs": ({capture}: captured<castCapture>) => {
            equal(leakedLabel(capture), None)
            capture.end
          },
          "postRun": ({capture}: captured<castCapture>): decision => {state: init(capture.end)},
        },
        "ActionEffect": {"postRun": () => None},
      }),
    })
    let result = run(
      compile("explicit-captures", 1.0, [dispatch]),
      [
        Driver.wire({
          "kind": "log",
          "elapsedMs": 1.0,
          "line": "[12:00:00.000] ChatLog 00:0038::observe",
        }),
        Input.log(3.0, 2.0, Input.cast("1234", boss, None, None))->Driver.wire,
        Driver.wire({"kind": "tick", "elapsedMs": 11.0}),
        Driver.wire({"kind": "tick", "elapsedMs": 1502.0}),
      ],
    )
    equal(result.failures, [])
    let beforeCast = result.frames->Array.find(frame => frame.elapsedMs == 11.0)->Option.getOrThrow
    equal(beforeCast.sharedState, init(2.0))
    equal(result.session.sharedState, init(1500.0))
    partial(result.alerts, [{"messageKey": "warning", "dueMs": 11.0}])
  },
)

Vitest.verify("compiles and executes reusable responses with matching captures", () => {
  let capture = (): chatCapture => {label: "WARNING"}
  let response: response<chatCapture> = {
    evaluate: ({capture}) => {alerts: [{messageKey: capture.label->String.toLowerCase}]},
  }
  let registration = compile(
    "reused",
    0.0,
    [
      reused({id: "single", eventKind: "StartsUsing", capture, response}),
      group({
        id: "group",
        eventGroup: "casts",
        events: Replay.raw({"StartsUsing": {"capture": capture, "response": response}}),
      }),
    ],
  )
  let result = run(
    registration,
    [Input.log(2.0, 1.0, Input.cast("1234", boss, None, None))->Driver.wire],
  )
  equal(result.failures, [])
  equal(
    result.alerts->Array.map((alert: SessionFrame.alert) => alert.messageKey),
    ["warning", "warning"],
  )
})
