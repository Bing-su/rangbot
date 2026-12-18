module F = LightHeavyweightFixture
open F

let verifyCallouts = (raid, run, bosses, cases) =>
  cases->Array.forEach(((id, messageKey, severity, durationMs)) =>
    check(raid, "preserves " ++ id ++ " wording, priority and source matching", () => {
      bosses->Array.forEach(
        name => {
          let current = run(id, name, None)
          partial(
            current.SessionFrame.alerts,
            [
              {
                "messageKey": messageKey,
                "speechKey": messageKey,
                "severity": severity,
                "durationMs": durationMs,
              },
            ],
          )
          equal(current.contentFailures, [])
        },
      )
      equal(run(id, "Unrelated", None).alerts, [])
    })
  )

let verifyTargets = (raid, run, boss, playerBase, cases) =>
  cases->Array.forEach(((id, self, other, missing, severity)) =>
    check(raid, "keeps self, other and absent targets distinct for " ++ id, () => {
      let selfTarget = actor(playerBase ++ "1", "Player")
      let otherTarget = actor(playerBase ++ "2", "Player")
      partial(
        run(id, boss, Some(selfTarget)).SessionFrame.alerts,
        [{"messageKey": self, "severity": "alert"}],
      )
      partial(
        run(id, boss, Some(otherTarget)).alerts,
        [{"messageKey": other, "severity": severity, "values": {"player": "Player"}}],
      )
      partial(run(id, boss, None).alerts, [{"messageKey": missing}])
    })
  )

module Honey = {
  let raid = "r2n"
  let bossName = "Honey B. Lovely"
  let run = inputs => withInputs(raid, [zone(1.0, "4CB")]->Array.concat(inputs), ())
  let cast = (sequence, atMs, id, ~name=bossName, ~target=?, ()) =>
    cast(sequence, atMs, id, boss(name), target, None)
  let callout = (id, name, target) => {
    let inputs = switch target {
    | Some(target) => [
        player(2.0, 0.0, "10FF0001", "Player"),
        cast(3.0, 100.0, id, ~name, ~target, ()),
      ]
    | None => [cast(2.0, 100.0, id, ~name, ())]
    }
    run(inputs).session
  }
  verifyCallouts(
    raid,
    callout,
    [bossName, "허니 B. 러블리"],
    [
      ("9164", "global.aoe", "info", 3000),
      ("9B39", "global.sides", "alert", 3000),
      ("9B3B", "global.sides", "alert", 3000),
      ("9B3A", "getUnder", "info", 3000),
      ("9B3C", "getUnder", "info", 3000),
      ("9173", "awayFromFront", "alert", 3000),
      ("917A", "global.spread", "info", 3000),
      ("9AC1", "global.getOut", "alert", 3000),
      ("917B", "global.aoe", "info", 3000),
      ("9B8D", "stacks", "info", 3000),
    ],
  )
  verifyTargets(
    raid,
    callout,
    bossName,
    "10FF000",
    [
      ("9167", "global.tankBusterOnYou", "global.tankBusterOnPlayer", "global.tankBuster", "info"),
      ("9170", "global.stackOnYou", "global.stackOnPlayer", "global.stackMarker", "alert"),
    ],
  )
  [("917A", 5000.0), ("9B8D", 1000.0)]->Array.forEach(((id, duration)) =>
    check(raid, "suppresses duplicate " ++ id ++ " until the exact deadline", () => {
      let run = run([
        cast(2.0, 100.0, id, ()),
        cast(3.0, 100.0 +. duration -. 1.0, id, ()),
        cast(4.0, 100.0 +. duration, id, ()),
      ])
      equal(alerts(run, 1)->Array.length, 1)
      equal(alerts(run, 2), [])
      equal(alerts(run, 3)->Array.length, 1)
    })
  )
}

module BruteBomber = {
  let raid = "r3n"
  let bossName = "Brute Bomber"
  let callout = (id, name, target) =>
    withInputs(
      raid,
      [
        zone(1.0, "4CD"),
        player(2.0, 0.0, "10000001", "Player"),
        cast(3.0, 100.0, id, boss(name), target, None),
      ],
      (),
    ).session

  verifyCallouts(
    raid,
    callout,
    [bossName, "브루트 봄버"],
    [
      ("93D6", "global.aoe", "info", 3000),
      ("9AD4", "east", "alert", 3000),
      ("9AD5", "west", "alert", 3000),
      ("93B5", "global.getBehind", "alert", 3000),
      ("93B2", "towers", "info", 3000),
      ("93D0", "clockwise", "info", 3000),
      ("9B42", "clockwise", "info", 3000),
      ("93D1", "counterclockwise", "info", 3000),
      ("9B43", "counterclockwise", "info", 3000),
      ("93B6", "fuses", "info", 3000),
      ("9ADC", "eastWest", "info", 15000),
      ("9ADD", "eastEast", "info", 15000),
      ("9ADE", "westEast", "info", 15000),
      ("9ADF", "westWest", "info", 15000),
    ],
  )
  verifyTargets(
    raid,
    callout,
    bossName,
    "1000000",
    [
      ("9429", "global.stackOnYou", "global.stackOnPlayer", "global.stackMarker", "alert"),
      ("93D5", "global.tankBusterOnYou", "global.tankBusterOnPlayer", "global.tankBuster", "info"),
    ],
  )
}
