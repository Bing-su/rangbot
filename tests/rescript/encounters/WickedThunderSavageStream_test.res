module F = LightHeavyweightFixture
module Raid = WickedThunderSavageFixture
open F

let verify = (title, run) => check(Raid.raid, title, run)
let run = (events, ~strategy="none", ()) =>
  Raid.report(
    events,
    ~sourceId="r4s",
    ~context={
      logLanguage: "unknown",
      options: dict{"dt-raid-r4s.ionCluster": strategy},
    },
    (),
  )
let job = id => "261 105:Change:10000001:Job:" ++ Int.toString(id)
let gain = id => Input.gain(id, Raid.boss, Raid.player, None, None)
let cast = Raid.cast
let other = actor("10000002", "Other Player")
let hit = id => Raid.hit(id, Raid.player, ())

[
  ("FA0", "95D6", "S"),
  ("FA0", "95D7", "N"),
  ("FA1", "95D6", "N"),
  ("FA1", "95D7", "S"),
]->Array.forEach(((effect, ability, move)) =>
  verify(`uses ${effect} with ${ability} to call ${move} for tanks and non-tanks`, () => {
    [(19, "streamTank"), (24, "streamOther"), (23, "streamOther")]->Array.forEach(
      ((jobId, key)) => {
        let result = run(
          [line(100.0, job(jobId)), line(200.0, gain(effect)), line(300.0, cast(ability))],
          (),
        )
        partial(
          result.session.alerts,
          [{"messageKey": key, "severity": "alert", "values": {"move": move}}],
        )
      },
    )
  })
)
verify("compares each stream to the previous safe side and updates after swapping", () => {
  let result = run(
    [
      line(100.0, job(19)),
      line(200.0, gain("FA1")),
      line(300.0, cast("95D6")),
      line(400.0, gain("FA2")),
      line(500.0, cast("95D6")),
      line(600.0, cast("95D7")),
      line(700.0, cast("95D7")),
    ],
    (),
  )
  partial(
    result.frames->Array.slice(~start=-3)->Array.map(frame => frame.SessionFrame.alerts),
    [
      [{"severity": "info", "values": {"move": "stay"}}],
      [{"severity": "alert", "values": {"move": "swap"}}],
      [{"severity": "info", "values": {"move": "stay"}}],
    ],
  )
})
verify("uses an absolute direction after a cold start with no previous stream", () => {
  let result = run(
    [
      line(100.0, job(19)),
      line(200.0, gain("FA1")),
      line(300.0, gain("FA2")),
      line(400.0, cast("95D6")),
    ],
    (),
  )
  partial(result.session.alerts, [{"values": {"move": "N"}}])
})
[false, true]->Array.forEach(hasRole =>
  verify("requires stream color and role, with observed role " ++ Bool.toString(hasRole), () => {
    let result = run([line(100.0, hasRole ? job(19) : gain("FA1")), line(200.0, cast("95D6"))], ())
    equal(result.session.alerts, [])
    equal(
      result.session.ruleTrace->Array.some(trace => trace.reason == "insufficientEvidence"),
      true,
    )
  })
)
verify("keeps the door-boss color after wall-boss ion debuffs", () => {
  let result = run(
    [
      line(100.0, job(19)),
      line(200.0, gain("FA1")),
      line(300.0, cast("95F2")),
      line(400.0, gain("FA0")),
      line(500.0, cast("95D6")),
    ],
    (),
  )
  partial(result.session.alerts, [{"values": {"move": "N"}}])
})
["FA2", "FA3", "FA4", "FA5", "FA6"]->Array.forEach(effect =>
  verify(`keeps ${effect} basic guidance independent of role`, () => {
    partial(
      run([line(100.0, gain(effect))], ()).session.alerts,
      [{"messageKey": "conductor.none." ++ effect, "durationMs": 5000}],
    )
  })
)
["FA4", "FA5"]->Array.forEach(effect =>
  verify(`chooses DN ${effect} positions from observed roles`, () => {
    [(19, "Support"), (24, "Support"), (23, "Dps")]->Array.forEach(
      ((jobId, suffix)) => {
        let result = run([line(100.0, job(jobId)), line(200.0, gain(effect))], ~strategy="DN", ())
        partial(result.session.alerts, [{"messageKey": "conductor.DN." ++ effect ++ suffix}])
      },
    )
    equal(run([line(100.0, gain(effect))], ~strategy="DN", ()).session.alerts, [])
  })
)
["FA2", "FA3", "FA6"]->Array.forEach(effect =>
  verify(`keeps DN ${effect} guidance when it is independent of role`, () => {
    partial(
      run([line(100.0, gain(effect))], ~strategy="DN", ()).session.alerts,
      [{"messageKey": "conductor.DN." ++ effect}],
    )
  })
)
verify("resets the seven-hit counter on the next wave and suppresses duplicates", () => {
  let result = run(
    [
      line(100.0, hit("90FE")),
      line(101.0, hit("90FE")),
      line(3100.0, hit("98CD")),
      line(6100.0, hit("98CD")),
      line(9100.0, hit("98CD")),
      line(30000.0, hit("90FE")),
      line(33000.0, hit("98CD")),
      line(36000.0, hit("98CD")),
    ],
    (),
  )
  let warnings =
    result.frames
    ->Array.filter(frame =>
      frame.SessionFrame.alerts->Array.some(alert => alert.messageKey == "global.spread")
    )
    ->Array.map(frame => frame.SessionFrame.elapsedMs)
  equal(warnings, [6100.0, 36000.0])
})
verify("keeps the spread ordinal unknown until the first Field hit is observed", () => {
  let result = run(
    [line(100.0, hit("98CD")), line(3100.0, hit("98CD")), line(6100.0, hit("98CD"))],
    (),
  )
  equal(result.alerts, [])
  result.log(10000.0, hit("90FE"))->ignore
  result.log(13000.0, hit("98CD"))->ignore
  partial(
    result.log(16000.0, hit("98CD")).alerts,
    [{"messageKey": "global.spread", "dueMs": 16000, "durationMs": 3000, "severity": "info"}],
  )
  result.log(17000.0, "Director 21:80034E6C:4000000F:4D0:00:00:00")->ignore
  result.log(20000.0, hit("98CD"))->ignore
  result.log(23000.0, hit("98CD"))->ignore
  equal(result.log(26000.0, hit("98CD")).alerts, [])
})
verify("collects a late self target by actor ID and consumes each conduction group", () => {
  let result = run(
    [
      line(100.0, Raid.hit("98CE", {...other, name: Raid.player.name}, ())),
      line(200.0, Raid.hit("98CE", Raid.player, ~multi=true, ())),
      pause(300.0),
      line(2000.0, Raid.hit("98CE", other, ())),
      pause(2200.0),
    ],
    (),
  )
  partial(alerts(result, 4), [{"messageKey": "fieldBehind"}])
  equal(result.session.alerts, [])
})
[("95D2", "rollEast"), ("95D3", "rollWest"), ("98D3", "fieldDodge")]->Array.forEach(((
  ability,
  key,
)) =>
  verify(`reacts to resolution ${ability}`, () => {
    partial(run([line(100.0, hit(ability))], ()).session.alerts, [{"messageKey": key}])
  })
)
verify("keeps Wicked Jolt self, off-tank and non-tank priorities distinct", () => {
  let targeted = target => Input.cast("95F0", Raid.boss, Some(target), None)
  partial(
    run([line(100.0, targeted(Raid.player))], ()).session.alerts,
    [{"messageKey": "global.tankBusterOnYou", "severity": "alert"}],
  )
  partial(
    run([line(100.0, job(19)), line(200.0, targeted(other))], ()).session.alerts,
    [{"messageKey": "tankSwap", "severity": "alarm"}],
  )
  partial(
    run([line(100.0, job(23)), line(200.0, targeted(other))], ()).session.alerts,
    [
      {
        "messageKey": "global.tankBusterOnPlayer",
        "severity": "alert",
        "values": {"player": other.name},
      },
    ],
  )
})

verify("counts Field hits by execution even when another victim arrives after suppression", () => {
  let second = index =>
    Input.action(
      "98CD",
      Raid.boss,
      Some({actionSequence: "FA", targetIndex: index, targetCount: 2.0}),
    )
  let result = run(
    [
      line(100.0, hit("90FE")),
      line(3100.0, second(0.0)),
      line(4500.0, second(1.0)),
      line(6100.0, hit("98CD")),
    ],
    (),
  )
  partial(result.alerts, [{"messageKey": "global.spread", "dueMs": 6100.0}])
})

verify("announces a single Field dodge from any first observed target", () => {
  let hit = index =>
    Input.action(
      "98D3",
      Raid.boss,
      Some({actionSequence: "FA", targetIndex: index, targetCount: 2.0}),
    )
  let result = run(
    [line(100.0, hit(1.0)), line(110.0, hit(0.0)), line(120.0, Raid.hit("98D3", Raid.player, ()))],
    (),
  )
  partial(
    result.alerts,
    [{"messageKey": "fieldDodge", "dueMs": 100.0}, {"messageKey": "fieldDodge", "dueMs": 120.0}],
  )
})

verify("calls the roll direction once even with reversed target delivery", () => {
  let (primary, secondary) = Input.twoTargetRows("95D2", Raid.boss, "1010")
  let result = run([line(100.0, secondary), line(110.0, primary)], ())
  equal(result.alerts->Array.map(alert => alert.messageKey), ["rollEast"])
})
