open EncounterTimelineScenario
module Fixture = DynamicInstructionFixture
@get external instruction: SessionFrame.alert => option<Instruction.scene> = "instruction"
external malformed: 'fixture => Fixture.visual = "%identity"

let zone = "[12:00:00.000] Territory 01:123:Example"
let cast = seconds =>
  `[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Test:40000001:Boss:${Driver.text(
      seconds,
    )}:0:0:0:0`
let log = (frame, sequence, atMs, line) =>
  CombatSession.step(
    frame,
    Replay.raw({"elapsedMs": atMs, "kind": "log", "line": line, "sequence": sequence}),
  )
let tick = (frame, sequence, atMs) =>
  CombatSession.step(frame, Replay.raw({"elapsedMs": atMs, "kind": "tick", "sequence": sequence}))
let enter = definition => log(CombatSession.create(Replay.raw(definition), None), 1.0, 0.0, zone)

Vitest.verify(
  "event-derived visual alerts select each diagram from its original cast and cancel delayed work on source loss",
  () => {
    let queued = enter(Fixture.dynamic)->log(2.0, 1.0, cast(3))
    let second = queued->log(3.0, 2.0, cast(5))
    let due = second->tick(4.0, 1002.0)
    equal(due.alerts->Array.map(alert => alert.SessionFrame.messageKey), ["moveLeft", "moveRight"])
    let left = at(due.alerts, 0)->instruction
    let right = at(due.alerts, 1)->instruction
    equal(left->Option.map(scene => scene.Instruction.reference), Some(Instruction.Screen({})))
    different(left, right)
    let lost = CombatSession.step(
      second,
      Replay.raw({"elapsedMs": 3.0, "kind": "sourceLost", "sequence": 4.0}),
    )
    equal(lost.logRuleTasks, [])
  },
)

Vitest.verify(
  "event-derived visual alerts fall back to the declared unknown text without guessing a diagram",
  () => {
    let due = enter(Fixture.dynamic)->log(2.0, 1.0, cast(7))->tick(3.0, 1001.0)
    equal(
      due.alerts,
      [
        {
          "scope": "encounter",
          "dueMs": 1001.0,
          "instruction": None,
          "messageKey": "directionUnknown",
        },
      ],
    )
  },
)

[(None, "notDeclared"), (Some({"kind": "invalid"}), "moveLeft")]->Array.forEach(((
  instruction,
  messageKey,
)) =>
  Vitest.verify(`event-derived visual alerts isolate invalid cast output ${messageKey}`, () => {
    let baseline = Fixture.dynamic
    let rule = at(baseline.encounterLogRules, 0)
    let invalidRule = {
      ...rule,
      id: "invalid-direction",
      postRun: _ => {alerts: [malformed({"instruction": instruction, "messageKey": messageKey})]},
    }
    let definition = {
      ...baseline,
      encounterLogRules: [invalidRule]->Array.concat(baseline.encounterLogRules),
    }
    let entered = enter(definition)
    let due = entered->log(2.0, 1.0, cast(3))->tick(3.0, 1001.0)
    equal(due.sequence, Some(3.0))
    equal(
      due.contentFailures,
      [{"hook": "logRule", "messageKey": "invalid-direction", "reason": "invalidResult"}],
    )
    partial(due.alerts, [{"messageKey": "moveLeft"}])
    equal(entered.logRuleTasks, [])
    equal(entered.sequence, Some(1.0))
  })
)
