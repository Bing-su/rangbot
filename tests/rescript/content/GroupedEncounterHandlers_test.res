module Compiler = EncounterCompiler
module Input = CombatInputFixture
module Driver = EncounterDriver
type state = {rotDurationMs: Null.t<float>, count: int}
type effect = {targetId: option<string>, durationMs: float}
type effectContext = {event: effect, world: CombatContext.world, state: state}
type group<'events> = {
  id: string,
  scope: string,
  eventGroup: string,
  match?: TriggerMatch.t,
  condition?: effectContext => bool,
  events: 'events,
}
external group: group<'events> => Compiler.trigger = "%identity"
type cast = {castTimeMs: float}
type castContext = {event: cast, state: state}
type resolution = {duration: ContentRuntime.value, count: int, castTime: float}
type resolve = {...Compiler.trigger, resolve: castContext => resolution}
external resolved: resolve => Compiler.trigger = "%identity"
external timelineFrame: SessionTimelineCues.frame => TimelineState.frame = "%identity"
@val @scope("Number") external nan: float = "NaN"
@val @scope("Object") external setPrototype: ('object, Null.t<unit>) => 'object = "setPrototypeOf"

let equal = LogTest.equal
let at = EncounterScenario.at
let initialState = (): state => {rotDurationMs: Null.null, count: 0}
let track = group({
  id: "track-rot",
  scope: "encounter",
  eventGroup: "rot",
  match: dict{
    "phase": Replay.raw(["opening/main", "finale/main"]),
    "effectId": Replay.raw(["D65", "DC6"]),
  },
  condition: ({event, world}) => ActorIdentity.sameActor(event.targetId, world.player.id),
  events: {
    "GainsEffect": {
      "match": {"effectId": "D65", "durationMs": 4000},
      "updateState": ({event, state}: effectContext) => {
        rotDurationMs: Null.make(event.durationMs),
        count: state.count + 1,
      },
    },
    "LosesEffect": {
      "updateState": ({state}: effectContext) => {...state, rotDurationMs: Null.null},
    },
  },
})
let readRot = resolved({
  id: "read-rot-on-cast",
  scope: "encounter",
  eventKind: "StartsUsing",
  match: dict{"abilityId": Replay.raw("B01")},
  alert: {messageKey: "rot"},
  resolve: ({event, state}) => {
    let duration =
      state.rotDurationMs
      ->Null.toOption
      ->Option.mapOr(ContentRuntime.Text("unknown"), duration => ContentRuntime.Number(duration))
    {duration, count: state.count, castTime: event.castTimeMs}
  },
})
let timeline = `timeline 2 "Mixed triggers" {
    start "GameLog" code="0038" line="start"
    wipe "GameLog" code="0038" line="wipe"
    phase opening {
        step main {
            enter "GameLog" code="0038" line="start"
        }
    }
    phase middle {
        step main {
            enter "GameLog" code="0038" line="middle"
        }
    }
    phase finale {
        step main {
            enter "GameLog" code="0038" line="finale"
        }
    }
}
`
let catalog = "[messages]\nrot = \"{{duration}} {{count}} {{castTime}}\""
let gain = (effectId, target, ~duration=4, ()) =>
  `StatusAdd 1A:${effectId}:Rot:${Int.toString(
      duration,
    )}.00:40000001:Boss:${target}:Player:00:50000:50000`
let cast = "StartsCasting 14:40000001:Boss:B01:Read:10FF0001:Player:2.00:0:0:0:0"
let compile = (id, triggers, ~initialize=initialState, catalog) =>
  Compiler.compileEncounter(
    {
      id,
      zoneId: One("123"),
      initialState: Replay.raw(initialize),
      triggers,
    },
    Some(timeline),
    {en: catalog, ko: catalog},
  )
let run = (registration: Compiler.registration, lines, ~source=?) => {
  let inputs =
    lines->Array.mapWithIndex((line, index) =>
      Input.log(Int.toFloat(index + 1), Int.toFloat(index), line)->Driver.wire
    )
  Driver.runEncounter(Replay.raw(registration.encounter), inputs, source, None)
}
let keys = alerts => alerts->Array.map((alert: SessionFrame.alert) => alert.messageKey)
let values = alerts => alerts->Array.map(alert => alert.SessionFrame.values)

["d65", "D65"]->Array.forEach(effectId =>
  Vitest.verify(
    "normalizes " ++ effectId ++ " conditions before group intersection and event matching",
    () => {
      let rot = group({
        id: "rot",
        scope: "encounter",
        eventGroup: "effects",
        match: dict{"effectId": Replay.raw([effectId, "dc6"])},
        events: {
          "GainsEffect": {"match": {"effectId": "D65"}, "alert": {"messageKey": "gained"}},
          "LosesEffect": {"match": {"effectId": "d65"}, "alert": {"messageKey": "lost"}},
        },
      })
      let castRule: Compiler.trigger = {
        id: "cast",
        scope: "encounter",
        eventKind: "StartsUsing",
        match: dict{"abilityId": Replay.raw(["b01", "b02"])},
        alert: {messageKey: "cast"},
      }
      let registration = compile(
        "normalized-matches",
        [rot, castRule],
        "[messages]\ngained=\"Gained\"\nlost=\"Lost\"\ncast=\"Cast\"",
      )
      let result = run(
        registration,
        [
          "Territory 01:123:Example",
          "ChatLog 00:0038::start",
          gain("d65", "10FF0001", ()),
          "StatusRemove 1E:d65:Rot:0.00:40000001:Boss:10FF0001:Player:00:50000:50000",
          cast,
        ],
      )
      equal(keys(result.alerts), ["gained", "lost", "cast"])
    },
  )
)

Vitest.verify(
  "dispatches mixed rules once and preserves fight state across phases until wipe",
  () => {
    let result = run(
      compile("mixed-rot", [track, readRot], catalog),
      [
        "Territory 01:123:Example",
        "ChangePrimaryPlayer 02:10FF0001:Player",
        "ChatLog 00:0038::start",
        gain("DC6", "10FF0001", ()),
        gain("D65", "10FF0001", ~duration=5, ()),
        gain("D65", "10FF0002", ()),
        gain("D65", "10FF0001", ()),
        "ChatLog 00:0038::middle",
        gain("D65", "10FF0001", ()),
        cast,
        "ChatLog 00:0038::finale",
        "StatusRemove 1E:D65:Rot:0.00:40000001:Boss:10FF0001:Player:00:50000:50000",
        cast,
        "ChatLog 00:0038::wipe",
        "ChatLog 00:0038::start",
        cast,
      ],
      ~source="mixed-rot",
    )
    equal(
      values(result.alerts),
      [
        Replay.raw({"duration": 4000, "count": 1, "castTime": 2000}),
        Replay.raw({"duration": "unknown", "count": 1, "castTime": 2000}),
        Replay.raw({"duration": "unknown", "count": 0, "castTime": 2000}),
      ],
    )
  },
)

external malformedState: {"rotDurationMs": Null.t<float>, "count": float} => state = "%identity"
Vitest.verify("contains a failed fight initializer and retries on a new fight", () => {
  let first = ref(true)
  let initialize = () => {
    if first.contents {
      first := false
      malformedState({"rotDurationMs": Null.null, "count": nan})
    } else {
      initialState()
    }
  }
  let {frames} = run(
    compile("mixed-rot", [track, readRot], ~initialize, catalog),
    [
      "Territory 01:123:Example",
      "ChangePrimaryPlayer 02:10FF0001:Player",
      "ChatLog 00:0038::start",
      gain("D65", "10FF0001", ()),
      cast,
      "ChatLog 00:0038::wipe",
      "ChatLog 00:0038::start",
      cast,
    ],
  )
  let started = at(frames, 2)
  equal(
    started.contentFailures,
    [{"hook": "initialState", "messageKey": "initialState", "reason": "invalidResult"}],
  )
  equal(started.structured->Option.map(state => timelineFrame(state.frame).running), Some(true))
  equal(at(frames, 4).alerts, [])
  equal(values(at(frames, 7).alerts), [{"duration": "unknown", "count": 0, "castTime": 2000}])
})

[
  Replay.raw(setPrototype({"logText": "ready", "mode": "prefix"}, Null.null)),
  Replay.raw(setPrototype({"value": "ready: ", "mode": "prefix"}, Null.null)),
]->Array.forEach(filter =>
  Vitest.verify(
    "uses the narrower prefix for host subscriptions and replay with " ++ Driver.json(filter),
    () => {
      let ready = group({
        id: "ready",
        scope: "encounter",
        eventGroup: "chat",
        match: dict{"text": Replay.raw("ready")},
        events: {
          "gameLog": {"match": {"code": "0038", "text": filter}, "alert": {"messageKey": "ready"}},
        },
      })
      let registration = compile(
        "chat-prefix",
        [ready],
        "[messages]\nready = \"Ready\"\n[logText]\nready = \"ready: \"",
      )
      let {frames} = run(
        registration,
        [
          "Territory 01:123:Example",
          "ChatLog 00:0038::start",
          "ChatLog 00:0038::ready now",
          "ChatLog 00:0038::not ready: Player",
          "ChatLog 00:0038::ready: Player",
        ],
      )
      let rules = ChatRules.fromEncounters([Replay.raw(registration.encounter)])
      equal(
        rules->Array.some(
          rule =>
            rule.ChatRuleCodecs.code == "0038" && rule.mode == Prefix && rule.text == "ready: ",
        ),
        true,
      )
      equal(frames->Array.map(frame => keys(frame.alerts)), [[], [], [], [], ["ready"]])
    },
  )
)
