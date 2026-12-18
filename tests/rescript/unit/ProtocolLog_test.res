open LogTest
module Protocol = ProtocolLogReader

type pair = {display: string, name: string, network: string}
let numbered = CombatInputFixture.numbered

let time = "2026-11-03T12:00:00+09:00"
let hash = "0123456789abcdef"
let network = body => body->String.replace("TIME", time) ++ "|" ++ hash
let display = line => line->String.startsWith("[")
let check = (line, expected) => Protocol.parse(line)->Vitest.expect->Vitest.matches(expected)
let rejected = line => check(line, {"kind": "invalid"})
let pairs = numbered->Array.filterMapWithIndex((entry, index) =>
  switch numbered->Array.get(index + 1) {
  | Some(next) if !display(entry.line) && next.name == entry.name && display(next.line) =>
    Some({display: next.line, name: entry.name, network: entry.line})
  | _ => None
  }
)

Vitest.verify(
  "preserves generated chat text in both layouts including delimiters and empty fields",
  () => {
    let text =
      Check.constants(["a", "한", "😀", ":", "|", " ", "\t"])
      ->Check.array({"maxLength": 40})
      ->Check.map(parts => parts->Array.join(""))
    let generated = Check.property(text, line => {
      let expected = {
        "kind": "event",
        "event": {"kind": "GameLog", "fields": {"code": "0038", "name": "", "line": line}},
      }
      check(network("00|TIME|0038||" ++ line), expected)
      check("[12:00:00.000] ChatLog 00:0038::" ++ line, expected)
    })
    Check.verify(generated, {"numRuns": 100, "examples": [[""], [":한|😀:"]]})
  },
)

Vitest.verify("preserves generated packet words and requires the final terminator", () => {
  let word =
    Check.integer({"min": 0.0, "max": 4294967295.0})->Check.map(number =>
      Check.hex(number)->String.padStart(8, "0")
    )
  let generated = Check.property(word->Check.array({"minLength": 1, "maxLength": 24}), words => {
    let expected = {
      "kind": "event",
      "event": {"kind": "PacketDump", "repeating": words->Array.map(item => [item])},
    }
    let networkWords = "252|TIME|" ++ words->Array.join("|")
    let displayWords = "[12:00:00.000] PacketDump FC:" ++ words->Array.join(":")
    check(network(networkWords ++ "|"), expected)
    check(displayWords ++ ":", expected)
    rejected(network(networkWords))
    rejected(displayWords)
  })
  Check.verify(generated, {"numRuns": 100, "examples": [[["00000000", "ffffffff", "00000000"]]]})
})

Vitest.verify("keeps the complete set of pinned wire pairs", () => equal(pairs->Array.length, 47))

examples("maps only the current PlayerStats fields in each format", [false, true], display => {
  let fields = "21:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:FEDCBA9876543210"
  let line = display
    ? "[12:00:00.000] PlayerStats 0C:" ++ fields
    : network("12|TIME|" ++ fields->String.replaceAll(":", "|"))
  check(
    line,
    {
      "kind": "event",
      "event": {
        "kind": "PlayerStats",
        "fields": {
          "job": "21",
          "spellSpeed": "380",
          "tenacity": "1260",
          "localContentId": "FEDCBA9876543210",
        },
      },
    },
  )
  let extra = display
    ? line->String.replace(":1260:", ":0:1260:")
    : line->String.replace("|1260|", "|0|1260|")
  rejected(extra)
})

let readExample = (name, line) => {
  let {record, parsed} = LogInput.read(line)
  switch (Protocol.parse(line), record, parsed) {
  | (Event({event}), Some(record), LogEventTypes.Event(_)) =>
    equal(record, event)
    equal(record.kind, name)
    equal(record.raw, line)
    equal(record.fields->Dict.get("timestamp"), Some(record.time))
    equal(record.rawFields->Array.length >= 2, true)
    equal(frozen(record.fields), true)
    record
  | _ => JsError.throwWithMessage("Missing source record for " ++ name ++ ": " ++ line)
  }
}

pairs->Array.forEach(pair =>
  Vitest.verify(
    "preserves the pinned " ++ pair.name ++ " payload and normalized ingress in both formats",
    () => {
      let received = readExample(pair.name, pair.network)
      let displayed = readExample(pair.name, pair.display)
      equal(
        received.rawFields->Array.slice(~start=2),
        pair.network->String.split("|")->Array.slice(~start=2, ~end=-1),
      )
      equal(
        displayed.rawFields->Array.slice(~start=2)->Array.join(":"),
        received.rawFields->Array.slice(~start=2)->Array.join(":"),
      )
      let original = received.fields->Dict.copy
      original->Dict.set("timestamp", displayed.time)
      original->Dict.set("type", displayed.rawFields->Array.getUnsafe(0))
      equal(displayed.fields, original)
      equal(displayed.repeating, received.repeating)
    },
  )
)
Vitest.verify("reads the unpaired PartyList sample", () => {
  let unpaired =
    numbered->Array.filter(entry =>
      !(pairs->Array.some(pair => pair.network == entry.line || pair.display == entry.line))
    )
  equal(unpaired->Array.map(entry => entry.name), ["PartyList"])
  unpaired->Array.forEach(entry => readExample(entry.name, entry.line)->ignore)
})
examples(
  "preserves the trailing countdown name",
  [
    ("[12:00:00.000] 268 10C:10FF0001:0036:13:00:Player: Name", "Countdown"),
    ("[12:00:00.000] 269 10D:10FF0001:0036:Player: Name", "CountdownCancel"),
  ],
  ((line, kind)) =>
    check(line, {"event": {"fields": {"name": "Player: Name"}, "kind": kind}, "kind": "event"}),
)

module Catalog = {
  let definitions = LogLineDefinitions.definitions
  let overlayDefinitions =
    definitions->Array.filter(definition => definition.source == LogLineDefinitions.Overlay)

  Vitest.verify("distinguishes actual log formats from the None matcher wildcard", () => {
    equal(definitions->Array.length, 56)
    equal(definitions->Array.map(definition => definition.lineType)->Set.fromArray->Set.size, 56)
    equal(overlayDefinitions->Array.length, 19)
    equal(Protocol.parse(network("999|TIME|unknown")), Protocol.Ignored({}))
    equal(Protocol.parse("[12:00:00.000] None 3E7:unknown"), Protocol.Ignored({}))
  })
  Vitest.verify("represents each OverlayPlugin format in both source layouts", () =>
    overlayDefinitions->Array.forEach(definition => {
      equal(numbered->Array.some(entry => entry.name == definition.name), true)
      equal(
        numbered->Array.some(entry => entry.name == definition.name && display(entry.line)),
        true,
      )
      equal(
        numbered->Array.some(entry => entry.name == definition.name && !display(entry.line)),
        true,
      )
    })
  )
  Vitest.verify("retains independent combat flags as raw values", () =>
    check(
      network("260|TIME|1|0|1|0"),
      {
        "event": {
          "fields": {
            "inACTCombat": "1",
            "inGameCombat": "0",
            "isACTChanged": "1",
            "isGameChanged": "0",
          },
          "kind": "InCombat",
        },
        "kind": "event",
      },
    )
  )
  Vitest.verify("preserves delimiters inside trailing chat, territory and RSV text", () => {
    check(network("00|TIME|0038||A|B||C"), {"event": {"fields": {"line": "A|B||C"}}})
    check(
      "[12:00:00.000] Territory 01:123:Area: Subarea",
      {"event": {"fields": {"name": "Area: Subarea"}}},
    )
    check(
      network("262|TIME|en|00000009|_rsv_key|A|B|C"),
      {"event": {"fields": {"key": "_rsv_key", "value": "A|B|C"}}},
    )
    check(
      "262|2026-10-16T12:00:00.0000000+09:00||00000005|_rsv:key|A|B:C|0",
      {
        "event": {"fields": {"key": "_rsv:key", "locale": "", "value": "A|B:C"}},
      },
    )
    check(
      "[12:00:00.000] 262 106:en:00000009:_rsv_key:A:B: C",
      {"event": {"fields": {"value": "A:B: C"}}},
    )
  })
  Vitest.verify("keeps a leading space in the field where it appeared", () =>
    check(
      "[12:00:00.000] ChatLog 00:0038: Player:message",
      {
        "event": {"fields": {"code": "0038", "line": "message", "name": " Player"}},
        "kind": "event",
      },
    )
  )
  examples(
    "preserves the pinned LogGuide diagnostic payload verbatim",
    [
      (
        "251|2019-05-21T19:11:02.0268703-07:00|ProcessTCPInfo: New connection detected for Process [2644]: 192.168.1.70:49413=>204.2.229.85:55021|909171c500bed915f8d79fc04d3589fa",
        "Debug",
      ),
      (
        "253|2019-05-21T19:11:02.0268703-07:00|FFXIV PLUGIN VERSION: 1.7.2.12, CLIENT MODE: FFXIV_64|845e2929259656c833460402c9263d5c",
        "Version",
      ),
    ],
    ((line, kind)) =>
      check(
        line,
        {
          "event": {
            "format": "network",
            "kind": kind,
            "raw": line,
            "rawFields": line->String.split("|")->Array.slice(~start=0, ~end=-1),
          },
          "kind": "event",
        },
      ),
  )
  examples(
    "retains one diagnostic field with the original separators",
    [
      ("249", "Settings", "ParserInfo", "Selected Process ID: 0, Dump All Network Data: False"),
      ("250", "Process", "ProcessInfo", "Detected Process ID: 10776, Client Mode: FFXIV_64"),
      ("251", "Debug", "Debug", "Network trace"),
      ("253", "Version", "Version", "FFXIV_ACT_Plugin Version: 3.0.3.3 (50BCD605C50A749F)"),
      ("254", "Error", "Error", "Packet decode error"),
    ],
    ((lineType, label, kind, message)) => {
      let code =
        lineType->Int.fromString->Option.getOrThrow->Int.toString(~radix=16)->String.toUpperCase
      check(
        network(lineType ++ "|TIME|" ++ message ++ "|detail"),
        {
          "event": {"fields": {"text": message ++ "|detail"}, "kind": kind},
          "kind": "event",
        },
      )
      check(
        "[12:00:00.000] " ++ label ++ " " ++ code ++ ":" ++ message ++ ":detail",
        {
          "event": {"fields": {"text": message ++ ":detail"}, "kind": kind},
          "kind": "event",
        },
      )
    },
  )
  Vitest.verify("retains opaque NetworkWorld payload and unnamed fields", () => {
    let line = network("32|TIME|opaque||data")
    check(
      line,
      {
        "event": {"kind": "NetworkWorld", "rawFields": ["32", time, "opaque", "", "data"]},
        "kind": "event",
      },
    )
    switch Protocol.parse(line) {
    | Event({event}) => equal(event.fields, {"timestamp": time, "type": "32"})
    | _ => JsError.throwWithMessage("Expected opaque protocol evidence")
    }
    check(
      "[12:00:00.000] World 20:opaque::data",
      {"event": {"kind": "NetworkWorld", "lineType": "32"}, "kind": "event"},
    )
  })
  Vitest.verify("preserves packet word order and excludes the separator", () => {
    check(
      network("252|TIME|11223344|AABBCCDD|"),
      {
        "event": {
          "kind": "PacketDump",
          "rawFields": ["252", time, "11223344", "AABBCCDD", ""],
          "repeating": [["11223344"], ["AABBCCDD"]],
        },
        "kind": "event",
      },
    )
    check(network("252|TIME|"), {"event": {"repeating": []}, "kind": "event"})
    check(
      "[12:00:00.000] PacketDump FC:11223344:",
      {"event": {"repeating": [["11223344"]]}, "kind": "event"},
    )
    rejected(network("252|TIME|11223344"))
    rejected(network("252|TIME|112233|"))
  })
  Vitest.verify("preserves ordered memory changes including duplicate and unknown keys", () => {
    check(
      network(
        "261|TIME|Change|40000001|Name|Boss: Phase 2|WeaponId|03|WeaponId|04|FutureField|opaque",
      ),
      {
        "event": {
          "fields": {"change": "Change", "id": "40000001"},
          "repeating": [
            ("Name", "Boss: Phase 2"),
            ("WeaponId", "03"),
            ("WeaponId", "04"),
            ("FutureField", "opaque"),
          ],
        },
        "kind": "event",
      },
    )
    check(network("261|TIME|Remove|40000001"), {"event": {"repeating": []}, "kind": "event"})
    rejected(network("261|TIME|Change|40000001|Name"))
  })
  Vitest.verify("distinguishes missing, blank and unnamed fields", () => {
    let marker = "[12:00:00.000] TargetIcon 1B:10000001:Player:unknownA:unknownB:00A9"
    check(
      marker,
      {
        "event": {
          "fields": {"id": "00A9"},
          "rawFields": [
            "1B",
            "[12:00:00.000]",
            "10000001",
            "Player",
            "unknownA",
            "unknownB",
            "00A9",
          ],
        },
        "kind": "event",
      },
    )
    switch Protocol.parse(marker) {
    | Event({event}) => event.fields->Vitest.expect->negated->hasProperty("data0")
    | _ => JsError.throwWithMessage("Expected a short protocol record")
    }
    check(marker ++ ":", {"event": {"fields": {"data0": ""}}, "kind": "event"})
  })
  Vitest.verify("retains the original distinct action definitions", () => {
    let example =
      numbered
      ->Array.find(entry => entry.name == "Ability" && display(entry.line))
      ->Option.getOrThrow
    check(
      example.line->String.replace("ActionEffect 15:", "AOEActionEffect 16:"),
      {
        "event": {"fields": {"type": "16"}, "kind": "NetworkAOEAbility", "lineType": "22"},
        "kind": "event",
      },
    )
  })
  examples(
    "rejects truncated or inconsistent known fields",
    ["257|TIME|00000001|00020001", "261|TIME|Change", "11|TIME|2|10000001", "11|TIME|bad"],
    body => rejected(network(body)),
  )
  Vitest.verify("rejects malformed known envelopes and display name/code mismatches", () =>
    [
      "[12:00:00.000] 260 104",
      "[25:00:00.000] 260 104:1:0:1:0",
      "[12:00:00.000] 257 104:1:0:1:0",
      "260|bad|1|0|1|0|0123456789abcdef",
      "260|2026-11-03T12:00:00Z|1|0|1|0|bad",
    ]->Array.forEach(rejected)
  )
  Vitest.verify("accepts the hash-unavailable marker and rejects a missing checksum", () => {
    check(
      "253|" ++ time ++ "|version message|0",
      {
        "event": {"kind": "Version", "rawFields": ["253", time, "version message"]},
        "kind": "event",
      },
    )
    rejected("253|" ++ time ++ "|version message|")
  })
}
