module Input = CombatInputFixture
module Authoring = EncounterDefinition
type history = {history: array<float>}
type state = {count: float, nested: history}
type counterContext = CombatContext.input<state>
type counterDecision = {alerts: array<Callouts.alert>}
type castHandler = {
  match: TriggerMatch.t,
  condition: counterContext => bool,
  updateState: counterContext => state,
  postRun: counterContext => counterDecision,
}
type group<'events> = {id: string, eventGroup: string, events: 'events}
external group: group<'events> => EncounterCompiler.trigger = "%identity"
type actionKind = Ability | NetworkAOEAbility
type action = {kind: actionKind, lineType: string}
type actionContext = {event: action}
type actionAlert = {messageKey: string, values: dict<string>}
type actionDecision = {alerts: array<actionAlert>}
type actionRule = {...EncounterCompiler.trigger, postRun: actionContext => actionDecision}
external actionRule: actionRule => EncounterCompiler.trigger = "%identity"
type count = {count: int}
type tally = {state: count}
type actionHandler = {match: TriggerMatch.t, updateState: tally => count}

let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let boss: Input.actor = {id: "40000001", name: "Boss"}
let compile = (id, triggers, ~initialState=?, catalog) =>
  EncounterCompiler.compileEncounter(
    {id, zoneId: One("123"), triggers, ?initialState},
    None,
    {en: catalog, ko: catalog},
  )
let enter = () => Replay.raw(Input.zone(1.0, 0.0, "123"))
let log = (sequence, elapsedMs, line) => Replay.raw(Input.log(sequence, elapsedMs, line))
let replay = (registration: EncounterCompiler.registration, inputs) =>
  Replay.run(Replay.raw(registration.encounter), Replay.raw([enter()]->Array.concat(inputs)), None)
let actionName = (kind: actionKind) =>
  switch kind {
  | Ability => "Ability"
  | NetworkAOEAbility => "NetworkAOEAbility"
  }

Vitest.verify(
  "runs grouped callbacks with typed state, actor methods and returned decisions",
  () => {
    let initial: state = {count: 0.0, nested: {history: []}}
    let handler: castHandler = {
      match: dict{"abilityId": Replay.raw("ABCD")},
      condition: ({event, world}) => world.actor(Some(event.sourceId)).matches("40000001"),
      updateState: ({state}) => {
        let count = state.count +. 1.0
        {count, nested: {history: state.nested.history->Array.concat([count])}}
      },
      postRun: ({state}) => {
        alerts: [Callouts.callout("count", Some({values: dict{"count": Replay.raw(state.count)}}))],
      },
    }
    let registration = compile(
      "api-example",
      [group({id: "counter", eventGroup: "casts", events: {"StartsUsing": handler}})],
      ~initialState=Replay.raw(() => initial),
      "[messages]\ncount=\"Count {{count}}\"",
    )
    let result = replay(registration, [log(2.0, 1.0, Input.cast("ABCD", boss, None, None))])
    equal(result.current.sharedState, {"count": 1.0, "nested": {"history": [1.0]}})
    partial(result.current.alerts, [{"messageKey": "count", "values": {"count": 1.0}}])
    equal(initial, {count: 0.0, nested: {history: []}})
    equal(result.current.contentFailures, [])
  },
)

Vitest.verify(
  "matches both action-effect families with shared suppression and keeps the original observations",
  () => {
    let match = dict{"abilityId": Replay.raw("ABCD")}
    let combined = actionRule({
      id: "combined",
      eventKind: "ActionEffect",
      match,
      suppressMs: Replay.raw(500.0),
      postRun: ({event}) => {
        alerts: [
          {
            messageKey: "combined",
            values: dict{"family": actionName(event.kind), "lineType": event.lineType},
          },
        ],
      },
    })
    let single: EncounterCompiler.trigger = {
      id: "single",
      eventKind: "Ability",
      match,
      alert: {messageKey: "single"},
    }
    let multiple: EncounterCompiler.trigger = {
      id: "multiple",
      eventKind: "NetworkAOEAbility",
      match,
      alert: {messageKey: "multiple"},
    }
    let registration = compile(
      "actions",
      [combined, single, multiple],
      "[messages]\ncombined=\"{{family}} {{lineType}}\"\nsingle=\"Single\"\nmultiple=\"Multiple\"",
    )
    let single = Input.action("ABCD", boss, None)
    let multiple = single->String.replace("21|", "22|")
    let {frames} = replay(
      registration,
      [log(2.0, 0.0, single), log(3.0, 1.0, multiple), log(4.0, 500.0, multiple)],
    )
    let keys = index => at(frames, index).alerts->Array.map(alert => alert.SessionFrame.messageKey)
    equal(keys(1), ["combined", "single"])
    equal(keys(2), ["multiple"])
    partial(
      at(frames, 3).alerts,
      [
        Replay.raw({
          "messageKey": "combined",
          "values": {"family": "NetworkAOEAbility", "lineType": "22"},
        }),
        Replay.raw({"messageKey": "multiple"}),
      ],
    )
  },
)

Vitest.verify(
  "allows physical and combined action handlers with distinct filters in the same mechanic",
  () => {
    let handler = (ability): actionHandler => {
      match: dict{"abilityId": Replay.raw(ability)},
      updateState: ({state}) => {count: state.count + 1},
    }
    let registration = compile(
      "mixed-actions",
      [
        group({
          id: "actions",
          eventGroup: "actions",
          events: {
            "Ability": handler("AAAA"),
            "ActionEffect": handler("BBBB"),
          },
        }),
      ],
      ~initialState=Replay.raw(() => {count: 0}),
      "",
    )
    let {current} = replay(
      registration,
      [
        log(2.0, 1.0, Input.action("AAAA", boss, None)),
        log(3.0, 2.0, Input.action("BBBB", boss, None)->String.replace("21|", "22|")),
      ],
    )
    equal(current.sharedState, {count: 2})
  },
)
