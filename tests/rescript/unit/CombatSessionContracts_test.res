module Input = CombatInputFixture
module Driver = EncounterDriver
let equal = LogTest.equal
let strict = (actual, expected) => Vitest.expect(actual)->LogTest.strictlyEqual(expected)
let partial = EncounterScenario.partial
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@send external throwsPattern: (Vitest.matcher, RegExp.t) => unit = "toThrow"
@send external contains: (Vitest.matcher, 'value) => unit = "toContainEqual"
@module("vite-plus/test") @scope("expect")
external objectContaining: 'value => unknown = "objectContaining"
@val @scope("Number") external maximum: float = "MAX_SAFE_INTEGER"
@val @scope("Object") external merge: (dict<unit>, 'value, 'patch) => unknown = "assign"
external asFrame: unknown => SessionFrame.t = "%identity"
external timelineFrame: SessionTimelineCues.frame => TimelineState.frame = "%identity"
let merge = (value, patch) => merge(dict{}, value, patch)
let contains = (actual, expected) => Vitest.expect(actual)->contains(expected)
let at = EncounterScenario.at
let createSession = (encounter, context) => CombatSession.create(Replay.raw(encounter), context)
let step = (state, input) => CombatSession.step(state, Replay.raw(input))
let observe = (state, sequence, elapsedMs, line) =>
  step(state, {"kind": "log", "sequence": sequence, "elapsedMs": elapsedMs, "line": line})
let control = (state, kind, sequence, elapsedMs) =>
  step(state, {"kind": kind, "sequence": sequence, "elapsedMs": elapsedMs})
let tick = (state, sequence, elapsedMs) => control(state, "tick", sequence, elapsedMs)
let reset = (state, sequence, elapsedMs) => control(state, "reset", sequence, elapsedMs)
let sourceLost = (state, sequence, elapsedMs) => control(state, "sourceLost", sequence, elapsedMs)
let encounterDriver = (definition, source) =>
  Driver.create({encounter: Replay.raw(definition["encounter"])}, source, None, None)
let withPending = (initial, pending) => merge(initial, {"pending": pending})->asFrame
let timeline = (state: SessionFrame.t) =>
  state.structured->Option.map(state => timelineFrame(state.frame))
let clockOrigin = state =>
  timeline(state)
  ->Option.flatMap(frame => frame.clocks->Array.get(0))
  ->Option.map(clock => clock.originMs)
let diagnostics = state => timeline(state)->Option.map(frame => frame.diagnostics)
let trackedAbility = (state: SessionFrame.t, actor, ability) =>
  state.actionExecutions->Map.get(actor)->Option.map(actions => actions->Map.has(ability))
let castRule = (abilityId, messageKey) =>
  {
    "id": messageKey,
    "on": {"eventKind": "StartsUsing", "match": {"abilityId": abilityId}},
    "scope": "encounter",
    "alert": {"messageKey": messageKey},
  }
let castTimeline = "timeline 2 \"Cast alerts\" { start \"StartsUsing\" id=\"F63\";}"
let parsedAbility = (index, ~packetSequence="002118CF", ()) =>
  `[23:52:29.585] AOEActionEffect 16:10000001:Player:406F:Action:40000001:Dummy:722003:858E0000:1B:406F8000:0:0:0:0:0:0:0:0:0:0:0:0:44:44:0:10000:::253.56:-214.08:105.98:-2.43:206712:206712:10000:10000:::245.39:-238.26:111.49:0.42:${packetSequence}:${EncounterDriver.text(
      index,
    )}:2:00::01:406F:406F:0.600:8D5A`
Vitest.verify("resets a log-only encounter before handling its combat-entry rule", () => {
  let run = encounterDriver(
    {
      "encounter": {
        "zoneId": "123",
        "resetOn": [{"combatTransition": "entered"}],
        "initialState": () => {"prepared": false, "opened": false},
        "encounterLogRules": [
          Replay.raw(
            merge(
              castRule("F63", "prepare"),
              {"updateState": () => {"prepared": true, "opened": false}},
            ),
          ),
          Replay.raw({
            "id": "opening",
            "scope": "encounter",
            "on": {"eventKind": "InCombat", "match": {"inGameCombat": true, "isGameChanged": true}},
            "updateState": invocation => {
              let state = invocation["state"]
              merge(state, {"opened": true})
            },
            "alert": {"messageKey": "opening"},
          }),
        ],
      },
    },
    "combat-entry",
  )
  run.next(
    EncounterDriver.wire({"kind": "zoneSnapshot", "zoneId": "123", "elapsedMs": 0.0}),
  )->ignore
  run.log(1.0, "260 104:0:0:0:0")->ignore
  run.log(2.0, Input.cast("F63", {id: "40000001", name: "Boss"}, None, None))->ignore
  equal(run.session.sharedState, {"prepared": true, "opened": false})
  let started = run.log(3.0, "260 104:0:1:0:1")
  partial(
    started,
    {
      "contentFailures": [],
      "sharedState": {"prepared": false, "opened": true},
      "alerts": [{"messageKey": "opening"}],
    },
  )
})
Vitest.verify(
  "timeline triggers rejects timeline triggers with neither visible nor audible output",
  () => {
    Vitest.expect(() =>
      createSession(
        {
          "timeline": "timeline 2 \"Visibility\" { event \"event\" 1 name=\"Event\";}",
          "timelineTriggers": [
            {"beforeMs": 0.0, "display": false, "entryId": "event", "messageKey": "event"},
          ],
          "zoneId": "86",
        },
        None,
      )
    )->throwsPattern(/invisible trigger/)
  },
)
Vitest.verify("timeline triggers rejects a measured wait without its value key", () => {
  Vitest.expect(() =>
    createSession(
      {
        "timeline": "timeline 2 \"Wait\" { event \"cast\" 1 name=\"Cast\";}",
        "timelineTriggers": [
          {"beforeMs": 0.0, "entryId": "cast", "messageKey": "elapsed", "waitMs": 1000.0},
        ],
        "zoneId": "326",
      },
      None,
    )
  )->throwsPattern(/measured wait/)
})
Vitest.verify("timeline triggers rejects zero display duration and unsafe expiration times", () => {
  let rule = {
    "id": "a",
    "scope": "encounter",
    "on": {"eventKind": "gameLog", "match": {"code": "38", "text": "go"}},
  }
  let encounter = {
    "encounterLogRules": [merge(rule, {"alert": {"durationMs": 0.0, "messageKey": "a"}})],
    "timeline": "timeline 2 \"Alert bounds\" {}",
    "zoneId": "326",
  }
  let valid = createSession(
    merge(
      encounter,
      {"encounterLogRules": [merge(rule, {"alert": {"durationMs": 2.0, "messageKey": "a"}})]},
    ),
    None,
  )
  let entered = observe(valid, 1.0, 0.0, "[12:00:00.000] Territory 01:326:Zone")
  Vitest.expect(() => createSession(encounter, None))->throws("Too small: expected number to be >0")
  let unsafe = observe(entered, 2.0, maximum, "[12:00:00.000] ChatLog 00:38::go")
  equal(unsafe.contentFailures, [{"hook": "logRule", "messageKey": "a", "reason": "exception"}])
  equal(unsafe.alerts, [])
})
Vitest.verify("timeline triggers rearms only the alerts owned by a restarted sequence", () => {
  let encounter = {
    "timeline": `timeline 2 "Restart" {
    start "GameLog" code="0038" line="start"
    event "once" 1 name="Once"
    phase opening {
        step main {
            enter "GameLog" code="0038" line="start"
            reaction repeat {
                on "GameLog" code="0038" line="loop-start"
                on "GameLog" code="0038" line="jump"
                event loop 1 name="Loop"
            }
        }
    }
}
`,
    "timelineTriggers": [
      {"beforeMs": 0.0, "entryId": "once", "messageKey": "once"},
      {
        "beforeMs": 0.0,
        "entryId": "opening/main/reaction/repeat/loop",
        "messageKey": "opening/main/reaction/repeat/loop",
      },
    ],
    "zoneId": "326",
  }
  let entered = observe(
    createSession(encounter, None),
    1.0,
    0.0,
    "[12:00:00.000] Territory 01:326:Zone",
  )
  let started = observe(entered, 2.0, 0.0, "[12:00:00.000] ChatLog 00:0038::start")
  let sequence = observe(started, 3.0, 2000.0, "[12:00:00.000] ChatLog 00:0038::loop-start")
  let first = tick(sequence, 4.0, 3000.0)
  let jumped = observe(first, 5.0, 5000.0, "[12:00:00.000] ChatLog 00:0038::jump")
  let repeated = tick(jumped, 6.0, 6000.0)
  equal(sequence.alerts->Array.map(alert => alert.messageKey), ["once"])
  equal(first.alerts->Array.map(alert => alert.messageKey), ["opening/main/reaction/repeat/loop"])
  equal(
    repeated.alerts->Array.map(alert => alert.messageKey),
    ["opening/main/reaction/repeat/loop"],
  )
})
Vitest.verify(
  "timeline triggers rejects unknown entries and lead times before the timeline begins",
  () => {
    let encounter = {
      "timeline": "timeline 2 \"Binding\" { event \"mechanic\" 6 name=\"Mechanic\";}",
      "timelineTriggers": [{"beforeMs": 2000.0, "entryId": "missing", "messageKey": "stack"}],
      "zoneId": "326",
    }
    Vitest.expect(() => createSession(encounter, None))->throwsPattern(/Unknown timeline event/)
    Vitest.expect(() =>
      createSession(
        merge(
          encounter,
          {
            "timelineTriggers": [
              {"beforeMs": 7000.0, "entryId": "mechanic", "messageKey": "stack"},
            ],
          },
        ),
        None,
      )
    )->throwsPattern(/precedes/)
  },
)
Vitest.verify(
  "timeline triggers fires timeline alerts once across resync, and rearms them on a new pull",
  () => {
    let initial = createSession(
      {
        "timeline": `timeline 2 "Backward correction" {
    start "StartsUsing" id="F63"
    event "anchor" 5 name="Anchor" visible=#false {
        sync 5 "StartsUsing" id="ABC" before=2 after=2
    }
    event "mechanic" 6 name="Mechanic"
}
`,
        "timelineTriggers": [{"beforeMs": 2000.0, "entryId": "mechanic", "messageKey": "stack"}],
        "zoneId": "326",
      },
      None,
    )
    let zone = "[12:00:00.000] Territory 01:326:Zone"
    let opening = "[12:00:00.000] StartsCasting 14:40024FC4:Boss:F63:Open:40024FC4:Boss:4.70:0:0:0:0"
    let anchor = "[12:00:00.000] StartsCasting 14:40024FC4:Boss:ABC:Anchor:40024FC4:Boss:4.70:0:0:0:0"
    let entered = observe(initial, 1.0, 0.0, zone)
    let synced = observe(entered, 2.0, 1000.0, opening)
    let before = tick(synced, 3.0, 4999.0)
    let due = tick(before, 4.0, 5000.0)
    let back = observe(due, 5.0, 7000.0, anchor)
    let repeated = tick(back, 6.0, 8000.0)
    let reset = reset(repeated, 7.0, 9000.0)
    let restarted = observe(reset, 8.0, 10000.0, opening)
    let nextPull = tick(restarted, 9.0, 14000.0)
    equal(before.alerts, [])
    partial(due.alerts, [{"dueMs": 5000.0, "instruction": None, "messageKey": "stack"}])
    equal(back.alerts, [])
    equal(repeated.alerts, [])
    partial(nextPull.alerts, [{"dueMs": 14000.0, "instruction": None, "messageKey": "stack"}])
  },
)
Vitest.verify("timeline triggers does not emit timeline alerts skipped by a resync", () => {
  let initial = createSession(
    {
      "timeline": `timeline 2 "Forward correction" {
    start "StartsUsing" id="F63"
    event "anchor" 5 name="Anchor" visible=#false {
        sync 5 "StartsUsing" id="ABC" before=3 after=3
    }
    event "mechanic" 6 name="Mechanic"
}
`,
      "timelineTriggers": [{"beforeMs": 2000.0, "entryId": "mechanic", "messageKey": "stack"}],
      "zoneId": "326",
    },
    None,
  )
  let entered = observe(initial, 1.0, 0.0, "[12:00:00.000] Territory 01:326:Zone")
  let synced = observe(
    entered,
    2.0,
    1000.0,
    "[12:00:00.000] StartsCasting 14:40024FC4:Boss:F63:Open:40024FC4:Boss:4.70:0:0:0:0",
  )
  let jumped = observe(
    synced,
    3.0,
    4000.0,
    "[12:00:00.000] StartsCasting 14:40024FC4:Boss:ABC:Anchor:40024FC4:Boss:4.70:0:0:0:0",
  )
  let next = tick(jumped, 4.0, 5000.0)
  equal(jumped.alerts, [])
  equal(next.alerts, [])
})
let caster: Input.actor = {id: "400000AB", name: "Boss"}
let effect = (actionSequence, ~targetIndex=?, ()) => {
  let options: Input.aim = {actionSequence, ?targetIndex, targetCount: 3.0}
  Input.action("A001", caster, Some(options))
}
let startWithSync = (~matcher=`id="A001" source="${caster.name}"`, ()) => {
  let run = encounterDriver(
    {
      "encounter": {
        "zoneId": "326",
        "timeline": `timeline 2 "Effect rows" {
          start GameLog code="0038" line="begin"
          wipe SystemLogMessage id="7DE"
          sync 5 Ability before=2 after=2 ${matcher}
          event next 15 name=Next
        }`,
      },
    },
    "ability-effects",
  )
  run.next(EncounterDriver.wire(Input.zone(1.0, 0.0, "326")))->ignore
  run.log(1000.0, "ChatLog 00:0038::begin")->ignore
  run
}
let origin = (run: Driver.driver) => clockOrigin(run.session)
[
  ("21 then 22", effect("A1", ()), effect("000000a1", ~targetIndex=1.0, ())),
  ("22 then 21", effect("A1", ~targetIndex=1.0, ()), effect("000000a1", ())),
  (
    "22 without target zero",
    effect("A1", ~targetIndex=1.0, ()),
    effect("000000a1", ~targetIndex=2.0, ()),
  ),
]->Array.forEach(((_label, first, sibling)) =>
  Vitest.verify(
    "ability-execution synchronization uses the first received row for " ++
    EncounterDriver.text(_label),
    () => {
      let run = startWithSync()
      run.log(5500.0, first)->ignore
      equal(origin(run), Some(500.0))
      run.log(5600.0, sibling)->ignore
      equal(origin(run), Some(500.0))
      run.log(5700.0, effect("A2", ()))->ignore
      equal(origin(run), Some(700.0))
      equal(run.failures, [])
    },
  )
)
Vitest.verify(
  "ability-execution synchronization does not reopen a target batch after unrelated actions or another use of the ability",
  () => {
    let run = startWithSync()
    run.log(5500.0, effect("A1", ~targetIndex=2.0, ()))->ignore
    equal(origin(run), Some(500.0))
    for index in 0 to 95 {
      run.log(5501.0 +. Int.toFloat(index), Input.action("A002", caster, None))->ignore
    }
    equal(trackedAbility(run.session, caster.id, "A002"), Some(false))
    run.log(5650.0, effect("A2", ~targetIndex=0.0, ()))->ignore
    equal(origin(run), Some(650.0))
    run.log(5700.0, effect("A1", ~targetIndex=1.0, ()))->ignore
    equal(origin(run), Some(650.0))
    equal(run.failures, [])
  },
)
Vitest.verify(
  "ability-execution synchronization retains a target-sensitive execution even when its first target cannot sync",
  () => {
    let run = startWithSync(~matcher="id=\"A001\" targetId=\"10000002\"", ())
    let target: Input.actor = {id: "10000002", name: "Other"}
    run.log(5500.0, effect("A1", ()))->ignore
    run.log(
      5600.0,
      Input.action(
        "A001",
        caster,
        Some({target, actionSequence: "000000a1", targetIndex: 1.0, targetCount: 3.0}),
      ),
    )->ignore
    equal(origin(run), Some(1000.0))
    run.log(
      5700.0,
      Input.action(
        "A001",
        caster,
        Some({target, actionSequence: "A2", targetIndex: 1.0, targetCount: 3.0}),
      ),
    )->ignore
    equal(origin(run), Some(700.0))
  },
)
Vitest.verify(
  "ability-execution synchronization keeps the first spelling of an execution when a later row has leading zeroes",
  () => {
    let run = startWithSync(~matcher="{ regex id \"0000A001\"; }", ())
    run.log(5500.0, effect("A1", ()))->ignore
    run.log(
      5600.0,
      Input.action(
        "0000A001",
        caster,
        Some({actionSequence: "A1", targetIndex: 1.0, targetCount: 3.0}),
      ),
    )->ignore
    equal(origin(run), Some(1000.0))
    run.log(5700.0, Input.action("0000A001", caster, Some({actionSequence: "A2"})))->ignore
    equal(origin(run), Some(700.0))
  },
)
Vitest.verify(
  "ability-execution synchronization syncs on the first row when a literal ability ID differs only in padding",
  () => {
    let run = startWithSync(~matcher="id=\"0000a001\"", ())
    run.log(5500.0, effect("A1", ()))->ignore
    equal(origin(run), Some(500.0))
    run.log(5600.0, Input.action("0000A001", caster, Some({actionSequence: "000a1"})))->ignore
    equal(origin(run), Some(500.0))
  },
)
Vitest.verify("ability-execution synchronization supports regex-only Ability matchers", () => {
  let run = startWithSync(~matcher="sourceId=\"400000AB\" { regex id \"A00[12]\"; }", ())
  run.log(5500.0, effect("A1", ~targetIndex=1.0, ()))->ignore
  equal(origin(run), Some(500.0))
  run.log(5600.0, effect("A1", ()))->ignore
  equal(origin(run), Some(500.0))
  let unrelated: Input.actor = {id: "400000BC", name: "Other"}
  run.log(5650.0, Input.action("A002", unrelated, None))->ignore
  equal(run.session.actionExecutions->Map.has(unrelated.id), false)
  run.log(5700.0, Input.action("A002", caster, None))->ignore
  equal(origin(run), Some(700.0))
})
Vitest.verify(
  "ability-execution synchronization filters fixed-width Ability patterns without changing which row owns the execution",
  () => {
    let run = startWithSync(~matcher="{ regex id \"A00[12]|0000A00[34]\"; }", ())
    run.log(5300.0, Input.action("A005", caster, None))->ignore
    equal(run.session.actionExecutions->Map.size, 0.0)
    run.log(5400.0, Input.action("A003", caster, Some({actionSequence: "A1"})))->ignore
    run.log(
      5500.0,
      Input.action(
        "0000A003",
        caster,
        Some({actionSequence: "000000a1", targetIndex: 1.0, targetCount: 2.0}),
      ),
    )->ignore
    equal(origin(run), Some(1000.0))
    run.log(
      5600.0,
      Input.action(
        "0000A003",
        caster,
        Some({actionSequence: "A2", targetIndex: 1.0, targetCount: 2.0}),
      ),
    )->ignore
    equal(origin(run), Some(600.0))
    run.log(5700.0, Input.action("A003", caster, Some({actionSequence: "a2"})))->ignore
    equal(origin(run), Some(600.0))
    run.log(5800.0, Input.action("A002", caster, None))->ignore
    equal(origin(run), Some(800.0))
  },
)
Vitest.verify(
  "ability-execution synchronization keeps target batches across a wipe and clears them on entry to the same zone ID",
  () => {
    let run = startWithSync()
    run.log(5500.0, effect("A1", ~targetIndex=0.0, ()))->ignore
    run.log(5600.0, "SystemLogMessage 29:80000001:7DE:0:0:F")->ignore
    run.log(6000.0, "ChatLog 00:0038::begin")->ignore
    run.log(10500.0, effect("A1", ~targetIndex=1.0, ()))->ignore
    equal(origin(run), Some(6000.0))
    run.log(10600.0, "Territory 01:326:Zone")->ignore
    equal(origin(run), Some(6000.0))
    run.log(10700.0, effect("A1", ~targetIndex=1.0, ()))->ignore
    equal(origin(run), Some(5700.0))
    equal(run.failures, [])
  },
)
Vitest.verify(
  "ability-execution synchronization keeps the prior action history when the next territory entry is missing",
  () => {
    let run = startWithSync()
    run.log(5500.0, effect("A1", ~targetIndex=0.0, ()))->ignore
    equal(origin(run), Some(500.0))
    run.log(5600.0, "SystemLogMessage 29:80000001:7DE:0:0:F")->ignore
    // The next instance reuses the packet number, and its territory entry is absent.
    run.log(120000.0, "ChatLog 00:0038::begin")->ignore
    let reused = effect("000000a1", ~targetIndex=1.0, ())->String.split("|")
    reused->Array.setUnsafe(1, "2021-07-27T12:50:22.4630000-04:00")
    run.log(124750.0, reused->Array.join("|"))->ignore
    equal(run.upcoming(), [{"id": "next", "remainingMs": 10250.0}])
    run.log(125500.0, effect("A2", ()))->ignore
    equal(run.upcoming(), [{"id": "next", "remainingMs": 10000.0}])
    run.log(125600.0, "Territory 01:326:Zone")->ignore
    reused->Array.setUnsafe(1, "2021-07-27T12:50:23.7130000-04:00")
    run.log(126000.0, reused->Array.join("|"))->ignore
    equal(run.upcoming(), [{"id": "next", "remainingMs": 10000.0}])
    equal(run.failures, [])
  },
)
Vitest.verify(
  "ability-execution synchronization resynchronizes execution anchors only within their configured window",
  () => {
    let encounter = {
      "timeline": `timeline 2 "Execution sync" {
    start "GameLog" code="0038" line="start"
    event "anchor" 5 name="Anchor" visible=#false {
        sync 5 "Ability" id="406F" before=1 after=1
    }
    event "next" 9 name="Next"
}
`,
      "zoneId": "326",
    }
    let entered = observe(
      createSession(encounter, None),
      1.0,
      0.0,
      "[12:00:00.000] Territory 01:326:Zone",
    )
    let started = observe(entered, 2.0, 1000.0, "[12:00:00.000] ChatLog 00:0038::start")
    let early = observe(started, 3.0, 4900.0, parsedAbility(0.0, ~packetSequence="002118CE", ()))
    let valid = observe(early, 4.0, 5000.0, parsedAbility(0.0, ()))
    let interleaved = observe(
      valid,
      5.0,
      5100.0,
      parsedAbility(0.0, ~packetSequence="002118D0", ())->String.replace(
        ":406F:Action:",
        ":4070:Action:",
      ),
    )
    let other = observe(
      interleaved,
      6.0,
      5500.0,
      parsedAbility(1.0, ~packetSequence="002118cf", ()),
    )
    equal(clockOrigin(early), Some(1000.0))
    equal(clockOrigin(valid), Some(0.0))
    equal(clockOrigin(other), Some(0.0))
  },
)
[0.0, 1.0]->Array.forEach(firstIndex =>
  Vitest.verify(
    "ability-execution synchronization starts on the first received effect row at index " ++
    EncounterDriver.text(firstIndex),
    () => {
      let encounter = {
        "encounterLogRules": [
          {
            "id": "per-target",
            "on": {"eventKind": "NetworkAOEAbility", "match": {"targetId": "40000002"}},
            "alert": {"messageKey": "targetReceived"},
          },
        ],
        "timeline": `timeline 2 "First target" {
    start "Ability" id="406F"
    event "next" 5 name="Next"
}
`,
        "zoneId": "326",
      }
      let entered = observe(
        createSession(encounter, None),
        1.0,
        0.0,
        "[12:00:00.000] Territory 01:326:Zone",
      )
      let cast = observe(
        entered,
        2.0,
        1000.0,
        "[12:00:00.000] StartsCasting 14:10000001:Player:406F:Action:40000001:Dummy:1.00:0:0:0:0",
      )
      let other = observe(cast, 3.0, 2000.0, parsedAbility(firstIndex, ()))
      let executed = observe(
        other,
        4.0,
        3000.0,
        parsedAbility(1.0 -. firstIndex, ())->String.replace(
          ":40000001:Dummy:",
          ":40000002:Other:",
        ),
      )
      equal(CombatSession.upcoming(cast, Some(1.0)), [])
      equal(CombatSession.upcoming(other, Some(1.0)), [{"id": "next", "remainingMs": 5000.0}])
      equal(CombatSession.upcoming(executed, Some(1.0)), [{"id": "next", "remainingMs": 4000.0}])
      partial(executed.alerts, [{"messageKey": "targetReceived"}])
      let reset = reset(executed, 5.0, 3500.0)
      let restarted = observe(reset, 6.0, 4000.0, parsedAbility(firstIndex, ()))
      equal(CombatSession.upcoming(restarted, Some(1.0)), [{"id": "next", "remainingMs": 5000.0}])
    },
  )
)
Vitest.verify(
  "chat log rules does not run a suppressed resolver and provides a frozen context",
  () => {
    let calls = []
    let encounter = {
      "encounterLogRules": [
        {
          "id": "test",
          "scope": "encounter",
          "on": {"eventKind": "gameLog", "match": {"code": "38", "text": "test"}},
          "alert": {"messageKey": "test"},
          "resolve": invocation => {
            let context = invocation["context"]
            calls->Array.push(context["logLanguage"])->ignore
            {"language": context["logLanguage"]}
          },
          "suppressMs": 5000.0,
        },
      ],
      "timeline": "timeline 2 \"Chat\" {}",
      "zoneId": "326",
    }
    let entered = observe(
      createSession(encounter, Some({logLanguage: "ko"})),
      1.0,
      0.0,
      "[12:00:00.000] Territory 01:326:Zone",
    )
    let first = observe(entered, 2.0, 1.0, "[12:00:00.000] ChatLog 00:38::test")
    let second = observe(first, 3.0, 2.0, "[12:00:00.000] ChatLog 00:38::test")
    equal(LogTest.frozen(first.context), true)
    equal(calls, ["ko"])
    equal(second.alerts, [])
  },
)
Vitest.verify(
  "chat log rules isolates invalid resolver values without suppressing another matching rule",
  () => {
    let encounter = {
      "encounterLogRules": [
        Replay.raw({
          "id": "test",
          "groupId": "shared",
          "scope": "encounter",
          "on": {"eventKind": "gameLog", "match": {"code": "38", "text": "test"}},
          "alert": {"messageKey": "test"},
          "resolve": () => {"bad": {"nested": true}},
          "suppressMs": 10.0,
        }),
        Replay.raw({
          "id": "valid",
          "groupId": "shared",
          "scope": "encounter",
          "on": {"eventKind": "gameLog", "match": {"code": "38", "text": "test"}},
          "alert": {"messageKey": "valid"},
          "suppressMs": 10.0,
        }),
      ],
      "timeline": "timeline 2 \"Chat\" {}",
      "zoneId": "326",
    }
    let entered = observe(
      createSession(encounter, None),
      1.0,
      0.0,
      "[12:00:00.000] Territory 01:326:Zone",
    )
    let next = observe(entered, 2.0, 1.0, "[12:00:00.000] ChatLog 00:38::test")
    equal(
      next.contentFailures,
      [{"hook": "logRule", "messageKey": "test", "reason": "invalidResult"}],
    )
    partial(next.alerts, [{"messageKey": "valid"}])
    equal(next.sequence, Some(2.0))
    equal(entered.sequence, Some(1.0))
    equal(entered.pending, [])
  },
)
Vitest.verify(
  "pending alert delivery partitions pending alerts at the exact deadline without changing the previous queue",
  () => {
    let initial = createSession({"zoneId": "326"}, None)
    let pending = [
      {"dueMs": 30.0, "instruction": None, "messageKey": "future"},
      {"dueMs": 20.0, "instruction": None, "messageKey": "first-at-deadline"},
      {"dueMs": 10.0, "instruction": None, "messageKey": "overdue"},
      {"dueMs": 20.0, "instruction": None, "messageKey": "second-at-deadline"},
    ]
    let previous = withPending(initial, pending)
    let result = tick(previous, 1.0, 20.0)
    // Equal-time alerts preserve insertion order while future work stays queued.
    equal(
      result.alerts->Array.map(alert => alert.messageKey),
      ["overdue", "first-at-deadline", "second-at-deadline"],
    )
    equal(result.pending->Array.map(alert => alert.messageKey), ["future"])
    equal(
      previous.pending->Array.map(alert => alert.messageKey),
      ["future", "first-at-deadline", "overdue", "second-at-deadline"],
    )
  },
)
Vitest.verify(
  "encounter session replays network-format zone and cast events through the same session",
  () => {
    let initial = createSession(
      {
        "timeline": `timeline 2 "Cast" {
    start "StartsUsing" id="ABCD"
    event "next" 1 name="Next"
}
`,
        "encounterLogRules": [castRule("ABCD", "alert")],
        "zoneId": "326",
      },
      None,
    )
    let entered = observe(
      initial,
      1.0,
      0.0,
      "01|2026-10-30T12:00:00.1234567+09:00|326|Example|0123456789abcdef",
    )
    let cast = observe(
      entered,
      2.0,
      1.0,
      "20|2026-10-30T12:00:01.1234567+09:00|40000001|Boss|ABCD|Attack|E0000000||1.50|0|0|0|0|0123456789abcdef",
    )
    strict(CombatSession.upcoming(cast, Some(1.0)), [{"id": "next", "remainingMs": 1000.0}])
    strict(
      cast.alerts,
      [{"scope": "encounter", "dueMs": 1.0, "instruction": None, "messageKey": "alert"}],
    )
  },
)
Vitest.verify(
  "encounter session synchronizes only in the selected zone and resets after source loss",
  () => {
    let initial = createSession(
      {
        "timeline": `timeline 2 "Resume on cast" {
    start "StartsUsing" id="F63"
    phase main {
        step main {
            enter "StartsUsing" id="F63" resume-at=5
            event next 9 name="Next"
        }
    }
}
`,
        "zoneId": "326",
      },
      None,
    )
    let cast = "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0"
    let beforeZone = observe(initial, 1.0, 1000.0, cast)
    let entered = observe(beforeZone, 2.0, 2000.0, "[14:13:17.993] Territory 01:326:Kugane Ohashi")
    let synced = observe(entered, 3.0, 3000.0, cast)
    let repeatedZone = observe(synced, 4.0, 4000.0, "[14:13:18.000] Territory 01:326:Kugane Ohashi")
    let lost = sourceLost(repeatedZone, 5.0, 5000.0)
    strict(CombatSession.upcoming(beforeZone, Some(5.0)), [])
    strict(
      CombatSession.upcoming(repeatedZone, Some(5.0)),
      [{"id": "main/main/next", "remainingMs": 3000.0}],
    )
    strict(CombatSession.upcoming(lost, Some(5.0)), [])
    equal(lost.zoneId, None)
    strict(
      CombatSession.upcoming(synced, Some(5.0)),
      [{"id": "main/main/next", "remainingMs": 4000.0}],
    )
  },
)
Vitest.verify(
  "encounter session rejects malformed and out-of-order input without changing the prior session",
  () => {
    let initial = createSession({"zoneId": "326"}, None)
    let current = observe(initial, 2.0, 1000.0, "unrelated")
    Vitest.expect(() =>
      observe(current, 3.0, 2000.0, "[12:00:00.000] StartsCasting 14:missing")
    )->throwsPattern(/Invalid supported/)
    Vitest.expect(() => observe(current, 2.0, 2000.0, "unrelated"))->throwsPattern(/out of order/)
    Vitest.expect(() => sourceLost(current, 3.0, 999.0))->throwsPattern(/out of order/)
    equal(current.sequence, Some(2.0))
  },
)
Vitest.verify(
  "encounter session advances without logs and clears a failed pull without losing the zone",
  () => {
    let initial = createSession(
      {
        "timeline": `timeline 2 "Next after reset" {
    start "StartsUsing" id="F63"
    event "next" 5 name="Next"
}
`,
        "zoneId": "326",
      },
      None,
    )
    let entered = observe(initial, 1.0, 1000.0, "[14:13:17.993] Territory 01:326:Kugane Ohashi")
    let synced = observe(
      entered,
      2.0,
      2000.0,
      "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0",
    )
    let ticking = tick(synced, 3.0, 4000.0)
    let reset = reset(ticking, 4.0, 5000.0)
    strict(CombatSession.upcoming(ticking, Some(5.0)), [{"id": "next", "remainingMs": 3000.0}])
    strict(CombatSession.upcoming(reset, Some(5.0)), [])
    equal(reset.zoneId, Some("326"))
  },
)
Vitest.verify("encounter session keeps the first anchor until a zone change or source loss", () => {
  let initial = createSession(
    {
      "timeline": `timeline 2 "First anchor" {
    start "StartsUsing" id="F63"
    event "next" 9 name="Next"
}
`,
      "zoneId": "326",
    },
    None,
  )
  let zone = "[14:13:17.993] Territory 01:326:Kugane Ohashi"
  let otherZone = "[14:13:17.993] Territory 01:31F:Other"
  let cast = "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0"
  let entered = observe(initial, 1.0, 1000.0, zone)
  let synced = observe(entered, 2.0, 2000.0, cast)
  let repeated = observe(synced, 3.0, 3000.0, cast)
  let left = observe(repeated, 4.0, 4000.0, otherZone)
  let wrongZone = observe(left, 5.0, 5000.0, cast)
  let lost = sourceLost(wrongZone, 6.0, 6000.0)
  let reentered = observe(lost, 7.0, 7000.0, zone)
  let recovered = observe(reentered, 8.0, 8000.0, cast)
  strict(CombatSession.upcoming(repeated, Some(5.0)), [{"id": "next", "remainingMs": 8000.0}])
  strict(CombatSession.upcoming(wrongZone, Some(5.0)), [])
  strict(CombatSession.upcoming(recovered, Some(5.0)), [{"id": "next", "remainingMs": 9000.0}])
})
Vitest.verify(
  "encounter session delivers delayed alerts once in due order and cancels them on reset",
  () => {
    let initial = createSession(
      {
        "timeline": castTimeline,
        "encounterLogRules": [
          merge(castRule("F63", "late"), {"delayMs": 2000.0}),
          merge(castRule("f63", "early"), {"delayMs": 1000.0}),
        ],
        "zoneId": "326",
      },
      None,
    )
    let cast = "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0"
    let entered = observe(initial, 1.0, 0.0, "[14:13:17.993] Territory 01:326:Kugane Ohashi")
    let queued = observe(entered, 2.0, 1000.0, cast)
    let due = tick(queued, 3.0, 4000.0)
    let next = tick(due, 4.0, 4001.0)
    let queuedAgain = observe(next, 5.0, 5000.0, cast)
    let reset = reset(queuedAgain, 6.0, 7000.0)
    let afterReset = tick(reset, 7.0, 8000.0)
    let left = observe(queuedAgain, 6.0, 7000.0, "[14:13:17.993] Territory 01:31F:Other")
    let lost = sourceLost(queuedAgain, 6.0, 7000.0)
    strict(queued.alerts, [])
    strict(
      due.alerts,
      [
        {"scope": "encounter", "dueMs": 2000.0, "instruction": None, "messageKey": "early"},
        {"scope": "encounter", "dueMs": 3000.0, "instruction": None, "messageKey": "late"},
      ],
    )
    strict(next.alerts, [])
    strict(reset.alerts, [])
    strict(afterReset.alerts, [])
    strict((left.alerts, left.logRuleTasks, lost.alerts, lost.logRuleTasks), ([], [], [], []))
  },
)
Vitest.verify(
  "encounter session delivers a zero-delay trigger immediately only in its configured zone",
  () => {
    let initial = createSession(
      {"timeline": castTimeline, "encounterLogRules": [castRule("F63", "now")], "zoneId": "326"},
      None,
    )
    let cast = "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0"
    let outside = observe(initial, 1.0, 0.0, cast)
    let entered = observe(outside, 2.0, 1.0, "[14:13:17.993] Territory 01:326:Kugane Ohashi")
    let matched = observe(entered, 3.0, 2.0, cast)
    strict(outside.alerts, [])
    strict(
      matched.alerts,
      [{"scope": "encounter", "dueMs": 2.0, "instruction": None, "messageKey": "now"}],
    )
    strict(matched.logRuleTasks, [])
  },
)
Vitest.verify(
  "encounter session validates and delivers an oriented 3×3 instruction with its text key",
  () => {
    let instruction = Diagrams.diagram.grid3x3({column: 2, north: Top, row: 0})
    let alert = {"instruction": instruction, "messageKey": "northEast"}
    let rule = merge(castRule("F63", "northEast"), {"delayMs": 1000.0, "alert": alert})
    let encounter = {"timeline": castTimeline, "encounterLogRules": [rule], "zoneId": "326"}
    let initial = createSession(encounter, None)
    let entered = observe(initial, 1.0, 0.0, "[14:13:17.993] Territory 01:326:Kugane Ohashi")
    let queued = observe(
      entered,
      2.0,
      1.0,
      "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0",
    )
    let matched = tick(queued, 3.0, 1001.0)
    strict(queued.alerts, [])
    strict(
      matched.alerts,
      [
        {
          "scope": "encounter",
          "dueMs": 1001.0,
          "instruction": instruction,
          "messageKey": "northEast",
        },
      ],
    )
    Vitest.expect(() =>
      createSession(
        merge(
          encounter,
          {
            "encounterLogRules": [
              merge(
                rule,
                {
                  "alert": merge(
                    alert,
                    {"instruction": merge(instruction, {"kind": "arenaGrid3x3"})},
                  ),
                },
              ),
            ],
          },
        ),
        None,
      )
    )->throws("Unrecognized key")
    Vitest.expect(() =>
      createSession(
        merge(
          encounter,
          {
            "encounterLogRules": [
              merge(
                rule,
                {
                  "alert": merge(
                    alert,
                    {"instruction": merge(instruction, {"reference": {"kind": "arena"}})},
                  ),
                },
              ),
            ],
          },
        ),
        None,
      )
    )->throwsPattern(/Invalid option: expected one of.*top.*right.*bottom.*left/)
  },
)
Vitest.verify(
  "encounter session resynchronizes only when a cast matches an anchor's time window",
  () => {
    let initial = createSession(
      {
        "timeline": `timeline 2 "Cast window" {
    start "StartsUsing" id="F63"
    event "anchor" 5 name="Anchor" visible=#false {
        sync 5 "StartsUsing" id="ABC" before=1 after=1
    }
    event "next" 9 name="Next"
}
`,
        "zoneId": "326",
      },
      None,
    )
    let zone = "[14:13:17.993] Territory 01:326:Kugane Ohashi"
    let opening = "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0"
    let anchor = "[12:47:23.174] StartsCasting 14:40024FC4:Boss:ABC:Anchor:40024FC4:Boss:4.70:0:0:0:0"
    let entered = observe(initial, 1.0, 0.0, zone)
    let synced = observe(entered, 2.0, 1000.0, opening)
    let tooEarly = observe(synced, 3.0, 4900.0, anchor)
    let boundary = observe(tooEarly, 4.0, 5000.0, anchor)
    let late = observe(synced, 3.0, 6500.0, anchor)
    equal(clockOrigin(tooEarly), Some(1000.0))
    equal(clockOrigin(boundary), Some(0.0))
    equal(clockOrigin(late), Some(1500.0))
    strict(CombatSession.upcoming(late, Some(1.0)), [{"id": "next", "remainingMs": 4000.0}])
  },
)
Vitest.verify(
  "encounter session chooses the earliest-ending matching anchor without mutating the prior session",
  () => {
    let initial = createSession(
      {
        "timeline": `timeline 2 "Conflicting cast anchors" {
    start "StartsUsing" id="F63"
    event "a" 5 name="A" visible=#false {
        sync 5 "StartsUsing" id="ABC" before=1 after=1
    }
    event "b" 5.1 name="B" visible=#false {
        sync 5.1 "StartsUsing" id="ABC" before=1 after=1
    }
}
`,
        "zoneId": "326",
      },
      None,
    )
    let entered = observe(initial, 1.0, 0.0, "[12:00:00.000] Territory 01:326:Zone")
    let synced = observe(
      entered,
      2.0,
      1000.0,
      "[12:00:00.000] StartsCasting 14:40024FC4:Boss:F63:Open:40024FC4:Boss:4.70:0:0:0:0",
    )
    let corrected = observe(
      synced,
      3.0,
      6250.0,
      "[12:00:00.000] StartsCasting 14:40024FC4:Boss:ABC:Anchor:40024FC4:Boss:4.70:0:0:0:0",
    )
    equal(clockOrigin(corrected), Some(1250.0))
    equal(diagnostics(corrected), [])
    equal(clockOrigin(synced), Some(1000.0))
  },
)
Vitest.verify("trigger conditions evaluates trigger conditions against the parsed cast", () => {
  let initial = createSession(
    {
      "timeline": castTimeline,
      "encounterLogRules": [
        merge(
          castRule("F63", "tamper"),
          {
            "condition": invocation => {
              let event = invocation["event"]
              LogTest.set(event, "sourceId", "40000000")
            },
          },
        ),
        merge(
          castRule("F63", "boss"),
          {
            "condition": invocation => {
              let event = invocation["event"]
              event["sourceId"] == "40024FC4"
            },
          },
        ),
        merge(
          castRule("F63", "other"),
          {
            "condition": invocation => {
              let event = invocation["event"]
              event["sourceId"] == "40000000"
            },
          },
        ),
      ],
      "zoneId": "326",
    },
    None,
  )
  let entered = observe(initial, 1.0, 0.0, "[12:00:00.000] Territory 01:326:Zone")
  let cast = observe(
    entered,
    2.0,
    1.0,
    "[12:00:00.000] StartsCasting 14:40024FC4:Boss:F63:Open:40024FC4:Boss:4.70:0:0:0:0",
  )
  strict(
    cast.alerts,
    [{"scope": "encounter", "dueMs": 1.0, "instruction": None, "messageKey": "boss"}],
  )
})
Vitest.verify(
  "trigger conditions rejects trigger conditions that are not synchronous booleans",
  () => {
    let encounter = {
      "timeline": castTimeline,
      "encounterLogRules": [merge(castRule("F63", "bad"), {"condition": () => "yes"})],
      "zoneId": "326",
    }
    let entered = observe(
      createSession(encounter, None),
      1.0,
      0.0,
      "[12:00:00.000] Territory 01:326:Zone",
    )
    let next = observe(
      entered,
      2.0,
      1.0,
      "[12:00:00.000] StartsCasting 14:40024FC4:Boss:F63:Open:40024FC4:Boss:4.70:0:0:0:0",
    )
    equal(
      next.contentFailures,
      [{"hook": "logRule", "messageKey": "bad", "reason": "invalidResult"}],
    )
    equal(next.alerts, [])
    equal(next.sequence, Some(2.0))
    equal(entered.sequence, Some(1.0))
  },
)
[11.0, 30.0]->Array.forEach(tickMs =>
  Vitest.verify(
    "settles tied deadlines by rule order, sequence and insertion at tick " ++
    EncounterDriver.text(tickMs),
    () => {
      let run = encounterDriver(
        {
          "encounter": {
            "zoneId": "123",
            "encounterLogRules": [
              merge(castRule("F63", "last"), {"delayMs": 10.0, "order": 2.0 ** 32.0}),
              merge(castRule("F63", "first"), {"delayMs": 10.0, "order": 1.0}),
              merge(castRule("F63", "second"), {"delayMs": 10.0, "order": 1.0}),
              merge(castRule("F63", "earlier"), {"delayMs": 5.0, "order": 2.0}),
            ],
          },
        },
        "deadline-order",
      )
      let line = Input.cast("F63", {id: "40000001", name: "Boss"}, None, None)
      run.next(
        EncounterDriver.wire({"kind": "zoneSnapshot", "zoneId": "123", "elapsedMs": 0.0}),
      )->ignore
      run.log(1.0, line)->ignore
      let queued = run.log(1.0, line)
      let settled = run.tick(tickMs)
      equal(
        settled.ruleTrace->Array.map(
          (trace: SessionFrame.trace) => (trace.ruleId, trace.sequence, trace.atMs),
        ),
        [
          ("earlier", 2.0, 6.0),
          ("earlier", 3.0, 6.0),
          ("first", 2.0, 11.0),
          ("second", 2.0, 11.0),
          ("first", 3.0, 11.0),
          ("second", 3.0, 11.0),
          ("last", 2.0, 11.0),
          ("last", 3.0, 11.0),
        ],
      )
      equal(queued.logRuleTasks->Array.length, 8.0)
      equal(settled.logRuleTasks, [])
    },
  )
)
Vitest.verify(
  "closes one round and opens the next on the same boundary without mutating prior frames",
  () => {
    let run = encounterDriver(
      {
        "encounter": {
          "zoneId": "123",
          "mechanicRounds": [
            Replay.raw({"groupId": "early", "startOn": ["start"], "endOn": ["switch"]}),
            Replay.raw({"groupId": "late", "startOn": ["switch"]}),
          ],
          "encounterLogRules": [
            Replay.raw(castRule("A01", "start")),
            Replay.raw(castRule("A02", "switch")),
            Replay.raw(merge(castRule("A03", "old"), {"groupId": "early", "delayMs": 10.0})),
            Replay.raw(merge(castRule("A03", "new"), {"groupId": "late", "delayMs": 10.0})),
          ],
        },
      },
      "round-switch",
    )
    let boss: Input.actor = {id: "40000001", name: "Boss"}
    run.next(
      EncounterDriver.wire({"kind": "zoneSnapshot", "zoneId": "123", "elapsedMs": 0.0}),
    )->ignore
    run.log(1.0, Input.cast("A01", boss, None, None))->ignore
    let before = run.log(2.0, Input.cast("A03", boss, None, None))
    let boundary = run.log(12.0, Input.cast("A02", boss, None, None))
    contains(boundary.ruleTrace, objectContaining({"ruleId": "old", "reason": "roundClosed"}))
    run.log(12.0, Input.cast("A03", boss, None, None))->ignore
    partial(run.tick(22.0).alerts, [{"messageKey": "new", "dueMs": 22.0}])
    let independent = step(before, Input.log(4.0, 12.0, Input.cast("A03", boss, None, None)))
    let settled = step(independent, Input.tick(5.0, 22.0))
    partial(
      settled.alerts,
      [{"messageKey": "old", "dueMs": 12.0}, {"messageKey": "old", "dueMs": 22.0}],
    )
  },
)
