open EncounterScenario
module Observe = SessionObservation
let received = (frame, input) => Observe.receive(frame, Observe.prepare(Replay.raw(input)))
let hasExecution = (frame: SessionFrame.t) =>
  frame.actionObservation->Option.flatMap(item => item.execution)->Option.isSome

Vitest.verify(
  "observation keeps both targets and one logical execution on independent branches",
  () => {
    let base = SessionInitialize.create(Replay.raw(registration("dt-raid-r12s").encounter), None)
    let start = received(base, Input.zone(1., 0., "52F"))
    let (first, late) = Input.twoTargetRows("B4CC", {id: "40000001", name: "Lindwurm"}, "0201")
    let a = received(start, Input.log(2., 100., first))
    let b = received(a, Input.log(3., 101., late))
    partial(a.logEvent->Option.getOrThrow, {"targetId": "10000011"})
    partial(b.logEvent->Option.getOrThrow, {"targetId": "10000012"})
    equal((hasExecution(a), hasExecution(b)), (true, false))
    equal(hasExecution(received(start, Input.log(2., 100., first))), true)
    equal(start.actionExecutions->ActionExecutions.History.size, 0)
    equal(b.actionExecutions->ActionExecutions.History.size, 1)
    equal(b.logRuleTasks, [])
    equal(b.alerts, [])
  },
)

Vitest.verify("a prepared position reply is carried without changing the observed world", () => {
  let frame = SessionInitialize.create(Replay.raw({"zoneId": "123"}), None)
  let start = received(frame, Input.zone(1., 0., "123"))
  let reply: PositionQuery.reply = Positions({
    positions: [{actorId: "10000001", x: 1., y: 2., sampledAtMs: 5.}],
  })
  let input = Observe.prepare(
    Replay.raw({
      "kind": "positionQueryResult",
      "sequence": 2.,
      "elapsedMs": 5.,
      "requestId": "1:0",
      "result": reply,
    }),
  )
  equal(input.requestId, Some("1:0"))
  equal(input.result, Some(reply))
  let next = Observe.receive(start, input)
  equal(next.world === start.world, true)
  equal(next.logEvent, None)
})
