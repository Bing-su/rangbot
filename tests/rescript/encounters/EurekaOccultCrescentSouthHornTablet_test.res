open FieldContentScenario
type launchCase = {marked: bool, message: string, dueMs: float, durationMs: float}
let entry = registration("dt-eureka-occult-crescent-south-horn")
let southHorn = entry
let player: Input.actor = {id: "10000001", name: "Player"}
let tablet: Input.actor = {id: "40000001", name: "Demon Tablet"}
let marker = (id, target: Input.actor) =>
  `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
      target.name,
    )}:0000:0000:${id}:0000:0000:0000`
let pull = (~language="en", ~options=dict{}, ()) => {
  let run = createDriver(southHorn, "demon-tablet", Some(language), Some(options))
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4E4")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": 24.0,
    }),
  )->ignore
  run.log(100.0, "SystemLogMessage 29:00:7DC:00:1450:00")->ignore
  run
}
let cast = (id, seconds, ~heading="0", ~boss=tablet, ()) => {
  `StartsCasting 14:${Driver.text(boss.id)}:${Driver.text(
      boss.name,
    )}:${id}:Action:E0000000::${Driver.text(seconds)}:0:0:0:${Driver.text(heading)}`
}
let spawn = (id, npc, x, y) => {
  `261 105:Add:${id}:BNpcID:${Driver.text(hex(npc))}:PosX:${Driver.text(x)}:PosY:${Driver.text(
      y,
    )}:PosZ:0`
}
[
  ("en", "Demon Tablet", "In => Knockback"),
  ("ko", "악마의 석판", "안 => 넉백"),
]->Array.forEach(((language, name, text)) =>
  checkAsync(
    "occult-crescent-south-horn-tablet",
    `warns in ${language} on the ray and announces knockback six seconds before impact`,
    async () => {
      let run = pull(~language, ())
      let first = run.log(1000.0, cast("A2F4", 10.0, ~heading="0", ~boss={...tablet, name}, ()))
      partial(first.alerts, [{"messageKey": "tabletMovement.inKnockback", "dueMs": 1000.0}])
      let i18n = await ContentRuntime.createI18n(language, southHorn.catalogs)
      equal(translated(i18n, "tabletMovement.inKnockback", None), Some(text))
      equal(run.tick(4999.0).alerts, [])
      partial(run.tick(5000.0).alerts, [{"messageKey": "global.knockback", "dueMs": 5000.0}])
    },
  )
)

check(
  "occult-crescent-south-horn-tablet",
  "waits for three unique Chisel marks and clears them at the hit",
  () => {
    let run = pull()
    let second: Input.actor = {id: "10000002", name: "Second"}
    let third: Input.actor = {id: "10000003", name: "Third"}
    run.log(500.0, marker("01F1", player))->ignore
    run.log(600.0, marker("01F1", player))->ignore
    equal(run.log(700.0, marker("01F1", second)).alerts, [])
    partial(
      run.log(800.0, marker("01F1", third)).alerts,
      [{"messageKey": "global.tankBusterOnYou", "dueMs": 800.0}],
    )
    run.log(900.0, Input.action("A308", tablet, None))->ignore
    run.log(1200.0, marker("01F1", second))->ignore
    run.log(1300.0, marker("01F1", third))->ignore
    partial(
      run.log(1400.0, marker("01F1", {id: "10000004", name: "Fourth"})).alerts,
      [
        {
          "messageKey": "chiselTargets",
          "values": {"first": "Second", "second": "Third", "third": "Fourth"},
        },
      ],
    )
  },
)

[
  ("none", "leftThenBehind", "rightBehind"),
  ("optimization", "global.goLeft", "leftAround"),
]->Array.forEach(((strategy, first, second)) =>
  check(
    "occult-crescent-south-horn-tablet",
    `honors the ${strategy} strategy after observing the first platform`,
    () => {
      let run = pull(
        ~language="en",
        ~options=dict{"dt-eureka-occult-crescent-south-horn.demonTabletRotation": strategy},
        (),
      )
      run.log(900.0, spawn(player.id, 0.0, 700.0, 352.0))->ignore
      partial(
        run.log(1000.0, cast("A301", 5.0, ~heading="3.14159", ())).alerts,
        [{"messageKey": first, "dueMs": 1000.0}],
      )
      partial(
        run.log(13200.0, cast("A302", 5.0, ())).alerts,
        [{"messageKey": second, "dueMs": 13200.0}],
      )
      equal(run.failures, [])
    },
  )
)

checkAsync(
  "occult-crescent-south-horn-tablet",
  "uses the meteor spawn and local status at the 500ms deadline without waiting for a query reply",
  async () => {
    let run = pull(~language="ko", ())
    let demon: Input.actor = {...tablet, name: "악마의 석판"}
    run.log(900.0, spawn("40000200", 2014582.0, 700.0, 349.0))->ignore
    let observed = run.log(1000.0, cast("A2E4", 10.0, ~heading="0", ~boss=demon, ()))
    equal(observed.positionRequests, [])
    run.log(1100.0, Input.gain("1102", demon, player, None, None))->ignore
    equal(run.tick(1499.0).alerts, [])
    let alert = at(run.tick(1500.0).alerts, 0)
    partial(
      alert,
      {
        "messageKey": "meteorSideMovement",
        "dueMs": 1500.0,
        "values": {"direction": "N", "movement": "out"},
      },
    )
    if renderValues(alert) == None {
      JsError.throwWithMessage("Missing Cometeor localization values")
    }
    let i18n = await ContentRuntime.createI18n("ko", southHorn.catalogs)
    equal(
      translatedMessage(i18n, alert.messageKey, Some({values: ?renderValues(alert)})),
      Some("메테오 대상자, 북쪽으로 & 밖으로"),
    )
  },
)

check(
  "occult-crescent-south-horn-tablet",
  "uses a fresh discovery reply, or warns at the same deadline with incomplete evidence",
  () => {
    let run = pull()
    let observed = run.log(1000.0, cast("A2E4", 10.0, ()))
    let request = run.request(Some(observed))
    partial(request, {"bnpcId": 2014582.0, "timeoutMs": 500.0})
    run.reply(
      1250.0,
      request,
      PositionQuery.Positions({
        positions: [
          {actorId: "40000200", bnpcId: 2014582.0, x: 700.0, y: 409.0, sampledAtMs: 1200.0},
        ],
      }),
    )->ignore
    partial(
      run.tick(1500.0).alerts,
      [{"messageKey": "tabletSideMovement", "values": {"direction": "N", "movement": "out"}}],
    )
    run.log(12000.0, cast("A2E4", 10.0, ()))->ignore
    partial(run.tick(12500.0).alerts, [{"messageKey": "tabletMovement.out", "dueMs": 12500.0}])
  },
)

(
  [
    {marked: true, message: "cometLaunch.S.out", dueMs: 1140.0, durationMs: 16700.0},
    {marked: false, message: "launchTowardsBoss", dueMs: 10840.0, durationMs: 7000.0},
  ]: array<launchCase>
)->Array.forEach(({marked, message, dueMs, durationMs}) =>
  check(
    "occult-crescent-south-horn-tablet",
    `gives ${Driver.text(message)} at the original audience-relative time`,
    () => {
      let run = pull()
      run.log(1000.0, cast("A2E4", 10.0, ()))->ignore
      let north = marked ? player : {id: "10000005", name: "Other"}
      run.log(1100.0, marker("023E", north))->ignore
      run.log(1110.0, marker("023E", north))->ignore
      run.log(1120.0, marker("023F", {id: "10000002", name: "Second"}))->ignore
      run.log(1130.0, marker("023F", {id: "10000003", name: "Third"}))->ignore
      run.log(1140.0, marker("023E", {id: "10000004", name: "Fourth"}))->ignore
      if !marked {
        run.tick(dueMs -. 1.0)->ignore
        run.tick(dueMs)->ignore
      }
      partial(
        run.alerts->Array.filter(({messageKey}) => messageKey == message),
        [{"dueMs": dueMs, "durationMs": durationMs}],
      )
      equal(run.alerts->Array.some(({messageKey}) => messageKey == "tabletMovement.out"), !marked)
    },
  )
)

check(
  "occult-crescent-south-horn-tablet",
  "accepts four statues with consistent known slots and refreshes the corner from cast-extra evidence",
  () => {
    let run = pull()
    run.log(900.0, spawn("40000201", 2014581.0, 688.0, 352.0))->ignore
    run.log(910.0, spawn("40000202", 2014581.0, 712.0, 362.5))->ignore
    run.log(920.0, spawn("40000203", 2014581.0, 688.0, 395.5))->ignore
    run.log(930.0, spawn("40000204", 2014581.0, 712.0, 404.0))->ignore
    run.log(1000.0, cast("A2E9", 5.0, ()))->ignore
    partial(run.tick(1500.0).alerts, [{"messageKey": "frontRightLater", "durationMs": 21000.0}])
    run.log(1900.0, "263 107:40000001:A2F1:688:352:0:0")->ignore
    partial(
      run.log(2000.0, cast("AA01", 10.0, ())).alerts,
      [{"messageKey": "towersIn", "values": {"direction": "N"}}],
    )
    run.tick(12000.0)->ignore
    run.log(12100.0, "263 107:40000201:A2EB:688:388:0:0")->ignore
    partial(
      run.log(13000.0, Input.action("A2EF", tablet, None)).alerts,
      [{"messageKey": "tabletCorner.backLeft"}],
    )
  },
)

check(
  "occult-crescent-south-horn-tablet",
  "only the latest Cometeor decides when two casts share a timestamp",
  () => {
    let run = pull()
    run.log(1000.0, cast("A2E4", 10.0, ()))->ignore
    run.log(1000.0, cast("A2E5", 10.0, ()))->ignore
    partial(
      run.tick(1500.0).alerts,
      [{"messageKey": "tabletMovement.inKnockback", "dueMs": 1500.0}],
    )
  },
)

check(
  "occult-crescent-south-horn-tablet",
  "a replacement Cometeor at the deadline owns a fresh 500ms",
  () => {
    let run = pull()
    run.log(1000.0, cast("A2E4", 10.0, ()))->ignore
    run.log(1500.0, cast("A2E5", 10.0, ()))->ignore
    equal(run.tick(1999.0).alerts, [])
    partial(
      run.tick(2000.0).alerts,
      [{"messageKey": "tabletMovement.inKnockback", "dueMs": 2000.0}],
    )
  },
)
