open LogTest

@send external closeTo: (Vitest.matcher, float, int) => unit = "toBeCloseTo"

let expectExact = (line, expected) => parse(line)->Vitest.expect->strictlyEqual(expected)

Vitest.verify("extracts display zone and cast events with their local timestamps", () => {
  expectExact(
    "[14:13:17.993] Territory 01:326:Kugane Ohashi",
    Events.Event({
      event: Zone({name: "Kugane Ohashi", time: "[14:13:17.993]", zoneId: "326"}),
    }),
  )
  expectExact(
    "[12:47:23.174] StartsCasting 14:40024FC4:The Manipulator:F63:Carnage:40024FC4:The Manipulator:4.70:-0.01531982:-13.86256:10.59466:-4.792213E-05",
    Events.Event({
      event: StartsUsing({
        ability: "Carnage",
        abilityId: "F63",
        castTimeMs: 4700.0,
        x: Observed(-0.01531982),
        y: Observed(-13.86256),
        z: Observed(10.59466),
        heading: Observed(-4.792213e-5),
        source: "The Manipulator",
        sourceId: "40024FC4",
        target: "The Manipulator",
        targetId: "40024FC4",
        time: "[12:47:23.174]",
      }),
    }),
  )
})
Vitest.verify("preserves colon-bearing ability names and empty target names", () => {
  let line = "[12:48:36.131] StartsCasting 14:40024FCE:Boss:13D0:Fire: Ice:E0000000::2.70:8:-17:10:0"
  switch event(line) {
  | StartsUsing({ability, target}) =>
    equal(ability, "Fire: Ice")
    equal(target, "")
  | _ => JsError.throwWithMessage("Expected cast event")
  }
})
examples(
  "preserves blank cast coordinates and rejects non-finite values",
  ["", "NaN", "Infinity", "1e999"],
  x => {
    let line =
      "[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Cast:E0000000::1.0:" ++ x ++ ":0:0:0"
    if x == "" {
      matches(line, {"kind": "event", "event": {"x": "", "y": 0, "z": 0, "heading": 0}})
    } else {
      matches(line, {"kind": "invalid"})
    }
  },
)
Vitest.verify("preserves colons in territory names", () =>
  expectExact(
    "[14:13:17.993] Territory 01:326:The Minstrel's Ballad: Example",
    Events.Event({
      event: Zone({name: "The Minstrel's Ballad: Example", time: "[14:13:17.993]", zoneId: "326"}),
    }),
  )
)
Vitest.verify("rejects malformed supported display records", () => {
  [
    "[12:00:00.000] ChatLog 00:hello",
    "[12:00:00.000] ChatLog 00: StartsCasting 14:missing",
    "[25:00:00.000] Territory 01:326:Kugane",
    "[12:00:00.000] StartsCasting 14:missing",
    "[12:00:00.000] StartsCasting 14:A:Boss:B:Attack:C::Infinity:0:0:0:0",
  ]->Array.forEach(line => expectExact(line, Events.Invalid({})))
})

type durationCases = {kind: string, lines: string => array<string>}
let cast = seconds => [
  "20|2026-10-30T12:00:01+09:00|40000001|Boss|ABCD|Attack|E0000000||" ++
  seconds ++ "|0|0|0|0|0123456789abcdef",
  "[12:00:01.000] StartsCasting 14:40000001:Boss:ABCD:Attack:E0000000::" ++ seconds ++ ":0:0:0:0",
]
let status = seconds => [
  "26|2026-10-30T12:00:01+09:00|D71|Effect|" ++
  seconds ++ "|40000001|Boss|10000001|Player|00|50000|60000|0123456789abcdef",
  "[12:00:01.000] StatusAdd 1A:D71:Effect:" ++
  seconds ++ ":40000001:Boss:10000001:Player:00:50000:60000",
]
let verifyDuration = (kind, milliseconds, line) => {
  let result = parse(line)
  let (name, duration) = switch result {
  | Event({event: StartsUsing({castTimeMs})}) => ("StartsUsing", castTimeMs)
  | Event({event: GainsEffect({durationMs})}) => ("GainsEffect", durationMs)
  | _ => JsError.throwWithMessage("Expected cast or status duration")
  }
  equal(name, kind)
  duration->Vitest.expect->closeTo(milliseconds, 7)
  result->Vitest.expect->negated->hasProperty("event.castSeconds")
}

let cases: array<durationCases> = [
  {kind: "StartsUsing", lines: cast},
  {kind: "GainsEffect", lines: status},
]
cases->Array.forEach(({kind, lines}) =>
  Vitest.verify("normalizes generated " ++ kind ++ " durations in both wire forms", () => {
    let generated = Check.twoArguments(
      Check.integer({"min": 0.0, "max": 36000000.0}),
      Check.integer({"min": 0.0, "max": 3.0}),
      (tenths, trailingZeros) => {
        let milliseconds = tenths /. 10.0
        let tenths = Float.toInt(tenths)
        let whole = Int.toString(tenths / 10000)
        let fraction = mod(tenths, 10000)
        let seconds =
          fraction == 0
            ? whole
            : whole ++
              "." ++
              Int.toString(fraction)->String.padStart(4, "0") ++
              "0"->String.repeat(Float.toInt(trailingZeros))
        lines(seconds)->Array.forEach(verifyDuration(kind, milliseconds, _))
      },
    )
    Check.verify(
      generated,
      {"numRuns": 100, "examples": [(0, 0), (1250, 0), (30010, 0), (10010, 3), (1, 0)]},
    )
  })
)
Vitest.verify("rejects finite cast seconds that overflow after conversion", () =>
  cast("1" ++ "0"->String.repeat(307))->Array.forEach(invalid)
)
Vitest.verify("extracts numbered zone and cast events with the original timestamps", () => {
  expectExact(
    "01|2026-10-30T12:00:00.1234567+09:00|326|Example|0123456789abcdef",
    Events.Event({
      event: Zone({name: "Example", time: "2026-10-30T12:00:00.1234567+09:00", zoneId: "326"}),
    }),
  )
  expectExact(
    "20|2026-10-30T12:00:01.1234567+09:00|40000001|Boss|ABCD|Attack|E0000000||1.50|0|0|0|0|0123456789abcdef",
    Events.Event({
      event: StartsUsing({
        ability: "Attack",
        abilityId: "ABCD",
        castTimeMs: 1500.0,
        x: Observed(0.0),
        y: Observed(0.0),
        z: Observed(0.0),
        heading: Observed(0.0),
        source: "Boss",
        sourceId: "40000001",
        target: "",
        targetId: "E0000000",
        time: "2026-10-30T12:00:01.1234567+09:00",
      }),
    }),
  )
})
Vitest.verify("rejects malformed known network rows and ignores unrelated types", () => {
  [
    "01|invalid|326|Example|0123456789abcdef",
    "20|2026-10-30T12:00:01.0000000+09:00|missing",
    "20|2026-10-30T12:00:01.0000000+09:00|40000001|Boss|ABCD|Attack|E0000000||Infinity|0|0|0|0|0123456789abcdef",
    "21|anything",
  ]->Array.forEach(line => expectExact(line, Events.Invalid({})))
  switch parse(
    "01|2026-10-30T12:00:00.1234567+09:00|326|Example|0123456789abcdef0123456789abcdef",
  ) {
  | Event(_) => ()
  | _ => JsError.throwWithMessage("Expected a numbered record with a long checksum")
  }
  expectExact("99|anything", Events.Ignored({}))
})
