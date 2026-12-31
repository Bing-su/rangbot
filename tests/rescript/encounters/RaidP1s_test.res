open EncounterTimelineScenario
let boss: Input.actor = {id: "40000001", name: "Erichthonios"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let registration = registration("ew-raid-p1s")
let enter = () => {
  let driver = createDriver(registration, "p1s", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3EB", "elapsedMs": 0.0}))->ignore
  driver.log(
    1.0,
    `ChangePrimaryPlayer 02:${Driver.text(player.id)}:${Driver.text(player.name)}`,
  )->ignore
  driver
}
check("p1s", "uses the second shackle's duration and keeps counterpart information silent", () => {
  let run = enter()
  let first = run.log(22790.0, Input.gain("AB7", boss, player, Some("00"), Some(13.0)))
  partial(first.alerts, [{"messageKey": "farShacklesOnYou", "durationMs": 11000.0}])
  let second = run.log(22890.0, Input.gain("AB6", boss, other, Some("00"), Some(12.0)))
  partial(
    second.alerts,
    [
      {
        "messageKey": "closeShacklesOn",
        "severity": "info",
        "durationMs": 10000.0,
        "values": {"close": "Other"},
      },
    ],
  )
  equal(second.alerts->Array.get(0)->Option.flatMap(item => item.speechKey), None)
})

check("p1s", "does not pair the next wave with a shackle whose counterpart was missed", () => {
  let run = enter()
  run.log(22800.0, Input.gain("AB7", boss, other, Some("00"), Some(13.0)))->ignore
  partial(
    run.log(420000.0, Input.gain("AB6", boss, player, Some("00"), Some(13.0))).alerts,
    [{"messageKey": "closeShacklesOnYou"}],
  )
  partial(
    run.log(420100.0, Input.gain("AB7", boss, other, Some("00"), Some(13.0))).alerts,
    [{"messageKey": "farShacklesOn", "values": {"far": "Other"}}],
  )
})

check("p1s", "distinguishes personal temperature from raid-wide chain colors", () => {
  let run = enter()
  let gain = (time, id, target, count) =>
    run.log(time, Input.gain(id, boss, target, Some(count), Some(8.0))).alerts
  equal(gain(100.0, "AB3", other, "00"), [])
  partial(gain(200.0, "AB3", player, "00"), [{"messageKey": "hitByRed"}])
  partial(gain(300.0, "AB4", player, "00"), [{"messageKey": "hitByBlue"}])
  partial(gain(400.0, "893", other, "14C"), [{"messageKey": "standOnLight"}])
  partial(gain(500.0, "893", other, "14B"), [{"messageKey": "standOnFire"}])
})

check("p1s", "pairs only the latest unexpired shackle of the opposite kind", () => {
  let run = enter()
  let close = (time, target) =>
    run.log(time, Input.gain("AB6", boss, target, Some("00"), Some(12.0)))
  close(100.0, player)->ignore
  equal(close(200.0, other).alerts, [])
  partial(
    run.log(300.0, Input.gain("AB7", boss, player, Some("00"), Some(12.0))).alerts,
    [
      someObject({"messageKey": "farShacklesOnYou"}),
      someObject({"messageKey": "closeShacklesOn", "values": {"close": "Other"}}),
    ],
  )
  equal(close(400.0, other).alerts, [])
})

check("p1s", "a wipe clears a pending shackle before it expires", () => {
  let run = enter()
  let pending = run.log(100.0, Input.gain("AB6", boss, player, Some("00"), Some(12.0)))
  equal(pending.sharedState, dict{})
  run.log(200.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
  equal(run.log(300.0, Input.gain("AB7", boss, other, Some("00"), Some(12.0))).alerts, [])
  let next = run.log(400.0, Input.gain("AB6", boss, player, Some("00"), Some(12.0)))
  partial(next.alerts, [{"messageKey": "closeShacklesOnYou"}, {"messageKey": "farShacklesOn"}])
  equal(run.failures, [])
})
