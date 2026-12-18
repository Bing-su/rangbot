open EncounterTimelineScenario
let registration = registration("dt-ultimate-futures-rewritten")
let futures = registration
let oracle: Input.actor = {id: "40000001", name: "Oracle of Darkness"}
let frost: Input.actor = {id: "40000002", name: "Usurper of Frost"}
let player: Input.actor = {id: "10000001", name: "Player"}
let partner: Input.actor = {id: "10000002", name: "Partner"}
let otherPlayers = Array.fromInitializer(~length=Int.fromFloat(6.0), ordinal => {
  let i = Int.toFloat(ordinal)
  ({id: "1000000" ++ Driver.text(i +. 3.0), name: "Member" ++ Driver.text(i +. 3.0)}: Input.actor)
})
let setting = name => "dt-ultimate-futures-rewritten." ++ name
let enter = (~options=dict{}, ~job=34.0, ()) => {
  let run = createDriver(futures, "fru-oracle", Some("en"), Some(options))
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4D6")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": job,
    }),
  )->ignore
  run
}
let hourglass = (id, x, y) =>
  `AddCombatant 03:${id}:Hourglass:00:64:0000:00::0:17832:1:1:0:0:0:0:${Driver.text(
      x,
    )}:${Driver.text(y)}:0:0`
let yellow = id =>
  `Tether 23:${id}:Hourglass:${Driver.text(oracle.id)}:${Driver.text(
      oracle.name,
    )}:0000:0000:0086:00000000:0000:0000`
let apocActor = (id, x, y, heading) =>
  `261 105:Add:${id}:BNpcID:1EB0FF:PosX:${Driver.text(x)}:PosY:${Driver.text(
      y,
    )}:Heading:${Driver.text(heading)}`
let gain = (effect, target: Input.actor, seconds) =>
  Input.gain(effect, oracle, target, Some("00"), Some(seconds))
let targetedAction = (id, x) => {
  let fields = Input.action(id, oracle, None)->String.split("|")
  fields->Array.setUnsafe(6, player.id)
  fields->Array.setUnsafe(7, player.name)
  fields->Array.setUnsafe(30, Driver.text(x))
  fields->Array.setUnsafe(31, "100")
  fields->Array.join("|")
}
check(
  "futures-rewritten-oracle",
  "recovers Hell's Judgment if the crystal transition was missed",
  () => {
    let run = enter()
    run.log(100.0, Input.action("9D49", oracle, None))->ignore
    equal(
      timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("p3/fight"),
    )
    partial(
      EncounterScenario.at(run.upcoming(), 0),
      {"id": "p3/fight/hell-s-judgment-5183", "remainingMs": 0.0},
    )
    run.log(200.0, Input.cast("9D4A", oracle, None, None))->ignore
    equal(run.tick(4199.0).alerts, [])
    partial(run.tick(4200.0).alerts, [{"messageKey": "global.bigAoe", "dueMs": 4200.0}])
  },
)

checkAsync(
  "futures-rewritten-oracle",
  "keeps all six Relativity offsets and takes a unique Y from out-of-order evidence",
  async () => {
    let run = enter()
    run.log(100.0, Input.action("9D49", oracle, None))->ignore
    run.log(450.0, gain("997", player, 11.0))->ignore
    run.log(500.0, gain("9A0", player, 42.0))->ignore
    run.log(525.0, gain("9A0", player, 42.0))->ignore
    run.log(900.0, yellow("40000011"))->ignore
    run.log(920.0, hourglass("40000011", 85.0, 85.0))->ignore
    run.log(930.0, yellow("40000011"))->ignore
    run.log(950.0, hourglass("40000012", 115.0, 85.0))->ignore
    run.log(975.0, yellow("40000012"))->ignore
    run.log(1000.0, hourglass("40000013", 100.0, 115.0))->ignore
    run.log(1050.0, yellow("40000013"))->ignore
    equal(run.tick(4499.0).alerts, [])
    let first = EncounterScenario.at(run.tick(4500.0).alerts, 0)
    partial(
      first,
      {
        "messageKey": "relativityAssignedPair",
        "values": {"first": "SE", "second": "SW", "action": "fire"},
        "durationMs": 7000.0,
      },
    )
    let grab = atMs => EncounterScenario.at(run.tick(atMs).alerts, 0)
    let rewind = grab(11500.0)
    let secondStack = grab(16500.0)
    let bait = grab(21500.0)
    let thirdStack = grab(26500.0)
    let avoid = grab(31500.0)
    partial(
      [rewind, secondStack, bait, thirdStack, avoid],
      [
        Replay.raw({
          "messageKey": "relativityQualifiedPair",
          "dueMs": 11500.0,
          "values": {"action": "rewind", "qualifier": "outside"},
        }),
        Replay.raw({
          "messageKey": "relativityMiddle",
          "dueMs": 16500.0,
          "values": {"action": "stack"},
        }),
        Replay.raw({
          "messageKey": "relativityAssignedPair",
          "dueMs": 21500.0,
          "values": {"action": "bait"},
        }),
        Replay.raw({
          "messageKey": "relativityMiddle",
          "dueMs": 26500.0,
          "values": {"action": "stack"},
        }),
        Replay.raw({
          "messageKey": "relativityMiddle",
          "dueMs": 31500.0,
          "values": {"action": "avoid"},
        }),
      ],
    )
    let ko = await ContentRuntime.createI18n("ko", futures.catalogs)
    equal(
      translatedMessage(ko, "relativityAssignedPair", Some({values: ?renderValues(first)})),
      Some("불 - 산개 (남동 또는 남서)"),
    )
  },
)

check(
  "futures-rewritten-oracle",
  "names a role-matched Relativity partner after eight distinct applications",
  () => {
    let run = enter()
    run.log(100.0, Input.action("9D49", oracle, None))->ignore
    run.log(
      200.0,
      "AddCombatant 03:10000002:Partner:22:64:0000:00::0:0:1:1:0:0:0:0:100:100:0:0",
    )->ignore
    run.log(300.0, gain("997", player, 11.0))->ignore
    run.log(310.0, gain("997", player, 11.0))->ignore
    run.log(320.0, gain("997", partner, 11.0))->ignore
    let frames =
      otherPlayers->Array.mapWithIndex((other, index) =>
        run.log(330.0 +. Int.toFloat(index), gain("997", other, 21.0))
      )
    equal(frames->Array.slice(~start=0, ~end=-1)->Array.flatMap(({alerts}) => alerts), [])
    partial(
      frames->Array.last->Option.getOrThrow->(frame => frame.SessionFrame.alerts),
      [{"messageKey": "relativityDebuffPartner", "values": {"other": "Partner"}}],
    )
  },
)

check(
  "futures-rewritten-oracle",
  "keeps the non-directional strategy and cancels unneeded Return advice on mechanic exit",
  () => {
    let run = enter(~options=dict{"dt-ultimate-futures-rewritten.apoc": "none"}, ())
    run.log(100.0, Input.action("9D49", oracle, None))->ignore
    run.log(400.0, gain("997", player, 11.0))->ignore
    run.log(500.0, gain("9A0", player, 42.0))->ignore
    partial(
      run.tick(4500.0).alerts,
      [{"messageKey": "relativityActionOnly", "values": {"action": "fire"}}],
    )
    run.log(5500.0, gain("994", player, 10.0))->ignore
    equal(run.tick(11499.0).alerts, [])
    partial(
      run.tick(11500.0).alerts,
      [
        Replay.raw({"messageKey": "relativityActionOnly", "dueMs": 11500.0}),
        Replay.raw({"messageKey": "lookAway", "dueMs": 11500.0, "countdownMs": 4000.0}),
      ],
    )
    run.log(12000.0, Input.cast("9D4D", oracle, None, None))->ignore
    equal(run.tick(16500.0).alerts, [])
    run.log(17000.0, Input.action("9D49", oracle, None))->ignore
    run.log(18000.0, gain("9A0", player, 42.0))->ignore
    equal(run.tick(22000.0).alerts, [])
  },
)

[
  ("dpsNE-CW", "apocSafeSide", Replay.raw({"safe": "SE", "toward": "E"})),
  (
    "none",
    "apocSafeBoth",
    Replay.raw({"first": "SE", "second": "NW", "towardFirst": "E", "towardSecond": "W"}),
  ),
]->Array.forEach(((apoc, key, values)) =>
  check(
    "futures-rewritten-oracle",
    `shows the Apocalypse preview and paired lean direction for ${Driver.text(apoc)}`,
    () => {
      let run = enter(~options=dict{"dt-ultimate-futures-rewritten.apoc": apoc}, ())
      run.log(100.0, Input.cast("9D4D", oracle, None, None))->ignore
      run.log(200.0, apocActor("40000021", 100.0, 100.0, CompassGeometry.pi))->ignore
      run.log(210.0, apocActor("40000022", 110.0, 100.0, CompassGeometry.pi /. 4.0))->ignore
      equal(run.tick(1099.0).alerts, [])
      let preview = EncounterScenario.at(run.tick(1100.0).alerts, 0)
      partial(
        preview,
        {
          "messageKey": "apocPreview",
          "durationMs": 8200.0,
          "values": {"first": "SE", "second": "NW"},
        },
      )
      equal(preview.speechKey, None)
      equal(run.tick(9399.0).alerts, [])
      partial(
        run.tick(9400.0).alerts,
        [{"messageKey": key, "durationMs": 11000.0, "values": values}],
      )
    },
  )
)

check(
  "futures-rewritten-oracle",
  "uses a fresh local position to detect swapping sides at only the first Water stack",
  () => {
    let run = enter(~options=dict{}, ~job=19.0, ())
    run.log(100.0, Input.cast("9D4D", oracle, None, None))->ignore
    let request = run.request(Some(run.log(200.0, gain("99D", player, 10.0))))
    run.reply(
      250.0,
      request,
      PositionQuery.Positions({
        positions: [{actorId: player.id, sampledAtMs: 225.0, x: 110.0, y: 100.0}],
      }),
    )->ignore
    partial(run.tick(6200.0).alerts, [{"messageKey": "apocStackThenSpread", "durationMs": 3500.0}])
    partial(run.tick(10000.0).alerts, [{"messageKey": "global.spread", "durationMs": 2000.0}])
    run.log(10200.0, targetedAction("9D4F", 90.0))->ignore
    run.log(15000.0, targetedAction("9D4F", 110.0))->ignore
    run.log(16000.0, Input.action("9D52", oracle, None))->ignore
    partial(run.tick(17000.0).alerts, [{"messageKey": "apocStacksSwapped"}])
    partial(
      run.log(18000.0, Input.action("9CF5", oracle, None)).alerts,
      [{"messageKey": "apocKnockbackSwapped", "durationMs": 7000.0}],
    )
  },
)

[(true, ["apocWater"]), (false, [])]->Array.forEach(((roster, expected)) =>
  check(
    "futures-rewritten-oracle",
    `uses a complete membership list to infer No Debuff (${Driver.text(roster)})`,
    () => {
      let run = enter()
      if roster {
        run.log(
          20.0,
          `PartyList 0B:8:${Driver.text(
              [player, partner]
              ->Array.concat(otherPlayers)
              ->Array.map(({id}) => id)
              ->Array.join(":"),
            )}`,
        )->ignore
      }
      run.log(100.0, Input.cast("9D4D", oracle, None, None))->ignore
      otherPlayers->Array.forEachWithIndex(
        (other, ordinal) => {
          let i = Int.toFloat(ordinal)
          run.log(200.0 +. i, gain("99D", other, i < 2.0 ? 10.0 : 29.0))->ignore
        },
      )
      equal(run.alerts->Array.map(({messageKey}) => messageKey), expected)
    },
  )
)

check(
  "futures-rewritten-oracle",
  "cancels an Apocalypse query and queued position warnings when Materialization arrives",
  () => {
    let run = enter()
    run.log(100.0, Input.cast("9D4D", oracle, None, None))->ignore
    let request = run.request(Some(run.log(200.0, gain("99D", player, 10.0))))
    run.log(275.0, apocActor("40000021", 100.0, 100.0, CompassGeometry.pi))->ignore
    run.log(280.0, apocActor("40000022", 110.0, 100.0, CompassGeometry.pi /. 4.0))->ignore
    run.log(300.0, Input.cast("9D36", frost, None, None))->ignore
    equal(
      run.reply(
        400.0,
        request,
        PositionQuery.Positions({
          positions: [{actorId: player.id, sampledAtMs: 350.0, x: 110.0, y: 100.0}],
        }),
      ).alerts,
      [],
    )
    equal(run.tick(15000.0).alerts, [])
  },
)

check("futures-rewritten-oracle", "moves the gaze on refresh and skips a removed gaze", () => {
  let run = enter()
  run.log(100.0, Input.action("9D49", oracle, None))->ignore
  run.log(200.0, gain("994", player, 10.0))->ignore
  run.log(1200.0, gain("994", player, 10.0))->ignore
  equal(run.tick(6200.0).alerts->Array.filter(alert => alert.messageKey == "lookAway"), [])
  partial(run.tick(7200.0).alerts, [{"messageKey": "lookAway", "dueMs": 7200.0}])
  run.log(12500.0, gain("994", player, 10.0))->ignore
  run.log(
    13000.0,
    "StatusRemove 1E:994:Effect:0.00:40000001:Oracle of Darkness:10000001:Player:00:50000:50000",
  )->ignore
  equal(run.tick(18500.0).alerts->Array.filter(alert => alert.messageKey == "lookAway"), [])
})
