module F = LightHeavyweightFixture
module Raid = WickedThunderSavageFixture
open F

type hit = (int, int, int, int)
let verify = (title, run) => check(Raid.raid, title, run)
let ordinary: array<hit> = [(1, 2, 0, 1), (2, 3, 0, 1), (3, 4, 0, 1), (4, 5, 0, 1)]
let collateral: array<hit> = [(1, 2, 0, 1), (2, 3, 0, 1), (3, 4, 0, 2), (3, 6, 1, 2), (4, 5, 0, 1)]
let incomplete = collateral->Array.filterWithIndex((_, index) => index != 3)
let packet = (actionSequence, (helper, target, index, count): hit) => {
  let helperId = "4000001" ++ Int.toString(helper)
  let targetId = "1000000" ++ Int.toString(target)
  let name = target == 1 ? "Player" : "Other " ++ Int.toString(target)
  Input.action(
    "98CE",
    actor(helperId, "Wicked Thunder"),
    Some({
      target: actor(targetId, name),
      actionSequence,
      targetIndex: Int.toFloat(index),
      targetCount: Int.toFloat(count),
    }),
  )
}
let conduction = packet("00000001", _)
let deliver = hits => Raid.report(hits->Array.map(hit => line(100.0, conduction(hit))), ())
[
  ("four complete attacks", ordinary, Some("fieldFront")),
  ("five victims in four attacks", collateral, Some("fieldFront")),
  ("missing collateral victim despite four observed victims", incomplete, None),
  (
    "duplicate target index cannot complete a packet",
    incomplete->Array.concat([(3, 4, 0, 2)]),
    None,
  ),
  ("repeated identical victim", ordinary->Array.concat([(1, 2, 0, 1)]), Some("fieldFront")),
  ("conflicting victims at one index", ordinary->Array.concat([(1, 6, 0, 1)]), None),
  (
    "personal hit despite missing indices",
    incomplete->Array.concat([(3, 1, 0, 2)]),
    Some("fieldBehind"),
  ),
  ("missing helper", ordinary->Array.slice(~start=0, ~end=3), None),
  ("personal hit in an incomplete set", [(1, 1, 0, 2)], Some("fieldBehind")),
  ("conflicting packet target counts", ordinary->Array.concat([(1, 2, 0, 2)]), None),
  ("target index outside the packet", ordinary->Array.concat([(1, 2, 1, 1)]), None),
]->Array.forEach(((name, hits, key)) =>
  verify("handles " ++ name ++ " at the original collection deadline", () => {
    let run = deliver(hits)
    equal(run.tick(299.0).alerts, [])
    let resolved = run.tick(300.0)
    let alert =
      key->Option.mapOr(
        [],
        key => [{"messageKey": key, "dueMs": 300, "durationMs": 3000, "severity": "alert"}],
      )
    partial(resolved.alerts, alert)
    partial(run.session.sharedState, {"conduction": Null.null})
    equal(run.failures, [])
  })
)
verify("does not combine packets across a wipe", () => {
  let run = deliver(ordinary->Array.slice(~start=0, ~end=3))
  run.log(150.0, "Director 21:80034E6C:4000000F:4D0:00:00:00")->ignore
  run.log(200.0, conduction((4, 5, 0, 1)))->ignore
  equal(run.tick(400.0).alerts, [])
})

verify("ignores late conduction victims between waves and inside the following wave", () => {
  let run = deliver(incomplete)
  equal(run.tick(300.0).alerts, [])
  let late = conduction((3, 1, 1, 2))
  run.log(400.0, late)->ignore
  ordinary->Array.forEach(hit => run.log(2000.0, packet("00000002", hit))->ignore)
  run.log(2050.0, late)->ignore
  partial(run.tick(2200.0).alerts, [{"messageKey": "fieldFront"}])
  run.log(4000.0, late)->ignore
  equal(run.tick(4200.0).alerts, [])
})
