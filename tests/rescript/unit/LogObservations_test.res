open LogTest

module Combatants = {
  examples(
    "distinguishes missing combatant resources and coordinates from zero",
    [
      "03|2026-11-03T12:00:00+09:00|40000001|Actor|||||||||||0||||||0|0123456789abcdef",
      "[12:00:00.000] AddCombatant 03:40000001:Actor:::::::::::0::::::0",
    ],
    line =>
      matches(
        line,
        {
          "event": {"currentHp": "", "heading": 0, "kind": "AddedCombatant", "mp": 0, "x": ""},
          "kind": "event",
        },
      ),
  )

  examples(
    "retains the order, empty values and repeated keys of combatant changes",
    [
      "261|2026-11-03T12:00:00+09:00|Change|40000001|Name||FutureField|01|Name|New|0123456789abcdef",
      "[12:00:00.000] 261 105:Change:40000001:Name::FutureField:01:Name:New",
    ],
    line =>
      matches(
        line,
        {
          "event": {"entries": [("Name", ""), ("FutureField", "01"), ("Name", "New")]},
          "kind": "event",
        },
      ),
  )
}

module Schema = {
  @module("zod") @scope(("z", "coerce"))
  external coerce: unit => ZodSchema.t<float> = "number"
  type example = {kind: string, count: float}
  let schema: ZodSchema.t<example> = ZodSchema.strict({
    "kind": ZodSchema.literal("example"),
    "count": coerce()->ZodSchema.integral,
  })
  let normalize = candidate => LogCodecFields.normalizeObservation(schema, candidate)

  Vitest.verify("distinguishes an unhandled family from a malformed observation", () => {
    let invalidCount = {"kind": "example", "count": "invalid"}
    let extraField = {"kind": "example", "count": 1, "unexpected": true}
    equal(normalize(None), None)
    equal(normalize(Some(raw(Null.null))), Some(LogCodecFields.Malformed({})))
    equal(normalize(Some(raw(invalidCount))), Some(LogCodecFields.Malformed({})))
    equal(normalize(Some(raw(extraField))), Some(LogCodecFields.Malformed({})))
  })

  Vitest.verify("keeps schema transformations and freezes the accepted event", () => {
    let candidate = {"kind": "example", "count": "2"}
    let result = normalize(Some(raw(candidate)))
    equal(result, Some(LogCodecFields.Accepted({event: {kind: "example", count: 2.0}})))
    let immutable = switch result {
    | Some(Accepted({event})) => frozen(event)
    | _ => false
    }
    equal(immutable, true)
  })
}

module StatusSnapshot = {
  examples(
    "represents an empty status list as an empty array",
    [
      "42|2026-11-03T12:00:00+09:00|10000001|Player|0123456789abcdef",
      "[12:00:00.000] StatusList3 2A:10000001:Player",
    ],
    line => matches(line, {"event": {"kind": "StatusList3", "statusWords": []}, "kind": "event"}),
  )

  examples(
    "retains signed duration bits and a trailing empty word",
    [
      "42|2026-11-03T12:00:00+09:00|10000001|Player|30499|C1700000|10015678||0123456789abcdef",
      "[12:00:00.000] StatusList3 2A:10000001:Player:30499:C1700000:10015678:",
    ],
    line =>
      switch event(line) {
      | StatusList3({statusWords}) =>
        equal(statusWords, ["30499", "C1700000", "10015678", ""])
        equal(frozen(statusWords), true)
      | _ => JsError.throwWithMessage("Missing status list observation")
      },
  )
}

module StatusEffect = {
  let checksum = "0123456789abcdef"
  let timestamp = "2026-11-03T12:00:01+09:00"
  let gain =
    "26|" ++
    timestamp ++
    "|D71|Effect: Variant|12.50|40000001||10000001|Player|0A|50000|60000|" ++
    checksum
  let loss =
    "30|" ++
    timestamp ++
    "|D71|Effect: Variant|opaque|40000001||10000001|Player|0A|0|0||" ++
    checksum
  let displayGain = "[12:00:01.000] StatusAdd 1A:D71:Effect: Variant:12.50:40000001::10000001:Player:0A:50000:60000"
  let displayLoss = "[12:00:01.000] StatusRemove 1E:D71:Effect: Variant:opaque:40000001::10000001:Player:0A:0:0:"

  examples("preserves every defined gain field in either wire form", [gain, displayGain], line => {
    matches(
      line,
      {
        "event": {
          "count": "0A",
          "durationMs": 12500,
          "effect": "Effect: Variant",
          "effectId": "D71",
          "kind": "GainsEffect",
          "source": "",
          "sourceId": "40000001",
          "sourceMaxHp": 60000,
          "target": "Player",
          "targetId": "10000001",
          "targetMaxHp": 50000,
        },
        "kind": "event",
      },
    )
    let parsed = event(line)
    equal(ZodSchema.parse(LogEventCodecs.schema, parsed), parsed)
  })

  examples("omits duration and HP fields from removal", [loss, displayLoss], line => {
    matches(
      line,
      {
        "event": {
          "count": "0A",
          "effect": "Effect: Variant",
          "effectId": "D71",
          "kind": "LosesEffect",
        },
        "kind": "event",
      },
    )
    let result = event(line)
    result->Vitest.expect->negated->hasProperty("durationMs")
    result->Vitest.expect->negated->hasProperty("sourceMaxHp")
  })

  examples(
    "accepts blank source HP in the pinned StatusAdd example",
    [
      "26|2020-04-24T10:00:03.1370000-08:00|8D1|Lightsteeped|39.95|E0000000||10FF0001|Tini Poutini|01|103650|||ba7a8b1ffce9f0f57974de250e9da307",
      "[10:00:03.137] StatusAdd 1A:8D1:Lightsteeped:39.95:E0000000::10FF0001:Tini Poutini:01:103650::",
    ],
    line => {
      matches(
        line,
        {
          "event": {"kind": "GainsEffect", "sourceMaxHp": Null.null, "targetMaxHp": 103650},
          "kind": "event",
        },
      )
      // A failed combatant lookup leaves HP blank even with a known source ID.
      matches(
        line->String.replace("E0000000", "40000001"),
        {
          "event": {"kind": "GainsEffect", "sourceId": "40000001", "sourceMaxHp": Null.null},
          "kind": "event",
        },
      )
    },
  )

  Vitest.verify("preserves an explicitly reported zero source HP", () =>
    matches(gain->String.replace("|60000|", "|0|"), {"event": {"sourceMaxHp": 0}})
  )
  Vitest.verify("preserves source timestamps and permits zero effect duration", () => {
    matches(gain->String.replace("|12.50|", "|0|"), {"event": {"durationMs": 0, "time": timestamp}})
    matches(displayGain, {"event": {"time": "[12:00:01.000]"}})
  })
  examples(
    "rejects malformed status records",
    [
      gain->String.replace(checksum, "bad"),
      gain->String.replace(timestamp, "[12:00:01.000]"),
      gain->String.replace("|12.50|", "|-1|"),
      gain->String.replace("|12.50|", "|Infinity|"),
      gain->String.replace("|50000|", "||"),
      gain->String.replace("|50000|", "|unknown|"),
      gain->String.replace("|50000|", "|9007199254740992|"),
      gain->String.replace("|0A|", "|not-hex|"),
      displayGain->String.replace("[12:00:01.000]", "[25:00:01.000]"),
      "[12:00:01.000] StatusAdd 1A:truncated",
      "[12:00:01.000] StatusRemove 1E:truncated",
      "26|" ++ timestamp ++ "|D71|Effect|" ++ checksum,
      "30|" ++ timestamp ++ "|D71|Effect|" ++ checksum,
    ],
    invalid,
  )
  Vitest.verify("ignores status-looking text outside the record prefix", () =>
    equal(parse("[12:00:01.000] Unrelated: " ++ displayGain), Events.Ignored({}))
  )
}
