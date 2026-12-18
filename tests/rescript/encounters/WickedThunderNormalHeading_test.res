module F = LightHeavyweightFixture
module Fixture = WickedThunderNormalFixture
open F

let verify = (title, run) => check(Fixture.raid, title, run)
let pi = CompassGeometry.pi
let pending = () => Fixture.run([line(100.0, Fixture.cleave("40000002", "left")), pause(600.0)])
let headingResult = (~heading=?, ~sampledAtMs=700.0, ()) =>
  Fixture.positionReply([Fixture.sample("40000002", sampledAtMs, heading)])
let reason = (current: SessionFrame.t, text) =>
  equal(current.ruleTrace->Array.some(trace => trace.reason == text), true)

[(0.0, "W"), (pi, "E"), (-.pi /. 2.0, "N")]->Array.forEach(((heading, direction)) =>
  verify(
    "recovers missing heading " ++ Float.toString(heading) ++ " and keeps the original expiry",
    () => {
      let run = pending()
      partial(
        run.session.positionRequests,
        [{"actorIds": ["40000002"], "maxAgeMs": 1000, "timeoutMs": 1000}],
      )
      let resolved = run.reply(700.0, run.request(None), headingResult(~heading, ()))
      partial(
        resolved.alerts,
        [{"messageKey": "sequence1", "durationMs": 7200, "values": {"dir1": direction}}],
      )
    },
  )
)
verify("uses an observed fresh heading without querying", () => {
  let run = Fixture.run([
    line(100.0, Fixture.cleave("40000002", "left")),
    line(200.0, Fixture.position("40000002", pi)),
    pause(600.0),
  ])
  equal(run.session.positionRequests, [])
  partial(run.session.alerts, [{"values": {"dir1": "E"}, "durationMs": 7300}])
})
verify("queries when the last observed heading is stale", () => {
  let run = Fixture.run([
    line(0.0, Fixture.position("40000002", pi)),
    line(31000.0, Fixture.cleave("40000002", "left")),
    pause(31500.0),
  ])
  partial(run.session.positionRequests, [{"actorIds": ["40000002"]}])
})
[true, false]->Array.forEach(includeHeading =>
  verify(
    "uses newer observed evidence when the query includes heading=" ++
    Bool.toString(includeHeading),
    () => {
      let run = pending()
      let request = run.request(None)
      run.log(650.0, Fixture.position("40000002", pi))->ignore
      let heading = includeHeading ? Some(0.0) : None
      run.reply(700.0, request, headingResult(~heading?, ~sampledAtMs=600.0, ()))->ignore
      partial(run.session.alerts, [{"values": {"dir1": "E"}}])
    },
  )
)
verify("does not manufacture a direction from a position-only reply", () => {
  let run = pending()
  let resolved = run.reply(700.0, run.request(None), headingResult())
  equal(resolved.alerts, [])
  reason(resolved, "insufficientEvidence")
})
["stale", "future", "unavailable", "timeout"]->Array.forEach(kind =>
  verify("does not use a " ++ kind ++ " heading reply", () => {
    let run = Fixture.run([line(2000.0, Fixture.cleave("40000002", "left")), pause(2500.0)])
    let (resolved, expected) = switch kind {
    | "timeout" => (run.tick(3501.0), "insufficientEvidence")
    | "unavailable" => (
        run.reply(2600.0, run.request(None), PositionQuery.UnavailableReply({})),
        "insufficientEvidence",
      )
    | _ =>
      let sampledAtMs = kind == "stale" ? 0.0 : 3000.0
      (run.reply(2600.0, run.request(None), headingResult(~heading=0.0, ~sampledAtMs, ())), "stale")
    }
    equal(resolved.alerts, [])
    reason(resolved, expected)
  })
)
verify("rejects a query result for an actor ID recycled while waiting", () => {
  let run = Fixture.run([
    line(0.0, "261 105:Add:40000002:Name:Clone"),
    line(100.0, Fixture.cleave("40000002", "left")),
    pause(600.0),
  ])
  let request = run.request(None)
  run.log(620.0, "261 105:Remove:40000002")->ignore
  run.log(630.0, "261 105:Add:40000002:Name:Other")->ignore
  run.reply(700.0, request, headingResult(~heading=0.0, ()))->ignore
  equal(run.session.alerts, [])
})
verify("rejects a late heading for a removed clone without an observed spawn", () => {
  let run = pending()
  let request = run.request(None)
  run.log(650.0, "261 105:Remove:40000002")->ignore
  equal(run.reply(700.0, request, headingResult(~heading=0.0, ())).alerts, [])
})
["wipe", "sourceLost"]->Array.forEach(kind =>
  verify("cancels a pending heading query on " ++ kind, () => {
    let run = pending()
    let request = run.request(None)
    if kind == "wipe" {
      run.log(650.0, "Director 21:80034E6C:4000000F:4CF:00:00:00")->ignore
    } else {
      run.next(Driver.wire({"kind": kind, "elapsedMs": 650}))->ignore
    }
    run.reply(700.0, request, headingResult(~heading=0.0, ()))->ignore
    equal(run.session.alerts, [])
  })
)
verify(
  "keeps a pending preview separate from later clones and queries only missing combo headings",
  () => {
    let run = Fixture.run([
      line(100.0, Fixture.action("92AD")),
      line(1000.0, Fixture.cast("92BC")),
      pause(2000.0),
      line(2100.0, Fixture.cleave("40000002", "left")),
      line(2200.0, Fixture.cleave("40000003", "right")),
      pause(2700.0),
    ])
    let preview = run.request(None)
    partial(run.session.positionRequests, [{"actorIds": ["40000002", "40000003"]}])
    run.log(2800.0, Fixture.cleave("40000004", "left"))->ignore
    run.reply(
      2900.0,
      preview,
      Fixture.positionReply([
        Fixture.sample("40000002", 2900.0, Some(pi)),
        Fixture.sample("40000003", 2900.0, Some(pi /. 2.0)),
      ]),
    )->ignore
    partial(run.session.alerts, [{"messageKey": "twice", "values": {"dir": "NE"}}])
    run.log(3000.0, Fixture.cleave("40000005", "right"))->ignore
    run.log(3100.0, Fixture.position(Fixture.boss.id, 0.0))->ignore
    let combo = run.request(Some(run.log(3200.0, Fixture.cast("92BC"))))
    partial(run.session.positionRequests, [{"actorIds": ["40000004", "40000005"]}])
    run.reply(
      3300.0,
      combo,
      Fixture.positionReply([
        Fixture.sample("40000004", 3300.0, Some(pi)),
        Fixture.sample("40000005", 3300.0, Some(pi)),
      ]),
    )->ignore
    partial(
      run.session.alerts,
      [
        {
          "messageKey": "sequence3",
          "durationMs": 7200,
          "values": {"dir1": "E", "dir2": "W", "dir3": "E"},
        },
      ],
    )
  },
)
verify("cancels a late preview when the boss combo takes ownership", () => {
  let run = pending()
  let request = run.request(None)
  run.log(650.0, Input.cast("92BC", F.boss("위키드 선더"), None, None))->ignore
  equal(run.reply(700.0, request, headingResult(~heading=0.0, ())).alerts, [])
})
verify("keeps the preview when an unrelated actor casts the combo ID", () => {
  let run = pending()
  let request = run.request(None)
  run.log(650.0, Input.cast("92BC", actor("40000003", "Other"), None, None))->ignore
  partial(
    run.reply(700.0, request, headingResult(~heading=0.0, ())).alerts,
    [{"messageKey": "sequence1", "durationMs": 7200, "values": {"dir1": "W"}}],
  )
})
verify(
  "uses an updated cleave side for the same collected actor while the query is pending",
  () => {
    let run = pending()
    let request = run.request(None)
    run.log(650.0, Fixture.cleave("40000002", "right"))->ignore
    run.reply(700.0, request, headingResult(~heading=0.0, ()))->ignore
    partial(run.session.alerts, [{"messageKey": "sequence1", "values": {"dir1": "E"}}])
  },
)
verify("rejects a boss combo reply if the boss actor is replaced during the query", () => {
  let run = Fixture.run([
    line(100.0, Fixture.cleave("40000002", "left")),
    line(150.0, Fixture.cast("92BC")),
  ])
  let request = run.request(None)
  run.log(200.0, `261 105:Add:${Fixture.boss.id}:Name:Replacement`)->ignore
  run.reply(
    300.0,
    request,
    Fixture.positionReply([
      Fixture.sample("40000002", 300.0, Some(0.0)),
      Fixture.sample(Fixture.boss.id, 300.0, Some(pi)),
    ]),
  )->ignore
  equal(run.session.alerts, [])
})
