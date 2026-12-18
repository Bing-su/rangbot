open TimelineScenario
module Profile = TimelineInput
module Log = LogEventTypes
module Subscriptions = TimelineSubscription

external eventValue: 'event => Profile.logEvent = "%identity"
external executionFields: 'event => ActionExecutions.fields = "%identity"

let model = body =>
  read(
    `timeline 2 "Input" {
${body}
}`,
  )
let inspect = body => body->model->Profile.inspect
let validate = document => equal(Profile.inspect(document).diagnostics, [])
let parsed = line =>
  switch ParsedLogFixture.parseLine(line) {
  | Log.Event({event}) => event
  | _ => JsError.throwWithMessage("Expected a parsed timeline observation: " ++ line)
  }
let map = line => parsed(line)->eventValue->Profile.observation->Option.getOrThrow
let observed = (frame, atMs, line) => input(frame, atMs, [map(line)])
let starts = (document, atMs, line) => observed(initial(document), atMs, line).running
let mapped = (line, kind, fields) => {
  let signal = map(line)
  equal(signal.kind, kind)
  equal(signal.fields, fields)
}
let diagnostic = (kind, field, reason): Subscriptions.diagnostic => {kind, field, reason}
let invalidKind = kind => diagnostic(kind, None, Subscriptions.UnsupportedKind)
let invalidField = (kind, field) => diagnostic(kind, Some(field), Subscriptions.UnsupportedField)
let verify = Vitest.verify
let displayCast = "[00:00:00.000] StartsCasting 14:40000001:Boss:a123:Cast:10000001:Player:3.0:0:0:0:0"

verify("tracks execution identities for every supported width in an ability regex", () => {
  let profile = inspect(`start Ability { regex id "(?:A123|0000B123)"; }`)
  let tracks = Subscriptions.tracksAbilityExecution(profile.abilityExecutionFilter, "40000001", ...)
  equal(tracks("A123"), true)
  equal(tracks("B123"), true)
  equal(tracks("C123"), false)
})
verify("uses the spawn's tether and parent fields in both producer forms", () => {
  let document = model(`phase black-hole { step staging {
    enter SpawnNpcExtra tetherId="0054" parentId="400000CD" resume-at=5
    event tethered 5 name="Black hole tether"
  }; }`)
  validate(document)
  equal(starts(document, 1000.0, "[00:00:01.000] 272 110:400000ab:400000ce:0054:1a"), false)
  [
    "[00:00:01.000] 272 110:400000ab:400000cd:0054:1a",
    "272|2026-11-02T00:00:01.000Z|400000ab|400000cd|0054|1a|0123456789ABCDEF",
  ]->Array.forEach(line => {
    mapped(
      line,
      "SpawnNpcExtra",
      dict{
        "id": "400000AB",
        "parentId": "400000CD",
        "tetherId": "0054",
        "animationState": "1A",
      },
    )
    let next = initial(document)->observed(1000.0, line)
    equal(next.phaseId, Some("black-hole/staging"))
    equal(cues(next), ["black-hole/staging/tethered"])
  })
})
verify("compares literal marker IDs by value and lets regexes inspect their spelling", () => {
  let literal = model(`start HeadMarker id="a9"`)
  let regex = model(`start HeadMarker { regex id "00A9"; }`)
  [("00a9", true), ("a9", false)]->Array.forEach(((id, regexMatches)) => {
    let line = `27|2026-11-02T00:00:00.000Z|10000001|Player|0|0|${id}|0|0123456789ABCDEF`
    equal(starts(literal, 0.0, line), true)
    equal(starts(regex, 0.0, line), regexMatches)
  })
})
verify("uses the actor and text identifiers as distinct BattleTalk2 predicates", () => {
  let document = model(`start BattleTalk2 npcNameId="ABCD" instanceContentTextId="FACE"`)
  let line = "267|2026-11-02T00:00:01.000Z|400000ab|000000ff|abcd|face|5000|0"
  mapped(
    line,
    "BattleTalk2",
    dict{
      "npcId": "400000AB",
      "instance": "000000FF",
      "npcNameId": "ABCD",
      "instanceContentTextId": "FACE",
      "displayMs": "5000",
    },
  )
  validate(document)
  equal(starts(document, 1000.0, line), true)
})
verify("preserves case in the ability name and reason of cancellation signals", () =>
  mapped(
    "23|2026-11-02T00:00:01.000Z|400000ab|Caster|abcd|Aether Shout|Interrupted|0",
    "NetworkCancelAbility",
    dict{
      "sourceId": "400000AB",
      "source": "Caster",
      "id": "ABCD",
      "name": "Aether Shout",
      "reason": "Interrupted",
    },
  )
)
verify("starts and resets a timeline from numbered system messages", () => {
  let document = model(`start SystemLogMessage id="7DC" param1="141E"
wipe SystemLogMessage id="7DE"
phase prishe { step opening { enter SystemLogMessage id="7DC" param1="141E"; }; }`)
  validate(document)
  equal(
    starts(document, 1000.0, "41|2026-11-02T00:00:01.000Z|80000001|7dc|0|141f|0|0123456789ABCDEF"),
    false,
  )
  let running =
    initial(document)->observed(
      2000.0,
      "41|2026-11-02T00:00:02.000Z|80000001|7dc|0|141e|0|0123456789ABCDEF",
    )
  equal(running.phaseId, Some("prishe/opening"))
  equal(
    observed(
      running,
      3000.0,
      "41|2026-11-02T00:00:03.000Z|80000001|7de|0|0|0|0123456789ABCDEF",
    ).running,
    false,
  )
})
verify(
  "enters a phase from either combatant-add representation with exact producer identifiers",
  () => {
    let document = model(`start "StartsUsing" id="A123"
phase first { step main { enter "StartsUsing" id="A123"; }; }
phase staging { step main {
  enter "AddedCombatant" name="Understudy" npcBaseId="19200" npcNameId="123" job="1A" level="46" ownerId="000000CD" worldId="28" from="first/main"
  event clones 0 name="Clones"
}; }`)
    let active = input(initial(document), 0.0, [{kind: "StartsUsing", fields: dict{"id": "A123"}}])
    validate(document)
    [
      "[00:00:01.000] AddCombatant 03:400000ab:Understudy:1a:46:000000cd:28:Jenova:123:19200:1:1:0:0:0:0:100:100:0:0",
      "03|2026-11-02T00:00:01.000Z|400000ab|Understudy|1a|46|000000cd|28|Jenova|123|19200|1|1|0|0|0|0|100|100|0|0|0123456789ABCDEF",
    ]->Array.forEach(line => {
      mapped(
        line,
        "AddedCombatant",
        dict{
          "id": "400000AB",
          "name": "Understudy",
          "npcBaseId": "19200",
          "npcNameId": "123",
          "job": "1A",
          "level": "46",
          "ownerId": "000000CD",
          "worldId": "28",
        },
      )
      equal(active->observed(1000.0, line)->cues, ["staging/main/clones"])
    })
  },
)
verify("uses the existing parser for both network and display cast forms", () => {
  let network = "20|2026-11-02T00:00:00.000Z|40000001|Boss|a123|Cast|10000001|Player|3.0|0|0|0|0|0123456789ABCDEF"
  [network, displayCast]->Array.forEach(line =>
    mapped(
      line,
      "StartsUsing",
      dict{
        "id": "A123",
        "source": "Boss",
        "sourceId": "40000001",
        "target": "Player",
        "targetId": "10000001",
      },
    )
  )
})
verify("enters a survivor phase from either numbered death record form", () => {
  let document = model(`start "StartsUsing" id="A123"
phase duo { step main { enter "StartsUsing" id="A123"; }; }
phase solo { step main {
  enter "WasDefeated" target="Fallen" targetId="400000AB" from="duo/main"
  event survivor 0 name="Survivor"
}; }`)
  let active = initial(document)->observed(0.0, displayCast)
  validate(document)
  [
    "25|2026-11-02T00:00:01.000Z|400000ab|Fallen|100000cd|Player|0123456789ABCDEF",
    "[00:00:01.000] Death 19:400000ab:Fallen:100000cd:Player",
  ]->Array.forEach(line => {
    equal(
      map(line).fields,
      dict{"source": "Player", "sourceId": "100000CD", "target": "Fallen", "targetId": "400000AB"},
    )
    equal(active->observed(1000.0, line)->cues, ["solo/main/survivor"])
  })
})
verify("starts a timeline from the NPC dialogue ID in either log representation", () => {
  let document = model(`start "NpcYell" npcNameId="02D2" npcYellId="07AF"`)
  validate(document)
  [
    "266|2026-11-02T00:00:00.000Z|4001f001|02d2|07af|0123456789ABCDEF",
    "[00:00:00.000] 266 10A:4001f001:02d2:07af",
  ]->Array.forEach(line => {
    equal(map(line).fields, dict{"npcId": "4001F001", "npcNameId": "02D2", "npcYellId": "07AF"})
    equal(starts(document, 0.0, line), true)
  })
})
verify("starts a timeline from battle dialogue while preserving milliseconds and IDs", () => {
  let document = model(`start "BattleTalk2" instanceContentTextId="840C" displayMs="5000"`)
  validate(document)
  [
    "267|2026-11-02T00:00:00.000Z|40000001|80034e2b|02ce|840c|5000|0|2|0|0|0123456789ABCDEF",
    "[00:00:00.000] 267 10B:40000001:80034e2b:02ce:840c:5000:0:2:0:0",
  ]->Array.forEach(line => {
    equal(
      map(line).fields,
      dict{
        "displayMs": "5000",
        "instance": "80034E2B",
        "instanceContentTextId": "840C",
        "npcId": "40000001",
        "npcNameId": "02CE",
      },
    )
    equal(starts(document, 0.0, line), true)
  })
})
verify("lets countdown cancellation close an authored preparation schedule", () => {
  let document = model(`start "Countdown" result="00" countdownTime="13"
finish "CountdownCancel" id="10FF0001"
event "ready" 13 name="Ready"`)
  validate(document)
  let active = initial(document)->observed(0.0, "[00:00:00.000] 268 10C:10ff0001:0036:13:00:Player")
  let stopped =
    active->observed(1000.0, "269|2026-11-02T00:00:01.000Z|10ff0001|0036|Player|0123456789ABCDEF")
  partial(upcoming(active, 1), [{"eventId": "ready", "remainingMs": 13_000}])
  equal(stopped.running, false)
  equal(upcoming(stopped, 1), [])
})
verify("keeps actor control categories, parameters and packet families distinct", () => {
  let document = model(`start "ActorControlExtra" category="0197" param1="1E44"`)
  validate(document)
  let extra = "[00:00:00.000] 273 111:40000001:0197:1e44:0:0:0"
  let self = "274|2026-11-02T00:00:00.000Z|40000001|0197|1e44|0|0|0|00a|b|0123456789ABCDEF"
  partial(map(extra).fields, {"category": "0197", "id": "40000001", "param1": "1E44"})
  partial(map(self).fields, {"param5": "00A", "param6": "B"})
  equal(starts(document, 0.0, extra), true)
  equal(starts(document, 0.0, self), false)
})
verify("cancels an authored cast schedule only for the matching source and cast", () => {
  let document = model(`start "StartsUsing" id="408D"
finish "NetworkCancelAbility" id="408D" sourceId="40000001" reason="Cancelled"
event "impact" 2 name="Impact"`)
  let cast = "[00:00:00.000] StartsCasting 14:40000001:Boss:408D:Cast:10000001:Player:2.0:0:0:0:0"
  let other = "[00:00:01.000] CancelAction 17:40000002:Other:408d:Cast:Cancelled"
  let cancel = "[00:00:01.000] CancelAction 17:40000001:Boss:408d:Cast:Cancelled"
  let unrelated = initial(document)->observed(0.0, cast)->observed(1000.0, other)
  let stopped = observed(unrelated, 1000.0, cancel)
  validate(document)
  partial(upcoming(unrelated, 1), [{"eventId": "impact"}])
  equal(upcoming(stopped, 1), [])
})
verify("matches batched MapEffect flags without inventing an instance", () => {
  let line = "[00:00:00.000] 257 101::0002abcd:ff::"
  let document = model(`start "MapEffect" flags="0002ABCD" location="FF"`)
  let constrained = model(`start "MapEffect" flags="0002ABCD" location="FF" instance="0"`)
  validate(document)
  mapped(line, "MapEffect", dict{"flags": "0002ABCD", "location": "FF"})
  equal(starts(document, 0.0, line), true)
  equal(starts(constrained, 0.0, line), false)
})
verify("matches the numbered tether ID and preserves actor direction", () => {
  let document = model(`start "Tether" id="000A" source="Boss" target="Player"`)
  validate(document)
  [
    "35|2026-11-02T00:00:00.000Z|40003202|Boss|10ff0001|Player|0000|0000|000a|10029769|000F|0000|0123456789ABCDEF",
    "[00:00:00.000] Tether 23:40003202:Boss:10ff0001:Player:0000:0000:000a:10029769:000F:0000",
  ]->Array.forEach(line => {
    partial(map(line).fields, {"id": "000A", "sourceId": "40003202", "targetId": "10FF0001"})
    equal(starts(document, 0.0, line), true)
  })
})
verify("preserves literal chat text and marker padding without translating names", () => {
  mapped(
    "00|2026-11-02T00:00:00.000Z|0038||예제: 시작|0123456789ABCDEF",
    "GameLog",
    dict{"code": "0038", "line": "예제: 시작"},
  )
  mapped(
    "27|2026-11-02T00:00:00.000Z|10000001|대상|0|0|00a9|0|0123456789ABCDEF",
    "HeadMarker",
    dict{"id": "00A9", "target": "대상", "targetId": "10000001"},
  )
  mapped(
    "01|2026-11-02T00:00:00.000Z|35a|Zone|0123456789ABCDEF",
    "ChangeZone",
    dict{"id": "35A", "name": "Zone"},
  )
})
verify("projects either effect family and keeps the later row's target", () => {
  let snapshot = {
    "currentHp": "",
    "currentMp": "",
    "heading": "",
    "maxHp": "",
    "maxMp": "",
    "x": "",
    "y": "",
    "z": "",
  }
  let metadata = {
    "actionAnimationId": "a123",
    "actionId": "a123",
    "animationLockTime": "0.600",
    "effectDisplayType": "01",
    "ownerId": "00",
    "ownerName": "",
    "rotationHex": "8D5A",
  }
  let effects = Array.make(~length=8, {"flags": "0", "value": "0"})
  let base = {
    "ability": "Hit",
    "abilityId": "a123",
    "actionSequence": "1",
    "effects": effects,
    "kind": "Ability",
    "lineType": "21",
    "messageType": "ActionEffect",
    "metadata": metadata,
    "source": "Boss",
    "sourceId": "40000001",
    "sourceSnapshot": snapshot,
    "target": "Player",
    "targetCount": 2,
    "targetId": "10000001",
    "targetIndex": 0,
    "targetSnapshot": snapshot,
    "time": "[00:00:00.000]",
  }
  let later = {
    "ability": "Hit",
    "abilityId": "0000A123",
    "actionSequence": "00000001",
    "effects": effects,
    "kind": "NetworkAOEAbility",
    "lineType": "22",
    "messageType": "AOEActionEffect",
    "metadata": metadata,
    "source": "Boss",
    "sourceId": "000040000001",
    "sourceSnapshot": snapshot,
    "target": "Player",
    "targetCount": 2,
    "targetId": "10000002",
    "targetIndex": 1,
    "targetSnapshot": snapshot,
    "time": "[00:00:00.000]",
  }
  equal(base->eventValue->Profile.observation->Option.map(signal => signal.kind), Some("Ability"))
  partial(
    later->eventValue->Profile.observation,
    {"kind": "Ability", "fields": {"targetId": "10000002"}},
  )
  equal(
    later->executionFields->ActionExecutions.actionExecutionKey,
    base->executionFields->ActionExecutions.actionExecutionKey,
  )
})
verify("reports every unsupported requirement, including inactive alternatives and exits", () => {
  let result = inspect(`start "Ability" id="START"
phase one { step main {
  enter "Ability" id="START"
  branch order open=0 close=1 {
    option left { when "Ability" id="LEFT"; }
    option right {
      when "Ability" id="RIGHT"
      loop loop start=0 every=5 {
        until "RSVData" key="EXIT" at=1
        event event 1 name="Event" { sync 1 "Ability" x="10"; }
      }
    }
  }
}; }
phase next { step main {
  enter "Ability" id="NEXT" from="one/main"
  event exit 1 name="Exit" { sync 1 "GainsEffect" id="123"; }
}; }`)
  equal(
    result.diagnostics,
    [invalidKind("RSVData"), invalidField("Ability", "x"), invalidField("GainsEffect", "id")],
  )
})
verify("passes GameLog patterns unchanged to the host filter", () => {
  let escaped = json(".*finished\\.")
  let source = `start "GameLog" code="0038" {
    field "line" "start" "begin"
}
wipe "GameLog" code="0038" line="start"
finish "GameLog" code="001D" {
    regex "line" ${escaped} ".*finish[.!]"
}`
  let result = inspect(source)
  let unsupported = inspect(source ++ "\nfinish \"GameLog\" code=\"0038\"")
  equal(
    result.chatRules,
    [
      {"code": "0038", "mode": "exact", "text": "start"},
      {"code": "0038", "mode": "exact", "text": "begin"},
      {"code": "001D", "mode": "regex", "text": ".*finished\\."},
      {"code": "001D", "mode": "regex", "text": ".*finish[.!]"},
    ],
  )
  equal(result.diagnostics, [])
  equal(unsupported.chatRules, [])
  equal(
    unsupported.diagnostics,
    [diagnostic("GameLog", Some("line"), Subscriptions.UnsupportedChatFilter)],
  )
})
verify("passes backreferences through to the ACT host", () => {
  let pattern = "(?:(a)|(b))+\\1"
  let escaped = json(pattern)
  let result = inspect(`start "GameLog" code="001D" { regex "line" ${escaped}; }`)
  equal(result.diagnostics, [])
  equal(result.chatRules, [{"code": "001D", "mode": "regex", "text": pattern}])
})
verify("maps a Director wipe from either numbered record form", () => {
  let document = model(`start "InCombat" inGameCombat="1"
wipe "ActorControl" command="4000000F"
phase opening { step main { enter "InCombat" inGameCombat="1"; }; }`)
  let running = initial(document)->observed(0.0, "[00:00:00.000] 260 104:0:1:0:1")
  validate(document)
  equal(running.phaseId, Some("opening/main"))
  [
    "33|2026-11-02T00:00:01.000Z|80034e6c|4000000f|b5d|00|00|00|0123456789ABCDEF",
    "[00:00:01.000] Director 21:80034e6c:4000000f:b5d:00:00:00",
  ]->Array.forEach(line => {
    partial(map(line).fields, {"command": "4000000F", "data0": "B5D", "instance": "80034E6C"})
    let stopped = observed(running, 1000.0, line)
    equal(stopped.running, false)
    equal(stopped.occurrences, [])
  })
})
verify("feeds mapped observations through the same executor used by synthetic replay", () => {
  let document = model(`start "StartsUsing" id="A123"
event "event" 0 name="Event"`)
  validate(document)
  equal(initial(document)->observed(0.0, displayCast)->cues, ["event"])
})
verify("checks the shared host subscription limit and refuses a partial subscription list", () => {
  let lines =
    Array.fromInitializer(~length=257, index => json("echo " ++ Int.toString(index)))->Array.join(
      " ",
    )
  let result = inspect(`start "GameLog" code="0038" { field "line" ${lines}; }`)
  equal(result.chatRules, [])
  equal(result.diagnostics, [diagnostic("GameLog", None, Subscriptions.UnsupportedChatFilter)])
})
verify(
  "treats inherited object names as unavailable kinds and preserves unsupported field requirements",
  () => {
    let result = inspect(`start "constructor"
wipe "Ability" { field "__proto__" "value"; }`)
    equal(result.diagnostics, [invalidKind("constructor"), invalidField("Ability", "__proto__")])
  },
)
