module F = LightHeavyweightFixture
module Raid = WickedThunderSavageFixture
module Sunrise = WickedThunderSavageSunrise
open F

let verify = (title, run) => check(Raid.raid, title, run)
let run = (events, ~strategy="none", ~uptime=false, ()) =>
  Raid.report(
    events,
    ~sourceId="r4s",
    ~context={
      logLanguage: "unknown",
      options: dict{
        "dt-raid-r4s.sunrise": strategy,
        "dt-raid-r4s.sunriseUptime": Bool.toString(uptime),
      },
    },
    (),
  )

let pi = CompassGeometry.pi
[
  (100.0, 145.0, 0.0, "NS"),
  (100.0, 185.0, pi, "NS"),
  (120.0, 165.0, pi /. 2.0, "EW"),
  (80.0, 165.0, -.pi /. 2.0, "EW"),
  (100.0, 145.0, pi /. 4.0, "EW"),
  (120.0, 165.0, -.pi /. 4.0, "NS"),
]->Array.forEach(((x, y, heading, expected)) =>
  verify(
    "derives the tower axis at (" ++
    Float.toString(x) ++
    ", " ++
    Float.toString(y) ++
    ") with heading " ++
    Float.toString(heading),
    () => {
      equal(Sunrise.sunriseTowerAxis({x, y, heading}), Some(expected))
    },
  )
)
verify("requires a heading and an off-center clone before deriving the axis", () => {
  equal(Sunrise.sunriseTowerAxis({x: 100.0, y: 145.0}), None)
  equal(Sunrise.sunriseTowerAxis({x: 100.0, y: 165.0, heading: 0.0}), None)
})
let checkCannon = (frame: SessionFrame.t, color, baitAxis, strategy, uptime, job) => {
  let (first, second) = color == "blue" ? ("NE", "SW") : ("SE", "NW")
  if strategy == "none" {
    partial(
      frame.alerts,
      [
        {
          "messageKey": "sunriseCannons",
          "values": {"color": color, "first": first, "second": second, "bait": baitAxis},
        },
      ],
    )
  } else {
    let selected = job == 23 ? first : second
    let bait = if baitAxis == "EW" {
      selected == "NE" || selected == "SE" ? "E" : "W"
    } else if selected == "NE" || selected == "NW" {
      "N"
    } else {
      "S"
    }
    partial(
      frame.alerts,
      [
        {
          "messageKey": "sunriseCannon",
          "values": {
            "color": color,
            "first": selected,
            "bait": bait,
            "mode": uptime ? "Uptime" : "Normal",
          },
        },
      ],
    )
  }
}
let openingFrame = (result: Driver.driver) =>
  result.frames
  ->Array.find(frame => frame.SessionFrame.elapsedMs == 603.0)
  ->Option.getOrThrow(~message="Missing first Sunrise resolution")

["FA0", "FA1"]->Array.forEach(effect =>
  [23.0, 38.0]->Array.forEach(seconds =>
    ["none", "snakePrio"]->Array.forEach(
      strategy =>
        [false, true]->Array.forEach(
          uptime =>
            [19, 24, 23]->Array.forEach(
              job => {
                let case = `${effect}/${Float.toString(seconds)}/${strategy}/${Bool.toString(
                    uptime,
                  )}`
                verify(
                  `resolves both ${case} rounds for job ${Int.toString(job)}`,
                  () => {
                    let result = run(
                      Raid.sunrise(~effect, ~seconds, ~job, ())->Array.concat(Raid.nextSunrise()),
                      ~strategy,
                      ~uptime,
                      (),
                    )
                    let first = openingFrame(result)
                    let (tower, cannon, axis, cannonAxis) =
                      seconds > 30.0
                        ? (first, result.session, "NS", "EW")
                        : (result.session, first, "EW", "NS")
                    let direction = if strategy != "snakePrio" {
                      axis
                    } else if axis == "EW" {
                      job == 23 ? "E" : "W"
                    } else if job == 23 {
                      "N"
                    } else {
                      "S"
                    }
                    partial(
                      tower.alerts,
                      [{"messageKey": "sunriseTower", "values": {"direction": direction}}],
                    )
                    let color = effect == "FA0" ? "blue" : "yellow"
                    let baitAxis = uptime ? cannonAxis : axis
                    checkCannon(cannon, color, baitAxis, strategy, uptime, job)
                  },
                )
              },
            ),
        ),
    )
  )
)
let pending = () => run(Raid.sunrise(~positions=false, ()), ())
let queriedPositions = PositionQuery.Positions({positions: Raid.sunrisePositions})

verify("queries the missing clone heading and cannon positions without extending expiry", () => {
  let result = pending()
  partial(
    result.session.positionRequests,
    [{"actorIds": ["40000010", "40000011", "40000012", "40000013", "40000020"]}],
  )
  partial(
    result.reply(700.0, result.request(None), queriedPositions).alerts,
    [
      {
        "messageKey": "sunriseCannons",
        "durationMs": 4900,
        "values": {"bait": "EW", "first": "NE", "second": "SW"},
      },
    ],
  )
})
verify("keeps known cannon colors when position lookup times out", () => {
  partial(
    pending().tick(1604.0).alerts,
    [
      {
        "messageKey": "sunriseCannon",
        "values": {"color": "blue", "first": "unknown", "second": "unknown", "bait": "unknown"},
      },
    ],
  )
})
[
  ("older phase", Some(Raid.cast("9AB9")), true),
  ("wipe", Some("Director 21:80034E6C:4000000F:4D0:00:00:00"), false),
  ("input loss", None, false),
]->Array.forEach(((reason, event, resolves)) =>
  verify(`handles a Sunrise query after ${reason}`, () => {
    let result = pending()
    let request = result.request(None)
    switch event {
    | Some(event) => result.log(650.0, event)->ignore
    | None => result.next(Driver.wire({"kind": "sourceLost", "elapsedMs": 650}))->ignore
    }
    let alerts = result.reply(700.0, request, queriedPositions).alerts
    if resolves {
      partial(alerts, [{"messageKey": "sunriseCannons", "dueMs": 700}])
    } else {
      equal(alerts, [])
    }
  })
)
verify("keeps both cannon options when the player's job is unavailable", () => {
  let result = run(Raid.sunrise(~job=0, ()), ~strategy="snakePrio", ())
  partial(
    result.session.alerts,
    [{"messageKey": "sunriseCannons", "values": {"first": "NE", "second": "SW", "bait": "EW"}}],
  )
})
verify("requires the watched clone's move before giving the second tower axis", () => {
  let result = run(Raid.sunrise()->Array.concat(Raid.nextSunrise()->Array.slice(~start=1)), ())
  partial(
    result.session.alerts,
    [{"messageKey": "sunriseTower", "values": {"direction": "unknown"}}],
  )
})
verify("advances past an incomplete first cannon wave", () => {
  let first = Raid.sunrise()->Array.filter(((atMs, _)) => atMs != 403.0)
  let result = run(first->Array.concat(Raid.nextSunrise()), ())
  equal(openingFrame(result).alerts, [])
  partial(result.session.alerts, [{"messageKey": "sunriseTower", "values": {"direction": "EW"}}])
})
verify("deduplicates cannon statuses during collection and after resolution", () => {
  let first = Raid.sunrise()
  let (_, cannon) = first->Array.find(((atMs, _)) => atMs == 400.0)->Option.getOrThrow
  let events =
    first
    ->Array.slice(~start=0, ~end=-1)
    ->Array.concat([(404.0, cannon), pause(603.0), (700.0, cannon)])
  let result = run(events->Array.concat(Raid.nextSunrise()), ())
  partial(result.session.alerts, [{"messageKey": "sunriseTower", "values": {"direction": "EW"}}])
})
verify("retains known cannon locations when the queried clone heading is absent", () => {
  let result = pending()
  let positions = Raid.sunrisePositions->Array.map(point => {...point, heading: ?None})
  partial(
    result.reply(
      700.0,
      result.request(None),
      PositionQuery.Positions({positions: positions}),
    ).alerts,
    [
      {
        "messageKey": "sunriseCannons",
        "values": {"first": "NE", "second": "SW", "bait": "unknown"},
      },
    ],
  )
})
verify("rejects a recycled cannon's pending coordinates", () => {
  let result = pending()
  let request = result.request(None)
  result.log(650.0, "261 105:Remove:40000010")->ignore
  result.log(660.0, "261 105:Add:40000010")->ignore
  partial(
    result.reply(700.0, request, queriedPositions).alerts,
    [{"messageKey": "sunriseCannon", "values": {"first": "unknown", "bait": "EW"}}],
  )
})
[(30.0, "Short"), (30.01, "Long")]->Array.forEach(((seconds, duration)) =>
  verify("uses the source duration boundary at " ++ Float.toString(seconds) ++ " seconds", () => {
    let events = Raid.sunrise(~seconds, ())->Array.filter(((atMs, _)) => atMs <= 200.0)
    partial(run(events, ()).session.alerts, [{"messageKey": "sunriseDebuffyellow" ++ duration}])
  })
)
verify("rounds the second jumping clone's off-cardinal landing", () => {
  let point: Sunrise.point = {x: 120.0, y: 150.0, heading: 0.0}
  equal(Sunrise.sunriseTowerAxis(point), None)
  equal(Sunrise.sunriseTowerAxis(point, ~afterJump=true), Some("EW"))
})
