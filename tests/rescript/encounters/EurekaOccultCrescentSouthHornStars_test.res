open FieldContentScenario
let registration = registration("dt-eureka-occult-crescent-south-horn")
let southHorn = registration
let player: Input.actor = {id: "10000001", name: "Player"}
let ally: Input.actor = {id: "10000002", name: "Ally"}
let third: Input.actor = {id: "10000003", name: "Third"}
let fourth: Input.actor = {id: "10000004", name: "Fourth"}
let phobos: Input.actor = {id: "40000001", name: "Phobos"}
let nereid: Input.actor = {id: "40000002", name: "Nereid"}
let triton: Input.actor = {id: "40000003", name: "Triton"}
let mark = (id, target: Input.actor) =>
  `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
      target.name,
    )}:0000:0000:${id}:0000:0000:0000`
let enter = (~language="en", ~withSeal=true, ()) => {
  let run = createDriver(southHorn, "dead-stars-mechanics", Some(language), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4E4")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "playerId": player.id,
      "playerName": player.name,
      "elapsedMs": 0.0,
      "job": 19.0,
    }),
  )->ignore
  if withSeal {
    run.log(100.0, "SystemLogMessage 29:00:7DC:00:1451:00")->ignore
  }
  run
}
let action = (id, source, target: Input.actor, sequence, xy) => {
  let fields = Input.action(id, source, None)->String.split("|")
  fields->Array.setUnsafe(6, target.id)
  fields->Array.setUnsafe(7, target.name)
  fields->Array.setUnsafe(44, hex(sequence))
  xy->Option.forEach(((x, y)) => {
    fields->Array.setUnsafe(40, Float.toString(x))
    fields->Array.setUnsafe(41, Float.toString(y))
  })
  fields->Array.join("|")
}
let tells = (run: Driver.driver, ~first=800.0, ~source=phobos, ()) => {
  let red = [(-785.0, 375.0), (-785.0, 345.0), (-815.0, 375.0), (-815.0, 345.0)]
  let blue = [(-815.0, 345.0), (-785.0, 375.0), (-785.0, 345.0), (-815.0, 375.0)]
  red->Array.forEachWithIndex((coordinates, ordinal) => {
    let index = Int.toFloat(ordinal)
    let time = first +. index *. 2400.0
    run.log(time, action("A5DF", source, source, 32.0 +. index, Some(coordinates)))->ignore
    run.log(time +. 20.0, action("A5DF", source, ally, 32.0 +. index, Some(coordinates)))->ignore
    run.log(
      time +. 30.0,
      action("A5E0", source, source, 64.0 +. index, Some(at(blue, ordinal))),
    )->ignore
  })
}
checkAsync(
  "occult-crescent-south-horn-stars",
  "reads the Korean cast for recovery and previews the four jumps from unique action sequences",
  async () => {
    let run = enter(~language="ko", ~withSeal=false, ())
    let caster: Input.actor = {...phobos, name: "포보스"}
    run.log(500.0, Input.gain("1159", caster, player, Some("02"), None))->ignore
    run.log(600.0, Input.cast("A5DD", caster, None, None))->ignore
    equal(observedPhase(run.session), Some("dead-stars/opening"))
    tells(run, ~first=800.0, ~source=caster, ())->ignore
    let preview = at(run.session.alerts, 0)
    partial(
      preview,
      {
        "messageKey": "oozeRoute",
        "values": {"first": "NW", "second": "SE", "third": "SE", "fourth": "E"},
      },
    )
    equal(preview.speechKey, None)
    let i18n = await ContentRuntime.createI18n("ko", southHorn.catalogs)
    equal(
      translatedMessage(i18n, preview.messageKey, Some({values: ?renderValues(preview)})),
      Some("북서 => 남동 => 남동 => 동"),
    )
  },
)

[("opposite", "oozeDirection.W"), ("both", "oozeSoak"), ("dodged", "oozeSoak")]->Array.forEach(((
  result,
  messageKey,
)) =>
  check(
    "occult-crescent-south-horn-stars",
    `uses the ${result} result at the original 100 ms deadline`,
    () => {
      let run = enter()
      run.log(500.0, Input.gain("1159", phobos, player, Some("01"), None))->ignore
      run.log(600.0, Input.cast("A5DD", phobos, None, None))->ignore
      tells(run, ())->ignore
      run.log(9000.0, Input.cast("A5E3", phobos, None, None))->ignore
      run.log(9010.0, Input.cast("A5E4", phobos, None, None))->ignore
      run.log(
        10000.0,
        action("A5E4", phobos, result == "dodged" ? ally : player, 100.0, None),
      )->ignore
      if result == "both" {
        run.log(10040.0, action("A5E3", phobos, player, 101.0, None))->ignore
      }
      equal(run.tick(10099.0).alerts, [])
      let alert = at(run.tick(10100.0).alerts, 0)
      partial(alert, {"dueMs": 10100.0, "messageKey": messageKey})
      equal(
        renderValues(alert)->Option.flatMap(values => values->Dict.get("direction")),
        result == "opposite" ? None : Some(ContentRuntime.Text("SE")),
      )
    },
  )
)

check(
  "occult-crescent-south-horn-stars",
  "uses observed stack clearance and calls both remaining intercardinals",
  () => {
    let run = enter()
    run.log(500.0, Input.gain("1159", phobos, player, Some("01"), None))->ignore
    run.log(600.0, Input.cast("A5DD", phobos, None, None))->ignore
    tells(run, ())->ignore
    run.log(9000.0, Input.cast("A5E3", phobos, None, None))->ignore
    run.log(10000.0, action("A5E4", phobos, player, 100.0, None))->ignore
    run.tick(10100.0)->ignore
    run.log(
      10300.0,
      "StatusRemove 1E:1159:Effect:0.00:40000001:Phobos:10000001:Player:01:50000:50000",
    )->ignore
    run.log(14400.0, Input.cast("A5E3", phobos, None, None))->ignore
    run.log(15400.0, action("A5E4", phobos, ally, 101.0, None))->ignore
    partial(
      run.tick(15500.0).alerts,
      [{"messageKey": "oozeSafePair", "values": {"first": "SE", "second": "NW"}}],
    )
  },
)

check(
  "occult-crescent-south-horn-stars",
  "requires three distinct Firestrike casters and gathers the combined volley for 100 ms",
  () => {
    let run = enter()
    run.log(1000.0, action("A604", phobos, ally, 40.0, None))->ignore
    run.log(1010.0, action("A604", phobos, ally, 40.0, None))->ignore
    equal(run.log(1020.0, action("A604", nereid, third, 41.0, None)).alerts, [])
    partial(
      run.log(1030.0, action("A604", triton, player, 42.0, None)).alerts,
      [{"messageKey": "starsLineStackOnYou"}],
    )
    run.log(6000.0, Input.cast("A605", phobos, None, None))->ignore
    run.log(6100.0, action("A607", phobos, player, 50.0, None))->ignore
    run.log(6120.0, action("A607", nereid, ally, 51.0, None))->ignore
    run.log(6130.0, action("A607", triton, third, 52.0, None))->ignore
    equal(run.tick(6229.0).alerts, [])
    partial(run.tick(6230.0).alerts, [{"messageKey": "starsLineStackAvoidCleave", "dueMs": 6230.0}])
  },
)

check(
  "occult-crescent-south-horn-stars",
  "prioritizes the local tank cleave over the other players' line-stack list",
  () => {
    let run = enter()
    run.log(1000.0, Input.cast("A605", phobos, None, None))->ignore
    run.log(1010.0, action("A607", phobos, ally, 100.0, None))->ignore
    run.log(1020.0, action("A607", nereid, third, 101.0, None))->ignore
    run.log(1030.0, action("A607", triton, fourth, 102.0, None))->ignore
    run.log(1050.0, mark("01D7", player))->ignore
    run.log(1060.0, mark("01D7", player))->ignore
    equal(run.log(1070.0, mark("01D7", ally)).alerts, [])
    partial(
      run.log(1080.0, mark("01D7", third)).alerts,
      [{"messageKey": "starsCleaveAvoidLineStack"}],
    )
    equal(run.tick(1130.0).alerts, [])
  },
)

check(
  "occult-crescent-south-horn-stars",
  "calls the opposite side for an Avalaunch tether and preserves the cast-relative knockback",
  () => {
    let run = enter()
    let ball: Input.actor = {id: "40000300", name: "Snowball"}
    run.log(200.0, Input.cast("A636", nereid, None, None))->ignore
    run.log(
      300.0,
      Input.cast("A5CE", nereid, None, None)->String.replace(":1.50:", ":6.70:"),
    )->ignore
    run.log(1000.0, `261 105:Add:${Driver.text(ball.id)}:PosX:-800:PosY:340:PosZ:0`)->ignore
    partial(
      run.log(
        1050.0,
        `Tether 23:${Driver.text(ball.id)}:${Driver.text(ball.name)}:${Driver.text(
            player.id,
          )}:${Driver.text(player.name)}:0000:0000:00F6:00000000:0000:0000`,
      ).alerts,
      [
        {
          "messageKey": "snowballPersonalKnockback",
          "severity": "alarm",
          "values": {"direction": "S"},
        },
      ],
    )
    equal(run.session.positionRequests, [])
    equal(run.tick(6299.0).alerts, [])
    partial(run.tick(6300.0).alerts, [{"messageKey": "global.knockback", "dueMs": 6300.0}])
  },
)
