module F = LightHeavyweightFixture
module Raid = WickedThunderSavageFixture
open F

type tether = (float, string)
type recording = {fight: int, events: array<unknown>}
type observed = {atMs: float, key: string, values: option<dict<RuleTask.value>>}

@module("$project/tests/fixtures/r4s-sword-tethers.json")
external recordings: array<recording> = "default"
@module("zod") @scope("z")
external tuple: (
  (ZodSchema.t<'a>, ZodSchema.t<'b>, ZodSchema.t<'c>, ZodSchema.t<'d>)
) => ZodSchema.t<('a, 'b, 'c, 'd)> = "tuple"

let verify = (title, run) => check(Raid.raid, title, run)
let start = Raid.startSwords
let reply = Raid.replySwords
let advance = Raid.replaySwords

[(90.0, "left", 1, "1 => 2 => 3 => 4"), (110.0, "right", 4, "4 => 3 => 2 => 1")]->Array.forEach(((
  x,
  side,
  first,
  order,
)) =>
  verify(`discovers swords and calls the ${side} route`, () => {
    let run = start()
    partial(run.session.positionRequests, [{"bnpcId": 17327}])
    reply(run, ())->ignore
    partial(
      advance(run, Some(x), ~events=Raid.swordTethers(~waves=1, ()), ()).current.alerts,
      [
        {
          "messageKey": "swordsStart",
          "severity": "alert",
          "durationMs": 8000,
          "values": {"side": side, "first": first},
        },
      ],
    )
    let full = start()
    reply(full, ())->ignore
    partial(
      advance(full, Some(x), ~events=Raid.swordTethers(~waves=3, ()), ()).current.alerts,
      [
        {
          "messageKey": "swordsRoute",
          "severity": "info",
          "durationMs": 24000,
          "values": {"side": side, "order": order},
        },
      ],
    )
  })
)
verify("retains tethers during discovery without extending the route expiry", () => {
  let run = start()
  run.log(200.0, Raid.swordTower(Some(90.0)))->ignore
  Raid.swordTethers()->Array.forEachWithIndex(((_, event), index) =>
    run.log(300.0 +. Int.toFloat(index), event)->ignore
  )
  equal(run.session.alerts, [])
  partial(reply(run, ~atMs=500.0, ()).alerts, [{"messageKey": "swordsRoute", "durationMs": 23817}])
})
let sevenSwords = Raid.swordPositions->Array.slice(~start=0, ~end=7)
let outside: PositionQueryFields.sample = {
  actorId: "40000020",
  bnpcId: 17327.0,
  x: 110.0,
  y: 145.0,
  sampledAtMs: 150.0,
}
[
  ("incomplete", sevenSwords),
  ("nonconsecutive", sevenSwords->Array.concat([outside])),
  ("empty", []),
]->Array.forEach(((name, positions)) =>
  verify(`requires a complete consecutive sword set during ${name} discovery`, () => {
    let run = start()
    reply(run, ~positions, ())->ignore
    equal(advance(run, Some(90.0), ()).current.alerts, [])
  })
)
[("unknown", None), ("central", Some(100.0))]->Array.forEach(((name, x)) =>
  verify(`requires a side when the player's x is ${name}`, () => {
    let run = start()
    reply(run, ())->ignore
    equal(advance(run, x, ()).current.alerts, [])
  })
)
[
  ("wipe", Some("Director 21:80034E6C:4000000F:4D0:00:00:00")),
  ("phase", Some(Raid.cast("9AB9"))),
  ("repeat", Some(Raid.cast("9616"))),
  ("input loss", None),
]->Array.forEach(((reason, event)) =>
  verify(`discards old discovery after ${reason}`, () => {
    let run = start()
    let discovery = run.request(None)
    switch event {
    | Some(event) => run.log(120.0, event)->ignore
    | None => run.next(Driver.wire({"kind": "sourceLost", "elapsedMs": 120}))->ignore
    }
    run.reply(150.0, discovery, PositionQuery.Positions({positions: Raid.swordPositions}))->ignore
    equal(advance(run, Some(90.0), ()).current.alerts, [])
  })
)

let collect = (events: array<tether>, ~x=90.0, ()): array<observed> => {
  let run = start()
  reply(run, ())->ignore
  advance(run, Some(x), ~events, ()).frames->Array.flatMap(frame =>
    frame.SessionFrame.alerts->Array.map(alert => {
      atMs: frame.elapsedMs,
      key: alert.messageKey,
      values: alert.values,
    })
  )
}
let schema = tuple((
  ZodSchema.finiteNumber(),
  ZodSchema.text(),
  ZodSchema.integer(),
  ZodSchema.integer(),
))
let recorded = recordings->Array.map(recording => (
  recording.fight,
  recording.events->Array.map(event => {
    let (atMs, id, source, target) = schema->ZodSchema.parse(event)
    (atMs, Raid.swordTether(atMs, id, source, target))
  }),
))
let routes = [
  (55, [(90.0, 2, "2 => 1 => 3 => 4"), (110.0, 3, "3 => 2 => 1 => 4")]),
  (60, [(90.0, 2, "2 => 4 => 1 => 3"), (110.0, 3, "3 => 1 => 2 => 4")]),
  (61, [(90.0, 3, "3 => 4 => 1 => 2"), (110.0, 2, "2 => 3 => 1 => 4")]),
]
let eventAt = (events, index) =>
  events->Array.get(index)->Option.getOrThrow(~message="Missing recorded tether")

recorded->Array.forEach(((fight, events)) => {
  let name = Int.toString(fight)
  verify(`preserves both original warning times in FFLogs fight ${name}`, () => {
    let cases = routes->Array.find(((id, _)) => id == fight)->Option.getOrThrow
    let (_, sides) = cases
    let (startAt, _) = eventAt(events, 5)
    let (routeAt, _) = eventAt(events, 17)
    sides->Array.forEach(
      ((x, first, order)) => {
        switch collect(events, ~x, ()) {
        | [opening, route] =>
          partial(opening, {"atMs": startAt, "key": "swordsStart", "values": {"first": first}})
          partial(route, {"atMs": routeAt, "key": "swordsRoute", "values": {"order": order}})
        | _ => JsError.throwWithMessage("Expected both sword alerts")
        }
      },
    )
  })
  for index in 0 to 23 {
    let label = `fight ${name} tether ${Int.toString(index)}`
    verify(`stops subsequent predictions when ${label} is missing`, () => {
      let (atMs, _) = eventAt(events, index)
      let expected = collect(events, ())->Array.filter(observation => observation.atMs < atMs)
      equal(collect(events->Array.filterWithIndex((_, i) => i != index), ()), expected)
    })
    verify(`ignores an identical duplicate of ${label}`, () => {
      let duplicate = eventAt(events, index)
      let repeated =
        events
        ->Array.slice(~start=0, ~end=index)
        ->Array.concat([duplicate])
        ->Array.concat(events->Array.slice(~start=index))
      equal(collect(repeated, ()), collect(events, ()))
    })
  }
  verify(`accepts reversed ordering within each triplet in fight ${name}`, () => {
    let reordered = Array.fromInitializer(
      ~length=events->Array.length,
      index => {
        let withinTriplet = mod(index, 3)
        eventAt(events, index + 2 - 2 * withinTriplet)
      },
    )
    equal(collect(reordered, ()), collect(events, ()))
  })
})
verify("ignores an old duplicate that fits a later triplet", () => {
  let (_, events) = recorded->Array.get(0)->Option.getOrThrow
  let (_, repeated) = eventAt(events, 4)
  let (atMs, _) = eventAt(events, 15)
  let withDuplicate =
    events
    ->Array.slice(~start=0, ~end=15)
    ->Array.concat([(atMs, repeated)])
    ->Array.concat(events->Array.slice(~start=15))
  equal(collect(withDuplicate, ()), collect(events, ()))
})
verify("rejects a wrong target even when all 24 source swords are present", () => {
  let events = Raid.swordTethers()
  let (atMs, _) = eventAt(events, 0)
  events->Array.setUnsafe(0, (atMs, Raid.swordTether(atMs, "0117", 1, 8)))
  equal(collect(events, ()), [])
})
verify("rejects a repeated opposite-side safe spot despite a valid player-side route", () => {
  let events = Raid.swordTethers()
  // Repeat the first right triplet's sources and preserve the following triplet's targets.
  events->Array.setUnsafe(9, (6300.0, Raid.swordTether(6300.0, "0118", 6, 1)))
  events->Array.setUnsafe(12, (8300.0, Raid.swordTether(8300.0, "0118", 1, 6)))
  partial(collect(events, ()), [{"key": "swordsStart"}])
})
verify("suppresses expired predictions when the player's side arrives late", () => {
  let run = start()
  reply(run, ())->ignore
  Raid.swordTethers()->Array.forEach(((atMs, event)) => equal(run.log(atMs, event).alerts, []))
  equal(run.log(40000.0, Raid.swordTower(Some(90.0))).alerts, [])
})
verify("uses the remaining start duration when the player's side arrives late", () => {
  let run = start()
  reply(run, ())->ignore
  Raid.swordTethers(~waves=1, ())->Array.forEach(((atMs, event)) => run.log(atMs, event)->ignore)
  partial(
    run.log(3300.0, Raid.swordTower(Some(90.0))).alerts,
    [{"messageKey": "swordsStart", "durationMs": 7000}],
  )
})

verify("a repeated side report cannot replay either sword instruction", () => {
  let run = start()
  reply(run, ())->ignore
  let side = Raid.swordTower(Some(90.0))
  run.log(200.0, side)->ignore
  Raid.swordTethers(~waves=3, ())->Array.forEachWithIndex(((_, line), index) => {
    let at = 300.0 +. Int.toFloat(index) *. 10.0
    let frame = run.log(at, line)
    switch index {
    | 5 => partial(frame.alerts, [{"messageKey": "swordsStart"}])
    | 17 => partial(frame.alerts, [{"messageKey": "swordsRoute"}])
    | _ => equal(frame.alerts, [])
    }
    equal(run.log(at +. 1.0, side).alerts, [])
  })
  equal(run.failures, [])
})
