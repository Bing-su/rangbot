module Compiler = EncounterCompiler
module Driver = EncounterDriver
module Input = CombatInputFixture
module Routed = EncounterRouter
type state = {actors: array<string>}
type castContext = {state: state, event: {"sourceId": string}}
type collect = {...Compiler.trigger, updateState: castContext => state, delayMs: float}
type timed = {...Compiler.trigger, delayMs: float}
type transition =
  | @as("entered") Entered
  | @as("left") Left
  | @as("changed") Changed
type triggerReset = {combatTransition: transition}
type condition = {state: state}
type openingCue = {
  id: string,
  on: Compiler.cue,
  condition: condition => bool,
  alert: Compiler.alert,
}
type scheduledCue = {id: string, on: Compiler.cue, alert: {"messageKey": string, "delayMs": float}}

external collect: collect => Compiler.trigger = "%identity"
external timed: timed => Compiler.trigger = "%identity"
external reset: triggerReset => Compiler.reset = "%identity"
external openingCue: openingCue => Compiler.trigger = "%identity"
external scheduledCue: scheduledCue => Compiler.trigger = "%identity"
external timeline: SessionTimelineCues.frame => TimelineState.frame = "%identity"
@val @scope("JSON") external encode: 'value => string = "stringify"
@val external text: 'value => string = "String"
@val @scope("Object") external assign: ('root, 'patch) => unknown = "assign"
@get external kind: unknown => string = "kind"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@send external throwsMatching: (Vitest.matcher, unknown) => unit = "toThrow"
@module("vite-plus/test") @scope("expect")
external containing: 'value => unknown = "objectContaining"

let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let catalog: ContentCatalog.sources = {
  en: "[messages]\nwarning=\"Warning\"",
  ko: "[messages]\nwarning=\"Warning\"",
}
let zone = Input.zone(1.0, 0.0, "123")->Replay.raw
let log = (sequence, at, body) => Input.log(sequence, at, body)->Replay.raw
let cast = (sequence, at, actor) =>
  log(sequence, at, `StartsCasting 14:${actor}:Boss:ABCD:Attack:E0000000::1.5:0:0:0:0`)
let added = (sequence, at, id) =>
  log(sequence, at, `AddCombatant 03:${id}:Boss:00:5A:0000:00::0:0:100:100:0:0:0:0:100:80:0:0`)
let tick = (sequence, at) => Input.tick(sequence, at)->Replay.raw
let effect = (sequence, at, seconds) =>
  log(
    sequence,
    at,
    `StatusAdd 1A:102D:Effect:${Int.toString(
        seconds,
      )}.00:40000001:Boss:10FF0001:Player:00:50000:50000`,
  )
let collectActors = collect({
  id: "collect",
  scope: "encounter",
  eventKind: "StartsUsing",
  delayMs: 1200.0,
  match: dict{"abilityId": Replay.raw("ABCD")},
  alert: {messageKey: "warning"},
  updateState: ({state, event}) => {actors: state.actors->Array.concat([event["sourceId"]])},
})
let definition: Compiler.definition = {
  id: "observed-encounter",
  zoneId: One("123"),
  triggers: [collectActors],
  initialState: Replay.raw((): state => {actors: []}),
}
let compile = (definition, ~source=?, ~catalog=catalog, ()) =>
  Compiler.compileEncounter(definition, source, catalog)
let withCombatReset = (kind): Compiler.definition => {
  ...definition,
  resetOn: [reset({combatTransition: kind})],
}
let run = (registration: Compiler.registration, inputs) =>
  Driver.runEncounter(
    Replay.raw(registration.encounter),
    inputs->Array.map(Driver.wire),
    None,
    None,
  )

let routeInputs = (registration: Compiler.registration, inputs) => {
  let entry: Routed.route = {
    id: registration.id,
    zoneIds: registration.zoneIds,
    encounter: Replay.raw(registration.encounter),
  }
  let ordered = inputs->Array.map(input =>
    if kind(input) == "log" || kind(input) == "overlayEvent" {
      assign({"sourceId": "ordered", "imported": false}, input)
    } else {
      assign({"sourceId": "ordered"}, input)
    }
  )
  Replay.runRouted([entry], "ordered", ordered, None)
}
let both = (registration, inputs) => [
  run(registration, inputs).frames,
  routeInputs(registration, inputs).frames->Array.map(frame => frame.state.session),
]
let alerts = frames => frames->Array.flatMap((frame: SessionFrame.t) => frame.alerts)
let structured = (session: SessionFrame.t) =>
  session.structured->Option.map(state => timeline(state.frame))
let running = session => structured(session)->Option.map(frame => frame.running)

[
  (Compiler.One("004a8"), ["4A8"]),
  (Compiler.Many(["004a7", "4a8"]), ["4A7", "4A8"]),
]->Array.forEach(((zoneId, expected)) =>
  Vitest.verify("normalizes eligible regions from " ++ encode(zoneId), () => {
    equal(compile({...definition, zoneId}, ()).zoneIds, expected)
  })
)

[Compiler.One("0"), Compiler.Many(["123", "0123"])]->Array.forEach(zoneId =>
  Vitest.verify("rejects invalid eligible regions " ++ encode(zoneId), () => {
    Vitest.expect(() => compile({...definition, zoneId}, ()))->throws("Invalid input")
  })
)

Vitest.verify("rejects missing entries in eligible regions", () => {
  let zoneId = ["123"]
  equal(LogTest.set(zoneId, "length", 2), true)
  Vitest.expect(() => compile({...definition, zoneId: Many(zoneId)}, ()))->throwsMatching(
    containing({"issues": [containing({"path": [1]})]}),
  )
})

Vitest.verify("rejects missing entries in timeline cue IDs", () => {
  let eventId = ["fight/main/hit"]
  equal(LogTest.set(eventId, "length", 2), true)
  let cue: Compiler.trigger = {
    id: "cue",
    on: {eventId: Many(eventId)},
    alert: {messageKey: "warning"},
  }
  Vitest.expect(() => compile({...definition, triggers: [cue]}, ()))->throwsMatching(
    containing({"issues": [containing({"path": [1]})]}),
  )
})

type transport = | @as("numbered") Numbered | @as("overlay") Overlay
let bit = value => value ? "1" : "0"
let combat = (transport, sequence, elapsedMs, inGameCombat, ~producerChanged=true, ()) =>
  switch transport {
  | Overlay =>
    Replay.raw({
      "kind": "overlayEvent",
      "sequence": sequence,
      "elapsedMs": elapsedMs,
      "payload": encode({"type": "InCombat", "inACTCombat": false, "inGameCombat": inGameCombat}),
    })
  | Numbered =>
    log(sequence, elapsedMs, "260 104:0:" ++ bit(inGameCombat) ++ ":0:" ++ bit(producerChanged))
  }

[
  (Numbered, Numbered, Left),
  (Overlay, Overlay, Left),
  (Numbered, Overlay, Changed),
  (Overlay, Numbered, Entered),
]->Array.forEach(((first, second, transition)) =>
  Vitest.verify(
    "uses " ++
    text(first) ++
    " → " ++
    text(second) ++
    " observations to reset on " ++
    text(transition),
    () => {
      let registration = compile(withCombatReset(transition), ())
      let inputs = [
        zone,
        combat(first, 2.0, 50.0, transition != Entered, ()),
        cast(3.0, 100.0, "40000001"),
        combat(second, 4.0, 1299.0, transition == Entered, ~producerChanged=false, ()),
        tick(5.0, 1300.0),
        cast(6.0, 1400.0, "40000002"),
        tick(7.0, 2600.0),
      ]
      let live = run(registration, inputs)
      let routed = routeInputs(registration, inputs)
      let expected = [{"messageKey": "warning", "dueMs": 2600.0}]
      let actors: state = {actors: ["40000002"]}
      partial(live.alerts, expected)
      equal(live.session.sharedState, actors)
      partial(routed.frames->Array.map(frame => frame.state.session)->alerts, expected)
      equal(routed.current.session.sharedState, actors)
    },
  )
)

Vitest.verify("keeps pending work across initial, repeated, and restored combat snapshots", () => {
  let replay = run(
    compile(withCombatReset(Changed), ()),
    [
      zone,
      cast(2.0, 100.0, "40000001"),
      combat(Numbered, 3.0, 200.0, true, ()),
      combat(Overlay, 4.0, 300.0, true, ()),
      Replay.raw({"kind": "combatStateUnavailable", "sequence": 5, "elapsedMs": 400}),
      combat(Overlay, 6.0, 500.0, false, ()),
      tick(7.0, 1300.0),
    ],
  )
  partial(replay.alerts, [{"messageKey": "warning", "dueMs": 1300.0}])
  equal(replay.session.sharedState, {"actors": ["40000001"]})
})

[Numbered, Overlay]->Array.forEach(transport =>
  Vitest.verify(
    "clears old work and starts a fresh timeline on the same " ++
    text(transport) ++ " combat entry",
    () => {
      let messages = "\nopening=\"Opening\"\nscheduled=\"Scheduled\""
      let start: Compiler.cue = {eventId: One("opening")}
      let definition = {
        ...withCombatReset(Entered),
        triggers: [
          collectActors,
          openingCue({
            id: "opening",
            on: start,
            condition: ({state}) => state.actors->Array.length == 0,
            alert: {messageKey: "opening"},
          }),
          scheduledCue({
            id: "scheduled",
            on: start,
            alert: {"messageKey": "scheduled", "delayMs": 1000.0},
          }),
        ],
      }
      let registration = compile(
        definition,
        ~source=`timeline 2 "Combat entry reset" {
      start InCombat inGameCombat="1" isGameEntering="1"
      event opening 0 name="Opening"
    }`,
        ~catalog={en: catalog.en ++ messages, ko: catalog.ko ++ messages},
        (),
      )
      let inputs = [
        zone,
        combat(transport, 2.0, 50.0, false, ()),
        cast(3.0, 100.0, "40000001"),
        combat(transport, 4.0, 300.0, true, ~producerChanged=false, ()),
        combat(transport, 5.0, 400.0, true, ()),
        cast(6.0, 500.0, "40000002"),
        combat(transport, 7.0, 550.0, false, ()),
        combat(transport, 8.0, 600.0, true, ()),
        tick(9.0, 1300.0),
        tick(10.0, 1600.0),
        tick(11.0, 1700.0),
      ]
      both(registration, inputs)->Array.forEach(
        frames => {
          partial(at(frames, 3)->structured, {"running": true, "generation": 1})
          partial(at(frames, 4)->structured, {"running": true, "generation": 1})
          partial(at(frames, 7)->structured, {"running": true, "generation": 2})
          equal(at(frames, 7).sharedState, {"actors": []})
          partial(
            alerts(frames),
            [
              {"messageKey": "opening", "dueMs": 300.0},
              {"messageKey": "opening", "dueMs": 600.0},
              {"messageKey": "scheduled", "dueMs": 1600.0},
            ],
          )
        },
      )
    },
  )
)

Vitest.verify("keeps the explicit log reset when it also matches a combat-entry reset", () => {
  let also: Compiler.reset = {
    eventKind: "InCombat",
    match: dict{"inGameCombat": Replay.raw(true), "isGameChanged": Replay.raw(true)},
  }
  let registration = compile(
    {
      ...definition,
      resetOn: [reset({combatTransition: Entered}), also],
    },
    ~source="timeline 2 \"Explicit reset\" { start InCombat inGameCombat=\"1\" isGameEntering=\"1\"; }",
    (),
  )
  let {frames} = run(
    registration,
    [zone, combat(Numbered, 2.0, 50.0, false, ()), combat(Numbered, 3.0, 100.0, true, ())],
  )
  equal(at(frames, 2).encounterReset, Some(SessionLifecycle.Ended))
  equal(at(frames, 2)->running, Some(false))
})

Vitest.verify("runs a field follow-up without combat, a prior add record or a timeline", () => {
  let replay = run(compile(definition, ()), [zone, cast(2.0, 100.0, "40000001"), tick(3.0, 1300.0)])
  equal(at(replay.frames, 0).mechanicOwner, None)
  equal(replay.session.sharedState, {"actors": ["40000001"]})
  partial(replay.session.alerts, [{"dueMs": 1300.0, "messageKey": "warning"}])
  equal(replay.session.world.combat, None)
})

Vitest.verify("shares state across multiple bosses and preserves it when the actor changes", () => {
  let replay = run(
    compile(definition, ()),
    [zone, cast(2.0, 100.0, "40000001"), cast(3.0, 200.0, "40000002"), tick(4.0, 1400.0)],
  )
  equal(replay.session.sharedState, {"actors": ["40000001", "40000002"]})
  equal(replay.alerts->Array.length, 2)
})

let rooted = {
  ...definition,
  rootActor: Replay.raw((event: EncounterDefinition.rootEvent) =>
    event.kind == "StartsUsing" ? event.sourceId : None
  ),
}

[
  ("40000002", None, [None, None]),
  (
    "0040000002",
    Some("timeline 2 \"Boss\" { start \"StartsUsing\" id=\"ABCD\"; }"),
    [Some(true), Some(false)],
  ),
]->Array.forEach(((id, source, expected)) =>
  Vitest.verify("only resets for a replacement root actor " ++ id, () => {
    let replay = run(
      compile(rooted, ~source?, ()),
      [zone, cast(2.0, 100.0, "40000001"), cast(3.0, 200.0, id), tick(4.0, 1400.0)],
    )
    equal(at(replay.frames, 2).encounterReset, Some(SessionLifecycle.Replaced))
    equal([running(at(replay.frames, 1)), running(at(replay.frames, 2))], expected)
    equal(replay.session.sharedState, {"actors": ["40000002"]})
    equal(replay.session.rootActorId, Some("40000002"))
    equal(replay.session.contentFailures, [])
    equal(replay.alerts->Array.length, 1)
  })
)

Vitest.verify("preserves collection when the KDL clock starts later", () => {
  let registration = compile(
    definition,
    ~source="timeline 2 \"Late clock\" { start \"GameLog\" code=\"0038\" line=\"start\";}",
    (),
  )
  let replay = run(
    registration,
    [
      zone,
      cast(2.0, 100.0, "40000001"),
      log(3.0, 200.0, "ChatLog 00:0038::start"),
      tick(4.0, 1300.0),
    ],
  )
  equal(replay.session.sharedState, {"actors": ["40000001"]})
  equal(replay.session.alerts->Array.length, 1)
})

let logReset: Compiler.reset = {
  eventKind: "gameLog",
  match: dict{
    "code": Replay.raw("0038"),
    "text": Replay.raw("reset"),
  },
}
let resetInputs = () => [
  zone,
  cast(2.0, 100.0, "40000001"),
  log(3.0, 200.0, "ChatLog 00:0038::reset"),
  tick(4.0, 1300.0),
]
Vitest.verify("uses explicit reset signals without needing a KDL file", () => {
  let registration = compile({...definition, resetOn: [logReset]}, ())
  let current = run(registration, resetInputs()).session
  equal(current.alerts, [])
  equal(current.logRuleTasks, [])
  equal(current.mechanicOwner, None)
})

[("10FF0001", 1), ("40000001", 0)]->Array.forEach(((targetId, expected)) =>
  Vitest.verify(
    "treats death target " ++ targetId ++ " as the defeated actor, independently of the attacker",
    () => {
      let replay = run(
        compile(rooted, ()),
        [
          zone,
          cast(2.0, 100.0, "40000001"),
          log(3.0, 200.0, `Death 19:${targetId}:Target:40000001:Boss`),
          tick(4.0, 1300.0),
        ],
      )
      equal(replay.session.alerts->Array.length, expected)
    },
  )
)

Vitest.verify("ignores late casts from a defeated root until that actor is added again", () => {
  let inputs = [
    zone,
    cast(2.0, 100.0, "40000001"),
    log(3.0, 200.0, "Death 19:40000001:Boss:10FF0001:Player"),
    added(4.0, 250.0, "40000002"),
    cast(5.0, 300.0, "40000001"),
    added(6.0, 400.0, "40000001"),
    cast(7.0, 500.0, "40000001"),
    tick(8.0, 1700.0),
  ]
  both(compile(rooted, ()), inputs)->Array.forEach(frames => {
    equal(at(frames, 2).defeatedActorIds, ["40000001"])
    equal(at(frames, 4).encounterReset, None)
    equal(at(frames, 4).mechanicOwner, None)
    equal(at(frames, 4).logRuleTasks, [])
    equal(at(frames, 5).defeatedActorIds, [])
    equal(at(frames, 6).rootActorId, Some("40000001"))
    partial(alerts(frames), [{"messageKey": "warning", "dueMs": 1700.0}])
  })
})

Vitest.verify("keeps territory-owned delayed alarms across an encounter reset", () => {
  let registration = compile(
    {
      id: "territory-alarm",
      zoneId: One("123"),
      resetOn: [logReset],
      triggers: [
        timed({
          id: "watch",
          scope: "territory",
          eventKind: "StartsUsing",
          delayMs: 1200.0,
          match: dict{"abilityId": Replay.raw("ABCD")},
          alert: {messageKey: "warning"},
        }),
      ],
    },
    (),
  )
  partial(run(registration, resetInputs()).session.alerts, [{"messageKey": "warning"}])
})

Vitest.verify(
  "retains the suppression deadline of the accepted effect instead of a repeated shorter effect",
  () => {
    let registration = compile(
      {
        id: "duration-suppression",
        zoneId: Many(["123", "124"]),
        triggers: [
          {
            id: "effect",
            scope: "encounter",
            eventKind: "GainsEffect",
            match: dict{"effectId": Replay.raw("102D")},
            suppressMs: Replay.raw(context => context["event"]["durationMs"]),
            alert: {messageKey: "warning"},
          },
        ],
      },
      (),
    )
    let replay = run(
      registration,
      [zone, effect(2.0, 1.0, 5), effect(3.0, 2000.0, 1), effect(4.0, 5001.0, 1)],
    )
    equal(registration.zoneIds, ["123", "124"])
    equal(replay.alerts->Array.map(alert => alert.SessionFrame.dueMs), [1.0, 5001.0])
  },
)

[("before", 400.0), ("at", 1500.0), ("after", 1501.0)]->Array.forEach(((label, lateAt)) =>
  Vitest.verify(
    "preserves the new root's work when the defeated actor casts " ++ label ++ " its deadline",
    () => {
      let registration = compile(
        rooted,
        ~source=`timeline 2 "Root" {
      start StartsUsing id=ABCD
      phase first { step main { enter StartsUsing id=ABCD; }; }
      phase second { step main { enter StartsUsing id=ABCD from="first/main"; }; }
    }`,
        (),
      )
      let inputs = [
        zone,
        cast(2.0, 100.0, "40000001"),
        log(3.0, 200.0, "Death 19:40000001:Boss:10FF0001:Player"),
        cast(4.0, 300.0, "40000002"),
        cast(5.0, lateAt, "40000001"),
        tick(6.0, 1600.0),
        tick(7.0, 3000.0),
      ]
      both(registration, inputs)->Array.forEach(
        frames => {
          let active = at(frames, 3)
          let late = at(frames, 4)
          equal(late.encounterReset, None)
          equal(late.rootActorId, Some("40000002"))
          equal(late.mechanicOwner, active.mechanicOwner)
          equal(late.sharedState, {"actors": ["40000002"]})
          equal(structured(late)->Option.flatMap(frame => frame.phaseId), Some("first/main"))
          partial(alerts(frames), [{"messageKey": "warning", "dueMs": 1500.0}])
        },
      )
    },
  )
)

Vitest.verify("only a memory Add restores the defeated actor after a memory Change", () => {
  let inputs = [
    zone,
    cast(2.0, 100.0, "40000001"),
    log(3.0, 200.0, "Death 19:40000001:Boss:10FF0001:Player"),
    log(4.0, 250.0, "261 105:Change:40000001:PosX:10"),
    cast(5.0, 300.0, "40000001"),
    log(6.0, 400.0, "261 105:Add:40000001:PosX:20"),
    cast(7.0, 500.0, "40000001"),
    tick(8.0, 1700.0),
  ]
  both(compile(rooted, ()), inputs)->Array.forEach(frames => {
    equal(at(frames, 4).logRuleTasks, [])
    equal(at(frames, 5).defeatedActorIds, [])
    equal(at(frames, 6).rootActorId, Some("40000001"))
    partial(alerts(frames), [{"messageKey": "warning", "dueMs": 1700.0}])
  })
})

Vitest.verify("does not replay another target of a late execution after the boss returns", () => {
  let registration = compile(
    {
      ...rooted,
      rootActor: Replay.raw(HuntCasts.identifyActionSource),
      triggers: [{...collectActors, eventKind: "ActionExecution"}],
    },
    (),
  )
  let actor: Input.actor = {id: "40000001", name: "Boss"}
  let action = (sequence, at, actionSequence, targetIndex) =>
    log(
      sequence,
      at,
      Input.action("ABCD", actor, Some({actionSequence, targetIndex, targetCount: 2.0})),
    )
  let inputs = [
    zone,
    action(2.0, 100.0, "ABC0", 0.0),
    log(3.0, 200.0, "Death 19:40000001:Boss:10FF0001:Player"),
    action(4.0, 300.0, "ABC1", 0.0),
    added(5.0, 400.0, actor.id),
    action(6.0, 500.0, "ABC1", 1.0),
    action(7.0, 600.0, "ABC2", 0.0),
    tick(8.0, 1800.0),
  ]
  both(registration, inputs)->Array.forEach(frames => {
    equal(at(frames, 5).rootActorId, None)
    equal(at(frames, 6).sharedState, {"actors": ["40000001"]})
    partial(alerts(frames), [{"messageKey": "warning", "dueMs": 1800.0}])
  })
})

Vitest.verify("retains independent defeats until each root returns", () => {
  let inputs = [
    zone,
    cast(2.0, 100.0, "40000001"),
    log(3.0, 200.0, "Death 19:40000001:Boss:10FF0001:Player"),
    cast(4.0, 300.0, "40000002"),
    log(5.0, 400.0, "Death 19:40000002:Boss:10FF0001:Player"),
    cast(6.0, 500.0, "40000003"),
    cast(7.0, 600.0, "0040000001"),
    added(8.0, 700.0, "40000002"),
    cast(9.0, 800.0, "40000001"),
    tick(10.0, 1700.0),
    cast(11.0, 1800.0, "40000002"),
    tick(12.0, 3000.0),
  ]
  both(compile(rooted, ()), inputs)->Array.forEach(frames => {
    equal(at(frames, 8).sharedState, {"actors": ["40000003"]})
    equal(at(frames, 10).sharedState, {"actors": ["40000002"]})
    partial(alerts(frames), [{"dueMs": 1700.0}, {"dueMs": 3000.0}])
  })
})

Vitest.verify("drops old actor work and accepts reused IDs on entry to the same territory", () => {
  let inputs = [
    zone,
    cast(2.0, 100.0, "40000001"),
    log(3.0, 200.0, "Death 19:40000001:Boss:10FF0001:Player"),
    cast(4.0, 300.0, "40000002"),
    log(5.0, 400.0, "Territory 01:123:Another instance"),
    tick(6.0, 1500.0),
    cast(7.0, 1600.0, "40000001"),
    tick(8.0, 2800.0),
  ]
  both(compile(rooted, ()), inputs)->Array.forEach(frames => {
    equal(at(frames, 4).rootActorId, None)
    equal(at(frames, 4).logRuleTasks, [])
    equal(at(frames, 6).sharedState, {"actors": ["40000001"]})
    partial(alerts(frames), [{"dueMs": 2800.0}])
  })
})

Vitest.verify(
  "a defeated root cannot cancel a replacement warning through a cancellation-only match",
  () => {
    let task: Compiler.task = {
      cancelOn: Replay.raw({
        "on": {"eventKind": "StartsUsing", "match": {"abilityId": "DCBA"}},
        "matches": () => true,
      }),
    }
    let registration = compile({...rooted, triggers: [{...collectActors, task}]}, ())
    let cancel = actor =>
      log(5.0, 400.0, `StartsCasting 14:${actor}:Boss:DCBA:Cancel:E0000000::1.5:0:0:0:0`)
    let replay = actor =>
      both(
        registration,
        [
          zone,
          cast(2.0, 100.0, "40000001"),
          log(3.0, 200.0, "Death 19:40000001:Boss:10FF0001:Player"),
          cast(4.0, 300.0, "40000002"),
          cancel(actor),
          tick(6.0, 1500.0),
        ],
      )
    replay("40000001")->Array.forEach(frames => {
      equal(at(frames, 4).rootActorId, Some("40000002"))
      partial(alerts(frames), [{"messageKey": "warning", "dueMs": 1500.0}])
    })
    ["40000002", "40000003"]->Array.forEach(actor =>
      replay(actor)->Array.forEach(
        frames => {
          equal(at(frames, 4).rootActorId, Some("40000002"))
          equal(alerts(frames), [])
        },
      )
    )
  },
)
