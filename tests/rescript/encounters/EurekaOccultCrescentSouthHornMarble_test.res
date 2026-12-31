open FieldContentScenario
let registration = registration("dt-eureka-occult-crescent-south-horn")
let southHorn = registration
let dragon: Input.actor = {id: "40000001", name: "Marble Dragon"}
let local: Input.actor = {id: "10000009", name: "Player"}
let cross = (id, x, y) =>
  `261 105:Add:${id}:BNpcID:${Driver.text(hex(2014547.0))}:PosX:${Driver.text(
      x,
    )}:PosY:${Driver.text(y)}:PosZ:0`
let mark = (marker, id) => `TargetIcon 1B:${id}:Player:0000:0000:${marker}:0000:0000:0000`
let enter = (~strategy="cross", ~withSeal=true, ()) => {
  let run = createDriver(
    southHorn,
    "marble-mechanics",
    Some("en"),
    Some(dict{"dt-eureka-occult-crescent-south-horn.imitationRainStrategy": strategy}),
  )
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4E4")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "playerId": local.id,
      "playerName": local.name,
      "elapsedMs": 0.0,
      "job": 19.0,
    }),
  )->ignore
  if withSeal {
    run.log(100.0, "SystemLogMessage 29:00:7DC:00:1452:00")->ignore
  }
  run
}
check(
  "occult-crescent-south-horn-marble",
  "announces raw cross positions at 500 ms and chooses the 6.3-second directional bait cue",
  () => {
    let run = enter()
    run.log(1000.0, Input.action("7687", dragon, None))->ignore
    run.log(1030.0, cross("40000300", -343.0, 141.0))->ignore
    run.log(1050.0, cross("40000301", -331.0, 173.0))->ignore
    equal(run.log(1100.0, Input.action("7797", dragon, None)).positionRequests, [])
    equal(run.tick(1599.0).alerts, [])
    partial(
      run.tick(1600.0).alerts,
      [{"messageKey": "marbleRainLater", "dueMs": 1600.0, "values": {"side": "E"}}],
    )
    equal(run.tick(19099.0).alerts, [])
    partial(run.tick(19100.0).alerts, [{"messageKey": "marbleBaitThen.E", "dueMs": 19100.0}])
    partial(
      run.log(21800.0, Input.cast("77C1", dragon, None, None)).alerts,
      [{"messageKey": "marbleSide.E", "dueMs": 21800.0}],
    )
  },
)

check(
  "occult-crescent-south-horn-marble",
  "uses a wall icicle instead of a cross query for the ice strategy",
  () => {
    let run = enter(~strategy="ice", ())
    run.log(1000.0, Input.action("7687", dragon, None))->ignore
    equal(run.log(1100.0, Input.action("7797", dragon, None)).positionRequests, [])
    run.log(1200.0, "263 107:40000200:75E4:-354:153:0:0")->ignore
    partial(
      run.log(1400.0, Input.cast("77C1", dragon, None, None)).alerts,
      [{"messageKey": "marbleSide.W", "dueMs": 1400.0}],
    )
  },
)

checkAsync(
  "occult-crescent-south-horn-marble",
  "queries Icewind after the original 5.7 seconds and combines the direction with the cross pattern",
  async () => {
    let run = enter()
    run.log(200.0, Input.action("7687", dragon, None))->ignore
    run.log(1300.0, Input.action("7687", dragon, None))->ignore
    run.log(1320.0, cross("40000300", -321.0, 141.0))->ignore
    run.log(1340.0, cross("40000301", -353.0, 173.0))->ignore
    run.log(1360.0, cross("40000302", -337.0, 157.0))->ignore
    run.log(1400.0, Input.action("7797", dragon, None))->ignore
    partial(run.tick(1900.0).alerts, [{"messageKey": "marbleSide.W"}])
    let actor = "40000400"
    run.log(
      2000.0,
      `AddCombatant 03:${actor}:Icewind:00:100:0000:00::0:0:30460:30460:10000:10000:0:0:-362:157:0:1.95`,
    )->ignore
    equal(run.tick(7699.0).positionRequests, [])
    let request = run.request(Some(run.tick(7700.0)))
    partial(request, {"actorIds": [actor], "required": ["heading"]})
    let alert = at(
      run.reply(
        7760.0,
        request,
        PositionQuery.Positions({
          positions: [
            {actorId: actor, sampledAtMs: 7750.0, x: -362.0, y: 157.0, heading: Math.Constants.pi},
          ],
        }),
      ).alerts,
      0,
    )
    partial(
      alert,
      {"messageKey": "twisterRain2WithOrder", "values": {"order": "circles", "turn": "clockwise"}},
    )
    let i18n = await ContentRuntime.createI18n("ko", southHorn.catalogs)
    equal(
      translatedMessage(i18n, alert.messageKey, Some({values: ?renderValues(alert)})),
      Some("원 먼저 + 시계방향"),
    )
  },
)

check(
  "occult-crescent-south-horn-marble",
  "uses the dive direction for both tower sets and clears it after impact",
  () => {
    let run = enter()
    let startsDive = Input.action("7795", dragon, None)->String.split("|")
    startsDive->Array.setUnsafe(40, "-337")
    startsDive->Array.setUnsafe(41, "157")
    let request = run.request(Some(run.log(200.0, startsDive->Array.join("|"))))
    partial(
      run.reply(
        300.0,
        request,
        PositionQuery.Positions({
          positions: [{actorId: dragon.id, sampledAtMs: 250.0, x: -337.0, y: 135.0}],
        }),
      ).alerts,
      [{"messageKey": "marbleDiveAxisThenTowers", "values": {"first": "N", "second": "S"}}],
    )
    run.log(400.0, Input.cast("93BB", dragon, None, None))->ignore
    partial(
      run.tick(1900.0).alerts,
      [{"messageKey": "marbleAxisThenTowers", "values": {"towers": "intercardinal"}}],
    )
    run.log(
      2000.0,
      Input.cast("7614", dragon, None, None)->String.replace(":1.50:", ":0.70:"),
    )->ignore
    run.log(2480.0, Input.action("7615", dragon, None))->ignore
    partial(run.tick(2700.0).alerts, [{"messageKey": "marbleTowerGroup.intercardinal"}])
    partial(
      run.log(3500.0, "263 107:40000400:A716:-331:148:0:0").alerts,
      [{"messageKey": "marbleTowerLayout.vertical"}],
    )
  },
)

check(
  "occult-crescent-south-horn-marble",
  "recovers the rain number at the unique add transition or Wicked Water",
  () => {
    let run = enter(~strategy="cross", ~withSeal=false, ())
    run.log(1000.0, Input.action("7687", dragon, None))->ignore
    partial(
      run.session.sharedState->Option.flatMap(state => state->Dict.get("marble")),
      {"rain": Null.null},
    )
    run.log(3000.0, Input.action("76D3", dragon, None))->ignore
    run.log(5000.0, Input.action("7687", dragon, None))->ignore
    partial(
      run.session.sharedState->Option.flatMap(state => state->Dict.get("marble")),
      {"rain": 3.0},
    )
    run.log(10000.0, Input.cast("77E7", dragon, None, None))->ignore
    run.log(12000.0, Input.action("7687", dragon, None))->ignore
    partial(
      run.session.sharedState->Option.flatMap(state => state->Dict.get("marble")),
      {"rain": 5.0},
    )
  },
)

check(
  "occult-crescent-south-horn-marble",
  "recovers the Wicked Water schedule when its cast packet was missed",
  () => {
    let run = enter(~strategy="cross", ~withSeal=false, ())
    run.log(1000.0, Input.action("77E7", dragon, None))->ignore
    equal(observedPhase(run.session), Some("marble-dragon/adds"))
    equal(remaining(run, "/imitation-rain-507258"), Some(2100.0))
    run.log(3100.0, Input.action("7687", dragon, None))->ignore
    partial(
      run.session.sharedState->Option.flatMap(state => state->Dict.get("marble")),
      {"rain": 5.0},
    )
  },
)

check(
  "occult-crescent-south-horn-marble",
  "recognizes the sixth distinct Dread Deluge target",
  () => {
    let run = enter()
    equal(run.log(200.0, mark("00DA", local.id)).alerts, [])
    run.log(6000.0, Input.cast("77F1", dragon, None, None))->ignore
    ["10000001", "10000002", "10000003", "10000004", "10000005"]->Array.forEachWithIndex((
      id,
      ordinal,
    ) => {
      let index = Int.toFloat(ordinal)
      equal(run.log(6200.0 +. index, mark("00DA", id)).alerts, [])
    })
    partial(run.log(6210.0, mark("00DA", local.id)).alerts, [{"messageKey": "marbleDelugeSelf"}])
  },
)

check(
  "occult-crescent-south-horn-marble",
  "keeps the 20-second Wicked Water reminder for the marked player",
  () => {
    let run = enter(~strategy="cross", ~withSeal=false, ())
    run.log(1000.0, Input.cast("77E7", dragon, None, None))->ignore
    partial(
      run.log(1100.0, mark("0017", local.id)).alerts,
      [{"messageKey": "marbleWickedWater", "durationMs": 20000.0}],
    )
    equal(run.tick(21099.0).alerts, [])
    partial(run.tick(21100.0).alerts, [{"messageKey": "marbleTakeIceHit", "dueMs": 21100.0}])
  },
)

check(
  "occult-crescent-south-horn-marble",
  "uses Rain 6's rotation through Rain 7 and reverses the axis after towers",
  () => {
    let run = enter(~strategy="cross", ~withSeal=false, ())
    run.log(200.0, Input.cast("77E7", dragon, None, None))->ignore
    run.log(300.0, Input.action("7687", dragon, None))->ignore
    run.log(1400.0, Input.action("7687", dragon, None))->ignore
    run.log(1420.0, cross("40000300", -337.0, 135.0))->ignore
    run.log(1430.0, cross("40000301", -337.0, 179.0))->ignore
    run.log(1450.0, Input.action("7797", dragon, None))->ignore
    let actor = "40000400"
    run.log(
      2000.0,
      `AddCombatant 03:${actor}:Icewind:00:100:0000:00::0:0:30460:30460:10000:10000:0:0:-354.5:174.5:0:1.95`,
    )->ignore
    let request = run.request(Some(run.tick(7700.0)))
    partial(
      run.reply(
        7750.0,
        request,
        PositionQuery.Positions({
          positions: [
            {
              actorId: actor,
              sampledAtMs: 7730.0,
              x: -354.5,
              y: 174.5,
              heading: -3.0 *. Math.Constants.pi /. 4.0,
            },
          ],
        }),
      ).alerts,
      [
        {
          "messageKey": "twisterRain6WithOrder",
          "values": {"order": "circles", "turn": "clockwise", "axis": "northSouth"},
        },
      ],
    )
    partial(
      run.log(8000.0, Input.cast("77C1", dragon, None, None)).alerts,
      [{"messageKey": "marbleSide.northSouth"}],
    )
    partial(
      run.log(8100.0, "263 107:40000400:A716:-331:148:0:0").alerts,
      [
        {
          "messageKey": "marbleTowersThenAxis",
          "values": {"arrangement": "vertical", "axis": "eastWest"},
        },
      ],
    )
    run.log(8400.0, Input.cast("7615", dragon, None, None))->ignore
    partial(run.tick(9900.0).alerts, [{"messageKey": "marbleAxis.eastWest"}])
    run.log(10500.0, Input.action("7687", dragon, None))->ignore
    run.log(10520.0, cross("40000310", -359.0, 157.0))->ignore
    run.log(10530.0, cross("40000311", -315.0, 157.0))->ignore
    run.log(10600.0, Input.action("7797", dragon, None))->ignore
    partial(run.tick(11100.0).alerts, [{"messageKey": "twisterOrder.crosses"}])
  },
)

check(
  "occult-crescent-south-horn-marble",
  "a delayed Deluge hit cannot clear the next six marks",
  () => {
    let run = enter()
    run.log(100.0, Input.cast("77F1", dragon, None, None))->ignore
    let prior = Input.action("77F0", dragon, None)
    run.log(200.0, prior)->ignore
    ["10000001", "10000002", "10000003", "10000004", "10000005"]->Array.forEach(id =>
      equal(run.log(300.0, mark("00DA", id)).alerts, [])
    )
    run.log(400.0, prior)->ignore
    partial(run.log(500.0, mark("00DA", local.id)).alerts, [{"messageKey": "marbleDelugeSelf"}])
  },
)

check(
  "occult-crescent-south-horn-marble",
  "late Wicked Water cannot rewind observed Rain 5",
  () => {
    let run = enter(~withSeal=false, ())
    run.log(1000.0, Input.cast("77E7", dragon, None, None))->ignore
    run.log(9000.0, Input.action("7687", dragon, None))->ignore
    run.log(9100.0, Input.action("77E7", dragon, None))->ignore
    partial(
      run.session.sharedState->Option.flatMap(state => state->Dict.get("marble")),
      {"rain": 5.0},
    )
  },
)

check(
  "occult-crescent-south-horn-marble",
  "overlapping second-rain casts lock their volley but read the late cross pattern",
  () => {
    let run = enter()
    run.log(1000.0, Input.action("7687", dragon, None))->ignore
    run.log(3000.0, Input.action("7687", dragon, None))->ignore
    let blizzard = "StartsCasting 14:40000001:Marble Dragon:7614:Blizzard:E0000000::1.50:-353:141:0:0"
    run.log(4000.0, blizzard)->ignore
    run.log(4100.0, blizzard)->ignore
    run.log(5100.0, blizzard)->ignore
    partial(run.tick(5500.0).alerts, [{"messageKey": "global.dirESE"}])
    run.log(5890.0, cross("40000300", -353.0, 141.0))->ignore
    run.log(5900.0, cross("40000301", -321.0, 173.0))->ignore
    run.log(5910.0, cross("40000302", -337.0, 157.0))->ignore
    run.log(6000.0, Input.action("7797", dragon, None))->ignore
    run.log(6200.0, blizzard)->ignore
    partial(run.tick(6500.0).alerts, [{"messageKey": "marbleSide.E"}])
    partial(run.tick(6600.0).alerts, [{"messageKey": "marbleSide.E"}])
    partial(run.tick(7700.0).alerts, [{"messageKey": "marbleAvoidTwister"}])
  },
)

check(
  "occult-crescent-south-horn-marble",
  "a circle reverses the first dodge and gives no second side call",
  () => {
    let run = enter()
    run.log(1000.0, Input.action("7687", dragon, None))->ignore
    run.log(3000.0, Input.action("7687", dragon, None))->ignore
    let circle = "StartsCasting 14:40000001:Marble Dragon:7602:Blizzard:E0000000::1.50:-353:141:0:0"
    run.log(4000.0, circle)->ignore
    run.log(5100.0, circle)->ignore
    partial(run.tick(5500.0).alerts, [{"messageKey": "global.dirWSW"}])
    equal(run.tick(6600.0).alerts, [])
  },
)

check(
  "occult-crescent-south-horn-marble",
  "a shorter second blizzard resolves first without replacing the original cast position",
  () => {
    let run = enter()
    run.log(1000.0, Input.action("7687", dragon, None))->ignore
    run.log(3000.0, Input.action("7687", dragon, None))->ignore
    run.log(
      4000.0,
      "StartsCasting 14:40000001:Marble Dragon:7614:Blizzard:E0000000::2.90:-353:141:0:0",
    )->ignore
    run.log(
      5100.0,
      "StartsCasting 14:40000001:Marble Dragon:7614:Blizzard:E0000000::0.50:-321:141:0:0",
    )->ignore
    equal(run.tick(5599.0).alerts, [])
    partial(run.tick(5600.0).alerts, [{"messageKey": "marbleAxis.eastWest", "dueMs": 5600.0}])
    equal(run.tick(6899.0).alerts, [])
    partial(run.tick(6900.0).alerts, [{"messageKey": "global.dirESE", "dueMs": 6900.0}])
  },
)

check(
  "occult-crescent-south-horn-marble",
  "a cross exactly one second after the preceding rain's volley starts the new dodge sequence",
  () => {
    let run = enter()
    let cast = "StartsCasting 14:40000001:Marble Dragon:7614:Blizzard:E0000000::1.50:-353:141:0:0"
    run.log(1000.0, Input.action("7687", dragon, None))->ignore
    run.log(3000.0, cast)->ignore
    run.log(3700.0, Input.action("7687", dragon, None))->ignore
    run.log(4000.0, cast)->ignore
    equal(run.tick(5499.0).alerts, [])
    partial(run.tick(5500.0).alerts, [{"messageKey": "global.dirESE", "dueMs": 5500.0}])
    equal(run.failures, [])
  },
)
