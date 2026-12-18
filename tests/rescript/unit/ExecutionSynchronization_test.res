module Input = CombatInputFixture
let equal = LogTest.equal
external timeline: SessionTimelineCues.frame => TimelineState.frame = "%identity"
let verify = (name, check) => Vitest.verify("execution synchronization " ++ name, check)
let time = "2026-11-02T12:00:00.000+09:00"
let execution = (id, ~index=0, ~actorId="40000001", ()) =>
  ["22", time, actorId, "Boss", id, "Action", "10000001", "Player"]
  ->Array.concat(Array.fromInitializer(~length=36, _ => "0"))
  ->Array.concat([
    "ABCD",
    Int.toString(index),
    "2",
    "00",
    "",
    "01",
    id,
    id,
    "0.600",
    "8D5A",
    "0123456789abcdef",
  ])
  ->Array.join("|")
type cue = {beforeMs: float, entryId: string, messageKey: string}
type encounter = {timeline: string, zoneId: string, timelineTriggers?: array<cue>}
let definition = (~additional="", ()): encounter => {
  zoneId: "123",
  timeline: `timeline 2 "Execution anchor" {
      start "Ability" id="AAAA"
      phase main { step main {
        enter "Ability" id="AAAA" resume-at=1
        event anchor 10 name="Anchor" visible=#false {
          sync 10 "Ability" id="BBBB" sourceId="40000001" before=1 after=2
        }
        event later 20 name="Later"
        ${additional}
      } }
  }`,
}
let origin = (state: SessionFrame.t) =>
  state.structured
  ->Option.flatMap(structured =>
    timeline(structured.frame).clocks->Array.find(clock => clock.id != "fight")
  )
  ->Option.map(clock => clock.originMs)
let opening = () => [
  Replay.raw(Input.zone(1.0, 0.0, "123")),
  Replay.raw(Input.log(2.0, 1000.0, execution("AAAA", ()))),
]
let run = (encounter, inputs) => Replay.run(Replay.raw(encounter), Replay.raw(inputs), None)
let start = (~encounter=definition(), ()) => run(encounter, opening()).current
let step = (state, sequence, elapsedMs, line) =>
  CombatSession.step(state, Replay.raw(Input.log(sequence, elapsedMs, line)))

verify("keeps execution history independent across replay branches", () => {
  let base = start()
  let first = step(base, 3.0, 9000.0, execution("BBBB", ()))
  let second = step(base, 3.0, 9500.0, execution("BBBB", ()))
  equal(origin(first), Some(-1000.0))
  equal(origin(second), Some(-500.0))
  equal(origin(step(first, 4.0, 9600.0, execution("BBBB", ~index=1, ()))), Some(-1000.0))
})

[(8900, 0.0), (9000, -1000.0), (11999, 1999.0), (12000, 0.0), (12100, 0.0)]->Array.forEach(((
  elapsedMs,
  expected,
)) =>
  verify(
    "applies precise half-open asymmetric windows at " ++ Int.toString(elapsedMs) ++ "ms",
    () => {
      let updated = step(start(), 3.0, Int.toFloat(elapsedMs), execution("BBBB", ()))
      equal(origin(updated), Some(expected))
    },
  )
)

verify("does not sync when a later target row crosses the opening edge of the window", () => {
  let boss: Input.actor = {id: "40000001", name: "Boss"}
  let first = Input.action("BBBB", boss, Some({actionSequence: "A1"}))
  let sibling = Input.action(
    "BBBB",
    boss,
    Some({
      actionSequence: "000000a1",
      targetIndex: 1.0,
      targetCount: 2.0,
    }),
  )
  let next = Input.action(
    "BBBB",
    boss,
    Some({actionSequence: "A2", targetIndex: 1.0, targetCount: 2.0}),
  )
  let result = run(
    definition(),
    opening()->Array.concat([
      Replay.raw(Input.log(3.0, 8999.0, first)),
      Replay.raw(Input.log(4.0, 9000.0, sibling)),
      Replay.raw(Input.log(5.0, 9001.0, next)),
    ]),
  )
  equal(
    result.frames->Array.slice(~start=-3)->Array.map(origin),
    [Some(0.0), Some(0.0), Some(-999.0)],
  )
})

verify(
  "uses the first received target from the matched source and selects the earliest-ending anchor",
  () => {
    let laterTarget = step(start(), 3.0, 9000.0, execution("BBBB", ~index=1, ()))
    let otherActor = step(start(), 3.0, 9000.0, execution("BBBB", ~actorId="40000002", ()))
    let ambiguous = start(
      ~encounter=definition(
        ~additional=`event "other" 11 name="Other anchor" visible=#false {
    sync 11 "Ability" id="BBBB" before=2 after=2
}
`,
        (),
      ),
      (),
    )
    equal(origin(laterTarget), Some(-1000.0))
    let remainingTarget = step(laterTarget, 4.0, 9500.0, execution("BBBB", ()))
    equal(origin(remainingTarget), Some(-1000.0))
    equal(origin(otherActor), Some(0.0))
    let corrected = step(ambiguous, 3.0, 9000.0, execution("BBBB", ()))
    equal(origin(corrected), Some(-1000.0))
    equal(origin(ambiguous), Some(0.0))
  },
)

verify("rearms timeline alerts when an execution restarts their sequence", () => {
  let encounter = {
    ...definition(
      ~additional=`reaction "repeat" {
      on "Ability" id="CCCC"
      on "Ability" id="BBBB"
      event "repeat" 1 name="Repeat"
    }`,
      (),
    ),
    timelineTriggers: [
      {beforeMs: 0.0, entryId: "main/main/reaction/repeat/repeat", messageKey: "repeat"},
    ],
  }
  let result = run(
    encounter,
    opening()->Array.concat([
      Replay.raw(Input.log(3.0, 2000.0, execution("CCCC", ()))),
      Replay.raw(Input.tick(4.0, 3000.0)),
      Replay.raw(Input.log(5.0, 10000.0, execution("BBBB", ()))),
      Replay.raw(Input.tick(6.0, 11000.0)),
    ]),
  )
  equal(
    result.frames->Array.map(state =>
      state.alerts->Array.map(alert => alert.SessionFrame.messageKey)
    ),
    [[], [], [], ["repeat"], [], ["repeat"]],
  )
})
