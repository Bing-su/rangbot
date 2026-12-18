open EncounterTimelineScenario
type queryCase = {replyAt: float, dueMs: float}
let registration = registration("dt-trial-queen-eternal-ex")
let entry = registration
let boss: Input.actor = {id: "40000001", name: "Queen Eternal"}
let player: Input.actor = {id: "10000001", name: "Player"}
let partner: Input.actor = {id: "10000002", name: "Partner"}
type laser = {id: string, name: string, x: float, y: float}
let lasers: array<laser> = [
  {id: "40000010", name: "Laser", x: 100.0, y: 90.0},
  {id: "40000011", name: "Laser", x: 110.0, y: 100.0},
  {id: "40000012", name: "Laser", x: 100.0, y: 110.0},
  {id: "40000013", name: "Laser", x: 90.0, y: 100.0},
]
let icePillar: Input.actor = {id: "40000020", name: "Ice Pillar"}
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let driver = (~language="en", ()) => {
  let run = createDriver(entry, "queen-eternal-ex", Some(language), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4DB")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": JobIds.jobIds.pld->Int.toFloat,
    }),
  )->ignore
  run
}
let tether = (id, source: Input.actor, target: Input.actor) => {
  `Tether 23:${Driver.text(source.id)}:${Driver.text(source.name)}:${Driver.text(
      target.id,
    )}:${Driver.text(target.name)}:0000:0000:${id}:0000:0000:0000`
}
let position = (id, x, y) => {
  `271 10F:${id}:0:00:00:${Driver.text(x)}:${Driver.text(y)}:0`
}
let laserReply = sampledAtMs => PositionQuery.Positions({
  positions: lasers->Array.map(({id, x, y}): PositionQueryFields.sample => {
    actorId: id,
    bnpcId: 18043.0,
    x,
    y,
    sampledAtMs,
  }),
})
let laserTethers = (run: Driver.driver) => {
  let sources = [player, partner]->Array.concat(
    Array.fromInitializer(~length=6, (index): Input.actor => {
      id: "1000001" ++ Int.toString(index),
      name: "Member " ++ Int.toString(index + 3),
    }),
  )
  sources->Array.forEachWithIndex((source, ordinal) => {
    let index = Int.toFloat(ordinal)
    let laser = at(lasers, ordinal / 2)
    let id = mod(ordinal, 2) == 0 ? "010E" : "010F"
    run.log(300.0 +. index *. 10.0, tether(id, source, {id: laser.id, name: laser.name}))->ignore
  })
  run.session
}
check(
  "queen-eternal-ex",
  "transfers the timeline to P2 on its unique action and stops forecasting P1 enrage",
  () => {
    let run = driver()
    run.log(100.0, "260 104:0:0:1:0")->ignore
    equal(
      timelineFrame(run.log(200.0, "260 104:0:1:0:1"))->Option.flatMap(frame =>
        frame.TimelineState.phaseId
      ),
      Some("queen/elemental"),
    )
    equal(
      timelineFrame(run.log(472000.0, Input.action("A04B", boss, None)))->Option.flatMap(frame =>
        frame.TimelineState.phaseId
      ),
      Some("queen/preservation"),
    )
    equal(remaining(run, "/targetable-10248"), Some(24800.0))
    equal(run.upcoming()->Array.some(({id}) => id->String.includes("enrage-4871")), false)
  },
)

[
  ("A01A", "queen/elemental", "/laws-of-earth-1682", 9100.0),
  ("A04D", "queen/preservation", "/targetable-10248", 15000.0),
]->Array.forEach(((id, phase, suffix, remainingMs)) =>
  check("queen-eternal-ex", `recovers from ${id} without replaying crossed events`, () => {
    let run = driver(~language="ko", ())
    let hit =
      Input.action(id, {...boss, name: "이터널 퀸"}, None)->String.replaceRegExp(/^21\|/, "22|")
    equal(
      timelineFrame(run.log(1000.0, hit))->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some(phase),
    )
    equal(remaining(run, suffix), Some(remainingMs))
  })
)

(
  [{replyAt: 200.0, dueMs: 370.0}, {replyAt: 500.0, dueMs: 500.0}]: array<queryCase>
)->Array.forEach(({replyAt, dueMs}) =>
  checkAsync(
    "queen-eternal-ex",
    `resolves the laser partner when both tethers and discovery are available at ${Driver.text(
        dueMs,
      )}`,
    async () => {
      let run = driver()
      run.log(100.0, Input.cast("A013", boss, None, None))->ignore
      let request = run.request(None)
      partial(request, {"bnpcId": 18043.0, "timeoutMs": 1200.0})
      let replyBeforeTethers = replyAt < 300.0
      let early = replyBeforeTethers ? Some(run.reply(replyAt, request, laserReply(replyAt))) : None
      equal(early->Option.mapOr([], frame => frame.SessionFrame.alerts), [])
      let linked = laserTethers(run)
      equal(linked.alerts->Array.length, replyBeforeTethers ? 1 : 0)
      if !replyBeforeTethers {
        run.reply(replyAt, request, laserReply(replyAt))->ignore
      }
      let alert = at(run.session.alerts, 0)
      partial(
        alert,
        {
          "messageKey": "laserAssignment",
          "dueMs": dueMs,
          "severity": "info",
          "values": {"laser": "north", "side": "west", "partner": "Partner"},
        },
      )
      let (english, korean) = await Promise.all2((
        ContentRuntime.createI18n("en", entry.catalogs),
        ContentRuntime.createI18n("ko", entry.catalogs),
      ))
      let options: ContentRuntime.messageOptions = {values: ?renderValues(alert)}
      equal(
        translatedMessage(english, "laserAssignment", Some(options)),
        Some("N laser, W side, w/ Partner"),
      )
      equal(
        translatedMessage(korean, "laserAssignment", Some(options)),
        Some("북 레이저, 서쪽, 파트너: Partner"),
      )
    },
  )
)

check(
  "queen-eternal-ex",
  "uses log positions for all four lasers while discovery is pending and avoids a second call",
  () => {
    let run = driver()
    run.log(100.0, Input.cast("A013", boss, None, None))->ignore
    lasers->Array.forEachWithIndex(({id, x, y}, ordinal) => {
      let index = Int.toFloat(ordinal)
      run.log(200.0 +. index, position(id, x, y))->ignore
    })
    run.log(250.0, tether("010E", player, (at(lasers, 0) :> Input.actor)))->ignore
    run.log(260.0, tether("010E", player, (at(lasers, 0) :> Input.actor)))->ignore
    partial(
      laserTethers(run).alerts,
      [{"messageKey": "laserAssignment", "dueMs": 370.0, "values": {"partner": "Partner"}}],
    )
    equal(run.reply(500.0, run.request(None), laserReply(500.0)).alerts, [])
  },
)

check(
  "queen-eternal-ex",
  "leaves the laser direction unresolved when discovery is unavailable",
  () => {
    let run = driver()
    run.log(100.0, Input.cast("A013", boss, None, None))->ignore
    equal(laserTethers(run).alerts, [])
    partial(
      run.reply(500.0, run.request(None), PositionQuery.UnavailableReply({})).alerts,
      [{"messageKey": "laserUnknown", "dueMs": 500.0}],
    )
  },
)

check("queen-eternal-ex", "discards the previous scan when a new Coronation begins", () => {
  let run = driver()
  let cast = Input.cast("A013", boss, None, None)
  let previous = run.request(Some(run.log(100.0, cast)))
  let current = run.request(Some(run.log(200.0, cast)))
  equal(run.reply(250.0, previous, laserReply(250.0)).alerts, [])
  equal(laserTethers(run).alerts, [])
  partial(
    run.reply(500.0, current, laserReply(500.0)).alerts,
    [{"messageKey": "laserAssignment", "dueMs": 500.0}],
  )
})

check(
  "queen-eternal-ex",
  "uses a recent ice pillar position without querying and ignores other players' tethers",
  () => {
    let run = driver()
    run.log(100.0, position(icePillar.id, 95.0, 100.0))->ignore
    equal(run.log(200.0, tether("0039", icePillar, partner)).alerts, [])
    let outcome = run.log(300.0, tether("0039", icePillar, player))
    equal(outcome.positionRequests, [])
    partial(outcome.alerts, [{"messageKey": "iceTetherEast", "dueMs": 300.0}])
  },
)

check(
  "queen-eternal-ex",
  "queries the tethered ice pillar and calls the opposite side on reply",
  () => {
    let run = driver()
    run.log(100.0, tether("0039", icePillar, player))->ignore
    let request = run.request(None)
    partial(request, {"actorIds": [icePillar.id], "timeoutMs": 750.0})
    let result = run.reply(
      300.0,
      request,
      PositionQuery.Positions({
        positions: [{actorId: icePillar.id, x: 105.0, y: 100.0, sampledAtMs: 280.0}],
      }),
    )
    partial(result.alerts, [{"messageKey": "iceTetherWest", "dueMs": 300.0}])
  },
)

check(
  "queen-eternal-ex",
  "falls back after an ice pillar query times out and cancels a pending query on wipe",
  () => {
    let run = driver()
    run.log(100.0, tether("0039", icePillar, player))->ignore
    equal(run.tick(849.0).alerts, [])
    partial(run.tick(850.0).alerts, [{"messageKey": "iceTetherUnknown", "dueMs": 850.0}])
    run.log(1000.0, tether("0039", icePillar, player))->ignore
    run.log(1100.0, wipe)->ignore
    equal(run.tick(1800.0).alerts, [])
  },
)

checkAsync(
  "queen-eternal-ex",
  "keeps the wind advice at 500 ms and uses a debuff received during that delay",
  async () => {
    let run = driver()
    run.log(100.0, Input.cast("A019", boss, None, None))->ignore
    equal(run.log(200.0, Input.cast("A01E", boss, None, None)).alerts, [])
    run.log(400.0, Input.gain("105E", boss, player, None, None))->ignore
    equal(run.tick(699.0).alerts, [])
    let alert = at(run.tick(700.0).alerts, 0)
    partial(
      alert,
      {
        "messageKey": "windForce",
        "dueMs": 700.0,
        "durationMs": 13300.0,
        "values": {"sequence": "rightLeft", "knockback": "right"},
      },
    )
    let i18n = await ContentRuntime.createI18n("ko", entry.catalogs)
    equal(
      translatedMessage(i18n, "windForce", Some({values: ?renderValues(alert)})),
      Some("선 끊기 => 오른쪽 => 왼쪽 => 오른쪽 넉백"),
    )
  },
)

[
  {
    "target": player,
    "key": "flareThenDorito",
    "en": "Flare Marker Spread => Dorito Stack",
    "ko": "플레어 징 산개 => 징끼리 모이기",
  },
  {
    "target": partner,
    "key": "stackThenDorito",
    "en": "Stack => Dorito Stack",
    "ko": "쉐어 => 징끼리 모이기",
  },
]->Array.forEach(sample => {
  let target = sample["target"]
  let key = sample["key"]
  let en = sample["en"]
  let ko = sample["ko"]
  checkAsync(
    "queen-eternal-ex",
    `keeps ${Driver.text(key)} one second after the Authority assignment`,
    async () => {
      let run = driver()
      run.log(100.0, Input.cast("A041", boss, None, None))->ignore
      run.log(200.0, Input.gain("105A", boss, target, None, None))->ignore
      equal(run.tick(1199.0).alerts, [])
      partial(run.tick(1200.0).alerts, [{"messageKey": key, "dueMs": 1200.0}])
      let locale = await ContentRuntime.createI18n("en", entry.catalogs)
      equal(translatedMessage(locale, key, Some({language: "en"})), Some(en))
      equal(translatedMessage(locale, key, Some({language: "ko"})), Some(ko))
    },
  )
})

check(
  "queen-eternal-ex",
  "preserves the two Radical Shift platform candidates and correctly selects the rotation",
  () => {
    let run = driver()
    run.log(100.0, "257 101:00000000:00020001:09:00:0000")->ignore
    run.log(200.0, "257 101:00000000:00200010:0B:00:0000")->ignore
    partial(
      run.log(300.0, "257 101:00000000:08000400:0C:00:0000").alerts,
      [{"messageKey": "platformThenSpread", "dueMs": 300.0, "values": {"platform": "wind"}}],
    )
    partial(
      run.log(400.0, "257 101:00000000:01000080:0C:00:0000").alerts,
      [{"messageKey": "platformThenSpread", "dueMs": 400.0, "values": {"platform": "ice"}}],
    )
  },
)
