module Hunt = HuntFixture
module Input = CombatInputFixture
let equal = LogTest.equal
let matches = (actual, expected) => actual->Vitest.expect->Vitest.matches(expected)
external raw: 'value => unknown = "%identity"
@get external cards: RuleTask.state => dict<unknown> = "cards"
@module("vite-plus/test")
external asyncTest: (string, Vitest.options, unit => promise<unit>) => unit = "it"

let boss: Input.actor = {id: "40000001", name: "Mica the Magical Mu"}
let log = (sequence, time, line) => raw(Hunt.log(sequence, time, line))
let cast = (sequence, time, ability) => log(sequence, time, Input.cast(ability, boss, None, None))
let action = (sequence, time, ability) => log(sequence, time, Input.action(ability, boss, None))
let run = Hunt.run("dt-fate-mica", _)
let positions = [(777, 583), (791, 583), (805, 583), (805, 603), (791, 603), (777, 603)]
let hex = number => number->Int.toFloat->LogTest.Check.hex->String.toUpperCase
let card = (sequence, number, x, y, ~change="Add", ()) => {
  let npc = hex(0x43EE + number - 1)
  let actor = hex(0x40000010 + sequence)
  let time = Int.toFloat(sequence)
  log(time, time, `261 105:${change}:${actor}:BNpcID:${npc}:PosX:${x}:PosY:${y}`)
}
let board = (~reverse=false, ~change="Add", ()) =>
  positions->Array.mapWithIndex(((x, y), index) => {
    let rank = reverse ? 6 - index : index + 1
    card(index + 2, rank, Int.toString(x), Int.toString(y), ~change, ())
  })
let frame = (result: Hunt.result, index) => result.frames[index]->Option.getOrThrow
let warning = (key, dueMs, durationMs) =>
  {
    "messageKey": key,
    "speechKey": key,
    "dueMs": dueMs,
    "durationMs": durationMs,
  }

Vitest.verify("discards Mica's previous board when Deal starts again", () => {
  let result = run(
    board()->Array.concat([
      cast(8.0, 100.0, "970A"),
      cast(9.0, 200.0, "9709"),
      cast(10.0, 300.0, "970A"),
    ]),
  )
  equal(result.current.alerts, [])
  matches(result.current.sharedState, {"cards": Dict.make(), "draw": MicaEncounter.Finished})
})

Vitest.verify("accepts a complete Mica card observation supplied as a Change record", () => {
  let result = run(board(~change="Change", ())->Array.concat([cast(8.0, 100.0, "970A")]))
  matches(result.current.alerts, [{"messageKey": "start_NW"}])
})

Vitest.verify(
  "moves an observed card without retaining its old slot or rejecting its replacement",
  () => {
    let remaining = board()->Array.filterWithIndex((_, index) => index != 3)
    let result = run(
      remaining->Array.concat([
        log(8.0, 8.0, "261 105:Change:40000012:BNpcID:43EE:PosX:805:PosY:603"),
        card(9, 4, "777", "583", ()),
        cast(10.0, 100.0, "970A"),
      ]),
    )
    let state = frame(result, 6).sharedState
    matches(state, {"cards": {"SE": {"id": "40000012", "number": 1}}, "conflicting": false})
    equal(cards(state->Option.getOrThrow)->Dict.get("NW"), None)
    matches(
      result.current.alerts,
      [
        raw({"messageKey": "start_SE", "dueMs": 100, "durationMs": 21000}),
        raw({"messageKey": "three970A", "dueMs": 100}),
      ],
    )
  },
)

asyncTest(
  "uses Mica's six source-positioned cards before seeing the boss and retains the later two-card order",
  {timeout: 5000},
  async () => {
    let result = run(
      board()->Array.concat([
        cast(8.0, 100.0, "970A"),
        cast(9.0, 200.0, "9711"),
        action(10.0, 300.0, "9716"),
      ]),
    )
    let i18n = await ContentRuntime.createI18n("en", result.registration.catalogs)
    matches(frame(result, 7).alerts, [warning("start_NW", 100, 21000)])
    matches(frame(result, 8).alerts, [warning("two_NW_N", 200, 12000)])
    matches(result.current.alerts, [warning("N", 300, 7000)])
    equal(result.current.rootActorId, Some("40000001"))
    matches(
      ContentRuntime.translate(i18n, "two_NW_N", Some({language: "ko"})),
      {"text": "북서 → 북쪽"},
    )
  },
)

[
  ("970A", "SE", "SW", "N"),
  ("970B", "N", "SE", "SW"),
  ("970C", "NW", "NE", "S"),
  ("970D", "NE", "S", "NW"),
  ("970E", "SW", "N", "SE"),
  ("970F", "S", "NW", "NE"),
]->Array.forEach(((ability, first, second, third)) => {
  Vitest.verify(
    `preserves three-card route ${ability} and speaks only the initial instruction`,
    () => {
      let cards = board(~reverse=true, ())
      ["21", "22"]->Array.forEach(
        kind => {
          let trick = () =>
            Input.action("9716", boss, None)->String.replaceRegExp(/^21\|/, kind ++ "|")
          let result = run(
            cards->Array.concat([
              cast(8.0, 100.0, ability),
              log(9.0, 200.0, trick()),
              log(10.0, 300.0, trick()),
              log(11.0, 400.0, trick()),
            ]),
          )
          let firstAlerts = frame(result, 7).alerts
          matches(
            firstAlerts,
            [
              raw({"messageKey": "start_" ++ first, "durationMs": 21000}),
              raw({"messageKey": "three" ++ ability, "severity": "info", "durationMs": 21000}),
            ],
          )
          equal(firstAlerts->Array.map(alert => alert.speechKey), [Some("start_" ++ first), None])
          matches(frame(result, 8).alerts, [warning(second, 200, 7000)])
          matches(frame(result, 9).alerts, [warning(third, 300, 7000)])
          equal(result.current.alerts, [])
        },
      )
    },
  )
})

["missing", "conflicting", "empty-coordinate"]->Array.forEach(problem => {
  Vitest.verify(`refuses Mica card coverage that is ${problem}`, () => {
    let entries = switch problem {
    | "missing" => board()->Array.slice(~start=0, ~end=5)->Array.concat([cast(7.0, 100.0, "970A")])
    | "conflicting" =>
      board()->Array.concat([card(8, 2, "777", "583", ()), cast(9.0, 100.0, "970A")])
    | _ =>
      [card(2, 1, "", "583", ())]
      ->Array.concat(board()->Array.slice(~start=1))
      ->Array.concat([cast(8.0, 100.0, "970A")])
    }
    let result = run(entries)
    equal(result.current.alerts, [])
    matches(result.current.ruleTrace, [{"reason": "insufficientEvidence"}])
  })
})

Vitest.verify(
  "reports an ambiguous Mica card when a memory record repeats its NPC ID field",
  () => {
    let result = run([
      log(2.0, 2.0, "261 105:Add:40000012:BNpcID:43EE:BNpcID:43EF:PosX:777:PosY:583"),
    ])
    equal(result.current.alerts, [])
    matches(result.current.ruleTrace, [{"reason": "insufficientEvidence"}])
  },
)

Vitest.verify("advances Card Trick once per execution even across multiple targets", () => {
  let hit = index =>
    Input.action("9716", boss, Some({actionSequence: "A012", targetIndex: index, targetCount: 3.0}))
  let result = run(
    board(~reverse=true, ())->Array.concat([
      cast(8.0, 100.0, "970A"),
      log(9.0, 200.0, hit(1.0)),
      log(10.0, 201.0, hit(2.0)),
      action(11.0, 300.0, "9716"),
    ]),
  )
  matches(frame(result, 8).alerts, [warning("SW", 200, 7000)])
  equal(frame(result, 9).alerts, [])
  matches(result.current.alerts, [warning("N", 300, 7000)])
})

Vitest.verify("ignores an extra second draw after the two-card route is complete", () => {
  let result = run(
    board()->Array.concat([
      cast(8.0, 100.0, "970A"),
      cast(9.0, 200.0, "9711"),
      cast(10.0, 201.0, "9712"),
      action(11.0, 300.0, "9716"),
      action(12.0, 400.0, "9716"),
    ]),
  )
  matches(frame(result, 10).alerts, [warning("N", 300, 7000)])
  equal(result.current.alerts, [])
})
