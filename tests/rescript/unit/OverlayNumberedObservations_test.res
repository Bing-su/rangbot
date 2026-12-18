module Input = CombatInputFixture
let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
@val @scope("Object") external merge: (dict<unit>, unknown, 'patch) => unknown = "assign"
let network = (code, body) => code ++ "|2026-11-03T12:00:00+09:00|" ++ body ++ "|0123456789abcdef"
let both = (code, fields) => {
  let hex = code->Float.fromString->Option.getOrThrow->LogTest.Check.hex->String.toUpperCase
  [
    network(code, fields->Array.join("|")),
    "[12:00:00.000] " ++ code ++ " " ++ hex ++ ":" ++ fields->Array.join(":"),
  ]
}
let check = (title, run) => Vitest.verify("typed numbered log fixtures " ++ title, run)
let parsed = line => LogInput.read(line).parsed

both(
  "264",
  ["40000001", "12345678", "00000001", "1", "0", "-2.5", "3", "0", "00000000"],
)->Array.forEach(line =>
  Vitest.verify(
    "preserves zero and signed coordinates when AbilityExtra carries position data: " ++ line,
    () => {
      partial(
        parsed(line),
        {
          "event": {"dataFlag": 1, "id": "12345678", "x": 0, "y": -2.5, "z": 3},
          "kind": "event",
        },
      )
    },
  )
)

[
  both("264", ["40000001", "1234", "00000001", "1", "", "2", "3", "0", "00000000"]),
  both("264", ["40000001", "1234", "00000001", "0", "0", "", "", "0", "00000000"]),
  both("268", ["10000001", "0036", "65536", "00", "Player"]),
  both("265", ["86", "Zone", "True", "256", "0", "0", "0", "0"]),
]
->Array.flat
->Array.forEach(line =>
  Vitest.verify("rejects inconsistent or out-of-range producer fields: " ++ line, () => {
    equal(parsed(line), LogEventTypes.Invalid({}))
  })
)

Vitest.verify(
  "preserves a colon in the ContentFinderSettings territory and reads all following fields",
  () => {
    let line = "265|2026-11-03T12:00:00.0000000+09:00|0086|Zone: Subarea|True|1|2|4|5|3|0"
    partial(
      parsed(line),
      {
        "kind": "event",
        "event": {
          "kind": "ContentFinderSettings",
          "zoneName": "Zone: Subarea",
          "inContentFinderContent": true,
          "unrestrictedParty": 1,
          "minimalItemLevel": 2,
          "silenceEcho": 4,
          "explorerMode": 5,
          "levelSync": 3,
        },
      },
    )
  },
)

type fixture = {code: string, kind: string, fields: unknown, messageType?: string}
type combatCase = {bits: array<string>, fields: unknown}
type invalidCase = {code: string, fields: array<string>}
let fixtures: array<fixture> = [
  {
    code: "37",
    fields: Replay.raw({"currentHp": 117_941, "currentShield": 0, "sequenceId": "0000003A"}),
    kind: "NetworkEffectResult",
    messageType: "EffectResult",
  },
  {
    code: "39",
    fields: Replay.raw({"currentHp": 178_669, "maxHp": 191_948, "x": -648.3234}),
    kind: "NetworkUpdateHP",
    messageType: "UpdateHp",
  },
  {
    code: "38",
    fields: Replay.raw({
      "currentShield": 24,
      "data0": "1500",
      "hp": 75_407,
      "statusWords": ["0A016D", "41F00000", "E0000000", "1E016C", "41F00000", "E0000000"],
    }),
    kind: "StatusEffect",
    messageType: "StatusList",
  },
  {
    code: "42",
    fields: Replay.raw({
      "statusWords": [
        "0A0168",
        "41F00000",
        "E0000000",
        "14016A",
        "41F00000",
        "E0000000",
        "29310030",
        "44835452",
        "10FF0001",
      ],
    }),
    kind: "StatusList3",
    messageType: "StatusList3",
  },
  {
    code: "43",
    fields: Replay.raw({
      "currentHp": 107_111,
      "statusWords": [
        "131082",
        "0",
        "E0000000",
        "1083",
        "0",
        "E0000000",
        "130214D3",
        "0",
        "10FF0001",
      ],
    }),
    kind: "StatusEffectListForay3",
    messageType: "StatusEffectListForay3",
  },
  {
    code: "24",
    fields: Replay.raw({
      "currentHp": 32_134,
      "damage": "9920",
      "sourceCurrentHp": 7_328_307,
      "which": "DoT",
    }),
    kind: "NetworkDoT",
    messageType: "DoTHoT",
  },
  {
    code: "31",
    fields: Replay.raw({"data0": "FA753019", "data3": "7F47"}),
    kind: "NetworkGauge",
    messageType: "Gauge",
  },
  {
    code: "36",
    fields: Replay.raw({"bars": 3, "valueHex": "6A90"}),
    kind: "LimitBreak",
    messageType: "LimitBreak",
  },
  {
    code: "33",
    fields: Replay.raw({"command": "4000000F", "data0": "B5D", "instance": "80034E6C"}),
    kind: "ActorControl",
    messageType: "Director",
  },
  {
    code: "03",
    fields: Replay.raw({"currentHp": 30_460, "job": "24", "worldId": "28", "x": -0.76}),
    kind: "AddedCombatant",
    messageType: "AddCombatant",
  },
  {
    code: "04",
    fields: Replay.raw({"currentHp": 816, "owner": "0000", "y": -292.0904}),
    kind: "RemovedCombatant",
    messageType: "RemoveCombatant",
  },
  {
    code: "23",
    fields: Replay.raw({"id": "408D", "name": "Veraero II", "reason": "Cancelled"}),
    kind: "NetworkCancelAbility",
    messageType: "CancelAction",
  },
  {
    code: "25",
    fields: Replay.raw({"sourceId": "4000016E", "targetId": "10FF0002"}),
    kind: "WasDefeated",
    messageType: "Death",
  },
  {
    code: "28",
    fields: Replay.raw({"operation": "Delete", "waymark": "7", "x": 0}),
    kind: "NetworkRaidMarker",
    messageType: "WaymarkMarker",
  },
  {
    code: "29",
    fields: Replay.raw({"operation": "Delete", "targetId": "4000641D", "targetName": ""}),
    kind: "NetworkTargetMarker",
    messageType: "SignMarker",
  },
  {
    code: "34",
    fields: Replay.raw({"targetId": "4001C51C", "toggle": "00"}),
    kind: "NameToggle",
    messageType: "NameToggle",
  },
  {
    code: "35",
    fields: Replay.raw({"id": "0001", "targetId": "10FF0001"}),
    kind: "Tether",
    messageType: "Tether",
  },
  {
    code: "40",
    fields: Replay.raw({"id": "578", "placeNameSub": "Upper Stratum"}),
    kind: "Map",
    messageType: "ChangeMap",
  },
  {
    code: "41",
    fields: Replay.raw({"id": "901", "param0": "619A9200"}),
    kind: "SystemLogMessage",
    messageType: "SystemLogMessage",
  },
  {
    code: "258",
    fields: Replay.raw({"category": "Add", "fateId": "000000DE", "progress": "00000000"}),
    kind: "FateDirector",
  },
  {
    code: "259",
    fields: Replay.raw({"ceKey": "07", "popTime": "632912D5", "timeRemaining": "0000"}),
    kind: "CEDirector",
  },
  {code: "261", fields: Replay.raw({"change": "Add", "id": "40008953"}), kind: "CombatantMemory"},
  {
    code: "263",
    fields: Replay.raw({"heading": 1.524, "id": "0005", "x": -98.697, "y": -102.359, "z": 10.01}),
    kind: "StartsUsingExtra",
  },
  {
    code: "264",
    fields: Replay.raw({"animationTargetId": "1234ABCD", "dataFlag": 0, "x": "", "y": "", "z": ""}),
    kind: "AbilityExtra",
  },
  {
    code: "265",
    fields: Replay.raw({"inContentFinderContent": false, "unrestrictedParty": 0, "zoneId": "86"}),
    kind: "ContentFinderSettings",
  },
  {
    code: "266",
    fields: Replay.raw({"npcId": "4001F001", "npcNameId": "02D2", "npcYellId": "07AF"}),
    kind: "NpcYell",
  },
  {
    code: "267",
    fields: Replay.raw({"displayMs": 5000, "instanceContentTextId": "840C"}),
    kind: "BattleTalk2",
  },
  {
    code: "268",
    fields: Replay.raw({"countdownTime": 13, "result": "00", "worldId": "0036"}),
    kind: "Countdown",
  },
  {
    code: "269",
    fields: Replay.raw({"id": "10FF0001", "name": "Tini Poutini", "worldId": "0036"}),
    kind: "CountdownCancel",
  },
  {
    code: "256",
    fields: Replay.raw({"id": 257, "name": "MapEffect", "source": "OverlayPlugin", "version": 1}),
    kind: "LineRegistration",
  },
  {
    code: "257",
    fields: Replay.raw({"flags": "00020001", "instance": "800375A9", "location": "09"}),
    kind: "MapEffect",
  },
  {
    code: "260",
    fields: Replay.raw({
      "inACTCombat": false,
      "inGameCombat": false,
      "isACTChanged": true,
      "isGameChanged": true,
    }),
    kind: "InCombat",
  },
  {
    code: "262",
    fields: Replay.raw({
      "key": "_rsv_32789_-1_1_0_1_SE2DC5B04_EE2DC5B04",
      "locale": "en",
      "value": "Run: ****mi* (Omega Version)",
    }),
    kind: "RSVData",
  },
]
let combatCases: array<combatCase> = [
  {
    bits: ["0", "1", "0", "1"],
    fields: Replay.raw({
      "inACTCombat": false,
      "inGameCombat": true,
      "isACTChanged": false,
      "isGameChanged": true,
    }),
  },
  {
    bits: ["1", "0", "1", "0"],
    fields: Replay.raw({
      "inACTCombat": true,
      "inGameCombat": false,
      "isACTChanged": true,
      "isGameChanged": false,
    }),
  },
  {
    bits: ["1", "1", "0", "1"],
    fields: Replay.raw({
      "inACTCombat": true,
      "inGameCombat": true,
      "isACTChanged": false,
      "isGameChanged": true,
    }),
  },
]
let invalid: array<invalidCase> = [
  {code: "256", fields: ["-1", "OverlayPlugin", "MapEffect", "2"]},
  {code: "256", fields: ["4294967296", "OverlayPlugin", "MapEffect", "2"]},
  {code: "256", fields: ["0x101", "OverlayPlugin", "MapEffect", "2"]},
  {code: "256", fields: ["257", "OverlayPlugin", "MapEffect", "1.5"]},
  {code: "256", fields: ["257", "OverlayPlugin", "MapEffect", "4294967296"]},
  {code: "256", fields: ["257", "OverlayPlugin", "MapEffect", ""]},
  {code: "257", fields: ["800375A", "00020001", "09", "", ""]},
  {code: "257", fields: ["", "00020001G", "09", "", ""]},
  {code: "257", fields: ["", "00020001", "100", "", ""]},
  {code: "260", fields: ["true", "0", "1", "1"]},
  {code: "260", fields: ["1", "2", "1", "1"]},
  {code: "260", fields: ["1", "0", "01", "1"]},
  {code: "260", fields: ["1", "0", "1", ""]},
]

fixtures->Array.forEach(({code, kind, fields, ?messageType}) =>
  check(
    "interprets " ++ kind ++ " from both source forms without changing its original identity",
    () => {
      let sources = Input.numbered->Array.filter(example => example.name == kind)
      equal(sources->Array.length, 2)
      sources->Array.forEach(
        ({line}) => {
          let result = LogInput.read(line)
          switch result.parsed {
          | LogEventTypes.Event({event}) =>
            partial(
              event,
              merge(
                dict{},
                fields,
                {
                  "kind": kind,
                  "lineType": code,
                  "messageType": messageType->Option.getOr(code),
                },
              ),
            )
            equal(ZodSchema.parse(LogEventCodecs.schema, event), event)
          | _ => JsError.throwWithMessage("Missing environment observation")
          }
          equal(result.record->Option.map(record => record.raw), Some(line))
        },
      )
    },
  )
)

let mapEffect = ["", "0002aBcD", "FF", "", ""]
both("257", mapEffect)->Array.forEach(line =>
  check(
    "preserves the current batched MapEffect form with an unavailable instance and blank padding: " ++
    line,
    () => {
      let result = LogInput.read(line)
      partial(
        result.parsed,
        {
          "event": {"flags": "0002aBcD", "instance": "", "kind": "MapEffect", "location": "FF"},
          "kind": "event",
        },
      )
      equal(
        result.record->Option.map(record => record.rawFields->Array.slice(~start=2)),
        Some(mapEffect),
      )
    },
  )
)

combatCases->Array.forEach(({bits, fields}) =>
  check("keeps combat and change flags independent for " ++ bits->Array.join(","), () => {
    both("260", bits)->Array.forEach(
      line =>
        partial(
          parsed(line),
          {"event": merge(dict{}, fields, {"kind": "InCombat"}), "kind": "event"},
        ),
    )
  })
)

both("256", ["4294967295", "OverlayPlugin", "Extension", "4294967295"])->Array.forEach(line =>
  check("reads the entire UInt32 range for registration numbers: " ++ line, () => {
    partial(parsed(line), {"event": {"id": 4294967295.0, "version": 4294967295.0}, "kind": "event"})
  })
)

["  한국어|: text\\nnext\\r  ", ""]->Array.forEach(value =>
  check("preserves RSV text literally: " ++ value, () => {
    both("262", ["ko", "0000001C", "_rsv_key", value])->Array.forEach(
      line => {
        let {parsed, record} = LogInput.read(line)
        partial(
          parsed,
          {"event": {"key": "_rsv_key", "locale": "ko", "value": value}, "kind": "event"},
        )
        equal(record->Option.flatMap(record => record.rawFields->Array.get(3)), Some("0000001C"))
        equal(record->Option.flatMap(record => record.fields->Dict.get("value")), Some(value))
      },
    )
  })
)

invalid->Array.forEach(({code, fields}: invalidCase) =>
  check(
    "rejects invalid " ++
    code ++
    " fields " ++
    fields->Array.join(",") ++ " while retaining the source record",
    () => {
      both(code, fields)->Array.forEach(
        line => {
          let result = LogInput.read(line)
          equal(result.parsed, LogEventTypes.Invalid({}))
          equal(result.record->Option.map(record => record.raw), Some(line))
        },
      )
    },
  )
)

Vitest.verify(
  "does not cancel pending alerts or change log language from combat/RSV observations",
  () => {
    let lines = [
      network("01", "123|Synthetic"),
      network("20", "40000001|Boss|ABCD|Attack|10000001|Player|1.50|0|0|0|0"),
      network("260", "0|0|1|1"),
      network("262", "ko|00000005|_rsv_key|hello"),
    ]
    let events =
      lines
      ->Array.mapWithIndex((line, index) =>
        Replay.raw(Input.log(Int.toFloat(index + 1), Int.toFloat(index * 100), line))
      )
      ->Array.concat([Replay.raw(Input.tick(5.0, 1100.0))])
    let result = Replay.run(Replay.raw(WireEncounterFixture.example), Replay.raw(events), None)
    equal(at(result.frames, 2).record->Option.map(record => record.kind), Some("InCombat"))
    equal(at(result.frames, 3).context.logLanguage, "unknown")
    partial(result.current.alerts, [{"dueMs": 1100, "messageKey": "move"}])
  },
)
