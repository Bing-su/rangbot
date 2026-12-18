module F = LightHeavyweightFixture
module Raid = WickedThunderSavageFixture
open F

let verify = (title, run) => check(Raid.raid, title, run)
let run = events => Raid.report(events, ())
let cast = Raid.cast
let replicaPositions = PositionQuery.Positions({
  positions: [
    {actorId: "40000010", x: 100.0, y: 145.0, sampledAtMs: 500.0},
    {actorId: "40000011", x: 120.0, y: 165.0, sampledAtMs: 500.0},
    {actorId: "40000012", x: 100.0, y: 185.0, sampledAtMs: 500.0},
    {actorId: "40000013", x: 80.0, y: 165.0, sampledAtMs: 500.0},
  ],
})

[("cast", cast), ("action", Raid.action)]->Array.forEach(((phase, signal)) =>
  verify(`combines both Twilight waves after the phase ${phase}`, () => {
    let events = Raid.twilight()
    events->Array.setUnsafe(0, line(100.0, signal("9623")))
    let result = run(events)
    equal(result.session.positionRequests, [])
    partial(
      result.session.alerts,
      [
        {
          "messageKey": "twilightSequence",
          "durationMs": 9000,
          "values": {"first": "NW", "second": "SE"},
        },
      ],
    )
    partial(
      result.log(1000.0, cast("9610")).alerts,
      [{"messageKey": "twilightSpecial", "values": {"dir": "SE", "safe": "Sides"}}],
    )
    partial(result.log(2000.0, cast("9612")).alerts, [{"messageKey": "specialMiddle"}])
  })
)
verify("ignores duplicate replica signals in the four-clone collector", () => {
  let events = Raid.twilight()
  let withDuplicate =
    events
    ->Array.slice(~start=0, ~end=6)
    ->Array.concat([line(301.0, Raid.control("40000010", "11D8"))])
    ->Array.concat(events->Array.slice(~start=6))
  partial(run(withDuplicate).session.alerts, [{"messageKey": "twilightSequence"}])
})
verify("queries missing replicas together and retains the original expiry", () => {
  let result = run(Raid.twilight(~positions=false, ()))
  partial(
    result.session.positionRequests,
    [{"actorIds": ["40000010", "40000011", "40000012", "40000013"]}],
  )
  partial(
    result.reply(500.0, result.request(None), replicaPositions).alerts,
    [{"messageKey": "twilightSequence", "durationMs": 8930, "values": {"first": "NW"}}],
  )
})
[
  ("Special", Some(cast("9610"))),
  ("phase cast", Some(cast("9AB9"))),
  ("phase action", Some(Raid.hit("9AB9", Raid.boss, ()))),
  ("wipe", Some("Director 21:80034E6C:4000000F:4D0:00:00:00")),
  ("input loss", None),
]->Array.forEach(((reason, event)) =>
  verify(`discards a pending Twilight query after ${reason}`, () => {
    let result = run(Raid.twilight(~positions=false, ()))
    let request = result.request(None)
    switch event {
    | Some(event) => result.log(450.0, event)->ignore
    | None => result.next(Driver.wire({"kind": "sourceLost", "elapsedMs": 450}))->ignore
    }
    equal(result.reply(500.0, request, replicaPositions).alerts, [])
  })
)
verify("rejects a recycled replica's pending coordinates", () => {
  let result = run(Raid.twilight(~positions=false, ()))
  let request = result.request(None)
  result.log(450.0, "261 105:Remove:40000010")->ignore
  result.log(460.0, "261 105:Add:40000010")->ignore
  let resolved = result.reply(500.0, request, replicaPositions)
  partial(resolved.alerts, [{"messageKey": "twilightBait"}])
  equal(resolved.ruleTrace->Array.some(trace => trace.reason == "insufficientEvidence"), true)
})
verify("keeps pending Twilight guidance when another actor casts the Special ID", () => {
  let result = run(Raid.twilight(~positions=false, ()))
  let request = result.request(None)
  result.log(450.0, Input.cast("9610", actor("40000020", "Other"), None, None))->ignore
  partial(
    result.reply(500.0, request, replicaPositions).alerts,
    [{"messageKey": "twilightSequence", "durationMs": 8930, "values": {"first": "NW"}}],
  )
})
verify("falls back to puddle baiting when replica positions time out", () => {
  let result = run(Raid.twilight(~positions=false, ()))
  partial(result.tick(1431.0).alerts, [{"messageKey": "twilightBait", "durationMs": 8000}])
})
[("11D1", "Intercards", "gun"), ("11D3", "Cardinals", "wings")]->Array.forEach(((
  param,
  safe,
  adds,
)) =>
  verify(`combines Midnight ${param} with both partner and spread orders`, () => {
    [("962B", "partners", "spread"), ("962C", "spread", "partners")]->Array.forEach(
      ((ability, first, second)) => {
        let result = run([
          line(100.0, cast("9AB9")),
          line(200.0, Raid.position("40000010", 100.0, 145.0)),
          line(300.0, Raid.control("40000010", param)),
          line(310.0, Raid.control("40000011", "11D4")),
          pause(810.0),
          line(1000.0, cast(ability)),
          pause(1200.0),
          line(2000.0, Raid.hit(ability, Raid.player, ())),
        ])
        partial(
          alerts(result, result.frames->Array.length - 2),
          [{"messageKey": "midnightCombo", "values": {"safe": safe, "adds": adds, "mech": first}}],
        )
        partial(
          result.session.alerts,
          [{"values": {"safe": "Intercards", "adds": "wings", "mech": second}}],
        )
      },
    )
  })
)
verify("keeps partner guidance when Midnight position evidence is absent", () => {
  let result = run([line(100.0, cast("9AB9")), line(200.0, cast("962B")), pause(400.0)])
  partial(result.session.alerts, [{"messageKey": "starMechanicpartners"}])
})
verify("reads a replica position arriving during the collection delay", () => {
  let result = run([
    line(100.0, cast("9AB9")),
    line(200.0, Raid.control("40000010", "11D1")),
    line(300.0, Raid.position("40000010", 120.0, 145.0)),
    pause(700.0),
    line(1000.0, cast("962B")),
    pause(1200.0),
  ])
  partial(result.session.alerts, [{"messageKey": "midnightCombo", "values": {"safe": "Cardinals"}}])
})

verify("does not repeat Midnight's second burst when a late target follows suppression", () => {
  let (first, late) = Input.twoTargetRows("962B", Raid.boss, "01FA")
  let result = run([
    line(100.0, cast("9AB9")),
    line(200.0, cast("962B")),
    pause(400.0),
    line(2000.0, first),
  ])
  partial(result.session.alerts, [{"messageKey": "starMechanicspread"}])
  equal(result.log(3100.0, late).alerts, [])
})
