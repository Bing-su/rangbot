module Fields = LogEventTypes
module Adapter = InputAdapter
module World = WorldState
let equal = LogTest.equal
let matches = (actual, expected) => actual->Vitest.expect->Vitest.matches(expected)
let read = LogInput.read
external raw: 'value => unknown = "%identity"
@val @scope("JSON") external stringify: 'value => string = "stringify"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@send external identical: (Vitest.matcher, 'value) => unit = "toBe"
@val @scope("Object") external assign: (dict<unit>, unknown, 'fields) => unknown = "assign"
@get external availability: RuleTask.values => string = "availability"

type example = {name: string, line: string}
@module("$project/tests/fixtures/protocol-log-examples.json")
external examples: array<example> = "default"

type form = Network | Display
let formats = [(Network, "network"), (Display, "display")]
let line = (code, fields, format) => {
  switch format {
  | Network =>
    [code, "2026-11-03T12:00:00+09:00"]
    ->Array.concat(fields)
    ->Array.concat(["0123456789abcdef"])
    ->Array.join("|")
  | Display =>
    let hex = code->Float.fromString->Option.getOrThrow->LogTest.Check.hex->String.toUpperCase
    `[12:00:00.000] ${code} ${hex}:${fields->Array.join(":")}`
  }
}

let cases = [
  (
    "ActorMove",
    "270",
    raw({
      "heading": -2.2034,
      "id": "4000F1D3",
      "moveType": "0014",
      "x": 102.0539,
      "y": 118.1982,
      "z": 0.2136,
    }),
  ),
  (
    "ActorSetPos",
    "271",
    raw({"heading": -2.3563, "id": "4000F3B7", "x": 116.2635, "y": 116.2635, "z": 0}),
  ),
  (
    "SpawnNpcExtra",
    "272",
    raw({"animationState": "01", "id": "4000226B", "parentId": "E0000000", "tetherId": "0000"}),
  ),
  (
    "ActorControlExtra",
    "273",
    raw({
      "category": "003E",
      "id": "4000A145",
      "param1": "1",
      "param2": "0",
      "param3": "0",
      "param4": "0",
    }),
  ),
  (
    "ActorControlSelfExtra",
    "274",
    raw({
      "category": "020F",
      "id": "10001234",
      "param1": "04D0",
      "param2": "0",
      "param3": "93E0",
      "param4": "0",
      "param5": "0",
      "param6": "0",
    }),
  ),
]
let movement = ["40000001", "-1.2500", "0002", "0014", "-10.5000", "0.0000", "25.1250"]
let control = ["10000001", "FFFF", "FFFFFFFF", "0", "00000000", "abcdef12", "1", "2"]
let encounter = raw(WireEncounterFixture.example)
let zone = "[12:00:00.000] Territory 01:123:Example"
let move = line("270", movement, Network)
let removed = line("261", ["Remove", "40000001"], Network)
let cast = line(
  "20",
  ["40000001", "Boss", "ABCD", "Attack", "E0000000", "", "1.50", "0", "0", "0", "0"],
  Network,
)

let envelope = (sourceId, elapsedMs, sequence, line) =>
  raw({
    "sourceId": sourceId,
    "kind": "log",
    "imported": false,
    "elapsedMs": elapsedMs,
    "sequence": sequence,
    "line": line,
  })
let ordered = (source, lines) =>
  lines->Array.mapWithIndex((line, index) => envelope(source, index, index + 1, line))
let timed = (source, lines) =>
  lines->Array.mapWithIndex(((at, line), index) => envelope(source, at, index + 1, line))
let replay = (encounter, source, input) => Replay.runOrdered(encounter, source, input, None)
let position = (frame: SessionFrame.t, actorId, age) =>
  World.queries(frame.world, frame.elapsedMs, None).actorPosition(actorId, {maxAgeMs: age})
let positionKind = result =>
  switch result {
  | ActorPositions.Unobserved(_) => "unobserved"
  | ActorPositions.Available(_) => "available"
  | ActorPositions.Stale(_) => "stale"
  | ActorPositions.Invalidated(_) => "invalidated"
  }

cases->Array.forEach(((kind, lineType, fields)) => {
  Vitest.verify(`reads ${kind} from both source representations without redefining fields`, () => {
    let sources = examples->Array.filter(example => example.name == kind)
    equal(sources->Array.length, 2)
    sources->Array.forEach(
      source => {
        let result = read(source.line)
        switch result.parsed {
        | Event({event}) =>
          matches(
            event,
            assign(
              Dict.make(),
              fields,
              {"kind": kind, "lineType": lineType, "messageType": lineType},
            ),
          )
          equal(ZodSchema.parse(LogEventCodecs.schema, event), event)
          equal(LogTest.frozen(event), true)
          equal(result.record->Option.map(record => record.raw), Some(source.line))
        | _ => JsError.throwWithMessage("Missing actor observation")
        }
      },
    )
  })
})

formats->Array.forEach(((format, label)) => {
  Vitest.verify(`retains unknown words, sentinels and category parameters in ${label} form`, () => {
    let moved = read(line("270", movement, format))
    let controlled = read(line("274", control, format))
    matches(
      moved.parsed,
      {
        "kind": "event",
        "event": {"heading": -1.25, "moveType": "0014", "x": -10.5, "y": 0, "z": 25.125},
      },
    )
    equal(moved.record->Option.flatMap(record => record.rawFields[4]), Some("0002"))
    matches(
      controlled.parsed,
      {
        "kind": "event",
        "event": {
          "category": "FFFF",
          "param1": "FFFFFFFF",
          "param2": "0",
          "param3": "00000000",
          "param4": "abcdef12",
          "param5": "1",
          "param6": "2",
        },
      },
    )
  })
})

[
  ("270", movement, 0, "400000001"),
  ("270", movement, 1, "NaN"),
  ("270", movement, 1, "Infinity"),
  ("270", movement, 3, "001G"),
  ("270", movement, 4, ""),
  ("270", movement, 4, " 1.0"),
  ("270", movement, 4, "1e3"),
  ("270", movement, 4, "1.5bad"),
  ("270", movement, 4, "9"->String.repeat(400)),
  ("271", movement, 6, "-Infinity"),
  ("274", control, 1, "10000"),
  ("274", control, 2, "100000000"),
  ("274", control, 5, "-1"),
  ("274", control, 7, ""),
  ("272", ["40000001", "E0000000", "0000", "00"], 3, "100"),
]->Array.forEach(((code, fields, index, value)) => {
  Vitest.verify(
    `rejects malformed ${code} field ${Int.toString(index)} = ${value} in either representation`,
    () => {
      let malformed = Array.copy(fields)
      malformed->Array.setUnsafe(index, value)
      formats->Array.forEach(
        ((format, _label)) => {
          let result = read(line(code, malformed, format))
          equal(result.parsed, Fields.Invalid({}))
          equal(result.record->Option.map(record => record.lineType), Some(code))
        },
      )
    },
  )
})

Vitest.verify("preserves actor movement observations", () => {
  switch read(move).parsed {
  | Event({event: ActorMove({x, moveType})}) =>
    equal(x, -10.5)
    equal(moveType, "0014")
  | _ => JsError.throwWithMessage("Missing actor movement")
  }
})

Vitest.verify("rejects a malformed actor record atomically through the ordered session", () => {
  let initial = Adapter.create(encounter, "actors", None)
  let valid = Adapter.step(initial, envelope("actors", 0, 1, move)).state
  let before = stringify(valid)
  let malformed = line("274", control->Array.slice(~start=0, ~end=-1)->Array.concat(["G"]), Network)
  (() => Adapter.step(valid, envelope("actors", 1, 2, malformed)))
  ->Vitest.expect
  ->throws("Invalid supported ACT log line")
  equal(stringify(valid), before)
  equal(valid.session.record->Option.map(record => record.kind), Some("ActorMove"))
  equal(valid.session.alerts, [])
})

Vitest.verify(
  "uses complete combatant-memory position groups without refreshing from partial deltas",
  () => {
    let source = "memory-positions"
    let complete = ["Change", "40000001", "PosX", "0", "PosY", "-2", "PosZ", "3", "Heading", "-1.5"]
    let records = [
      zone,
      line("261", complete, Network),
      line("261", ["Change", "40000001", "PosX", "9"], Network),
      line("261", complete->Array.concat(["PosX", "10"]), Network),
      line("261", ["Add", "40000001", "Name", "Replacement"], Network),
      line("261", complete, Network),
      removed,
    ]
    let result = replay(encounter, source, ordered(source, records))
    let samples = result.frames->Array.map(frame => position(frame.state.session, "40000001", 0.0))
    equal(
      samples->Array.map(positionKind),
      ["unobserved", "available", "stale", "stale", "invalidated", "available", "invalidated"],
    )
    matches(
      samples[1],
      {
        "observation": {
          "event": {"heading": -1.5, "kind": "CombatantMemory", "x": 0, "y": -2, "z": 3},
        },
      },
    )
  },
)

Vitest.verify(
  "retains movement only in its territory and removes explicit actor departures",
  () => {
    let step = (state, record, sequence) =>
      Adapter.step(state, envelope("actors", sequence, sequence, record)).state
    let beforeZone = step(Adapter.create(encounter, "actors", None), move, 1)
    let entered = step(beforeZone, zone, 2)
    let observed = step(entered, move, 3)
    let removedFrame = step(observed, removed, 4)
    let repeated = step(removedFrame, removed, 5)
    let resumed = step(repeated, move, 6)
    let original = () =>
      switch position(observed.session, "40000001", 0.0) {
      | Available({observation}) => observation
      | _ => JsError.throwWithMessage("Expected the original movement sample")
      }
    let first = original()
    equal(positionKind(position(beforeZone.session, "40000001", 0.0)), "unobserved")
    matches(first, {"elapsedMs": 3, "event": {"kind": "ActorMove", "y": 0}, "sequence": 3})
    equal(
      position(removedFrame.session, "40000001", 0.0),
      {
        "elapsedMs": 4,
        "kind": "invalidated",
        "reason": "CombatantMemory",
        "sequence": 4,
      },
    )
    equal(
      position(repeated.session, "40000001", 0.0),
      position(removedFrame.session, "40000001", 0.0),
    )
    let afterReset = (session: SessionFrame.t) =>
      World.queries(session.world, session.elapsedMs, Some(5.0)).actorPosition(
        "40000001",
        {maxAgeMs: 10.0},
      )
    equal(afterReset(observed.session), ActorPositions.Invalidated({reason: BeforeEncounter}))
    equal(afterReset(repeated.session), ActorPositions.Invalidated({reason: BeforeEncounter}))
    equal(position(removedFrame.session, "40000002", 0.0), ActorPositions.Unobserved({}))
    matches(
      position(resumed.session, "40000001", 0.0),
      {"kind": "available", "observation": {"sequence": 6}},
    )
    original()->Vitest.expect->identical(first)
  },
)

type castEvent = {sourceId: string}
type context = {world: World.queries, event: castEvent}
let castPosition = ({world, event}: context, maxAgeMs) =>
  world.actorPosition(event.sourceId, {maxAgeMs: maxAgeMs})->positionKind
let selector = {"eventKind": "StartsUsing", "match": {"abilityId": "ABCD"}}
let positionSession = (title, rules) =>
  raw({
    "zoneId": "123",
    "timeline": `timeline 2 "${title}" { start "StartsUsing" id="ABCD";}`,
    "encounterLogRules": rules,
  })

Vitest.verify("exposes the same ordered position evidence to cast conditions and resolvers", () => {
  let definition = positionSession(
    "Positions",
    [
      raw({
        "id": "position",
        "on": selector,
        "scope": "encounter",
        "alert": {"messageKey": "position"},
        "resolve": context => {"availability": castPosition(context, 5.0)},
      }),
      raw({
        "id": "sameTimePosition",
        "on": selector,
        "scope": "encounter",
        "condition": context => castPosition(context, 0.0) == "available",
        "alert": {"messageKey": "sameTimePosition"},
      }),
    ],
  )
  let logs = timed("actors", [(0, zone), (2, cast), (2, move), (2, cast), (7, cast), (8, cast)])
  let frames = replay(definition, "actors", logs).frames
  let alertAt = (frame: Adapter.result, index) => frame.state.session.alerts[index]
  equal(
    frames->Array.map(frame =>
      alertAt(frame, 0)->Option.flatMap(alert => alert.values->Option.map(availability))
    ),
    [None, Some("unobserved"), None, Some("available"), Some("available"), Some("stale")],
  )
  equal(
    frames->Array.map(frame => alertAt(frame, 1)->Option.map(alert => alert.messageKey)),
    [None, None, None, Some("sameTimePosition"), None, None],
  )
})

Vitest.verify(
  "seeds positions from complete combatant additions and invalidates a reused ID with blank coordinates",
  () => {
    let id = "40000001"
    let data = [id, "Boss", "00", "01", "0000", "00", "", "0", "0", "1", "1", "0", "0", "0", "0"]
    let spawn = x => line("03", data->Array.concat([x, "1", "2", "0"]), Network)
    let frames = replay(
      encounter,
      "actors",
      ordered("actors", [zone, spawn("0"), move, spawn("")]),
    ).frames
    matches(
      frames->Array.map(frame => position(frame.state.session, id, 0.0)),
      [
        raw({"kind": "unobserved"}),
        raw({"kind": "available", "observation": {"event": {"kind": "AddedCombatant", "x": 0}}}),
        raw({"kind": "available", "observation": {"event": {"kind": "ActorMove"}}}),
        raw({"kind": "invalidated", "reason": "AddedCombatant", "sequence": 4}),
      ],
    )
  },
)

Vitest.verify("checks a delayed cast alert against current world evidence before delivery", () => {
  let guarded = (id, guard) =>
    raw({
      "id": id,
      "on": selector,
      "scope": "encounter",
      "delayMs": 10,
      "guard": guard,
      "alert": {"messageKey": id},
    })
  let definition = positionSession(
    "Guarded positions",
    [
      guarded("throwingGuard", () => JsError.throwWithMessage("fixture guard failure")),
      guarded("invalidGuard", () => "invalid"),
      guarded("guardedPosition", context => castPosition(context, 20.0) == "available"),
    ],
  )
  let initial = timed("actors", [(0, zone), (1, move), (2, cast)])
  let tick = sequence =>
    raw({"sourceId": "actors", "elapsedMs": 12, "kind": "tick", "sequence": sequence})
  let delivered = replay(definition, "actors", initial->Array.concat([tick(4)])).current.session
  // Close the instant after removal so the delayed guard sees the invalidation.
  let withdrawn = replay(
    definition,
    "actors",
    initial->Array.concat([envelope("actors", 12, 4, removed), tick(5)]),
  ).current.session
  matches(delivered.alerts, [{"messageKey": "guardedPosition"}])
  equal(
    delivered.contentFailures,
    [
      {"hook": "logRule", "messageKey": "throwingGuard", "reason": "exception"},
      {"hook": "logRule", "messageKey": "invalidGuard", "reason": "invalidResult"},
    ],
  )
  equal(withdrawn.alerts, [])
  equal(withdrawn.logRuleTasks, [])
  equal(withdrawn.sequence, Some(5.0))
  equal(position(withdrawn, "40000001", 20.0)->positionKind, "invalidated")
})

type watchState = {watching: bool}
type hasWatch = {state: option<watchState>}
type memory = {id: string, entries: array<(string, string)>}
type memoryContext = {event: memory}
let echo = text => "[12:00:00.000] ChatLog 00:0038::" ++ text

Vitest.verify(
  "arms a one-shot cast watch with chat and consumes it on a matching memory record",
  () => {
    let definition = raw({
      "zoneId": "123",
      "timeline": `timeline 2 "Cast watch" {
      start "GameLog" code="0038" line="start"
      wipe "GameLog" code="0038" line="wipe"
    }`,
      "initialState": (): watchState => {watching: false},
      "messageContract": {"castSeen": ["actorId", "spellId"]},
      "encounterLogRules": [
        raw({
          "id": "arm",
          "on": {"eventKind": "gameLog", "match": {"code": "0038", "text": "watch cast"}},
          "scope": "encounter",
          "updateState": (): watchState => {watching: true},
        }),
        raw({
          "id": "cast",
          "on": {"eventKind": "CombatantMemory", "match": {"change": ["Add", "Change"]}},
          "scope": "encounter",
          "condition": ({state}: hasWatch) => state->Option.mapOr(false, state => state.watching),
          "postRun": ({event}: memoryContext) => {
            let fields = Map.fromArray(event.entries)
            switch (fields->Map.get("IsCasting1"), fields->Map.get("CastBuffID")) {
            | (Some("1"), Some(spellId)) if spellId != "" =>
              Some({
                "state": {"watching": false},
                "alerts": [
                  {"messageKey": "castSeen", "values": {"actorId": event.id, "spellId": spellId}},
                ],
              })
            | _ => None
            }
          },
        }),
      ],
    })
    let active = line(
      "261",
      ["Change", "40000001", "IsCasting1", "1", "CastBuffID", "123"],
      Network,
    )
    let incomplete = line("261", ["Change", "40000001", "IsCasting1", "1"], Network)
    let logs = [
      zone,
      echo("start"),
      active,
      echo("watch cast"),
      incomplete,
      active,
      active,
      echo("watch cast"),
      echo("wipe"),
      echo("start"),
      active,
    ]
    let result = replay(definition, "cast-watch", ordered("cast-watch", logs))
    equal(
      result.frames->Array.flatMap(frame => frame.state.session.alerts),
      [
        {
          "scope": "encounter",
          "dueMs": 5,
          "instruction": None,
          "messageKey": "castSeen",
          "values": {"actorId": "40000001", "spellId": "123"},
        },
      ],
    )
  },
)
