open EncounterTimelineScenario
let boss: Input.actor = {id: "40000001", name: "Phoinix"}
let sunbird: Input.actor = {id: "40000002", name: "Sunbird"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let entry = () => {
  let registration = registration("ew-raid-p3s")

  registration
}
let enter = () => {
  let run = createDriver(entry(), "p3s", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "3EF"}))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": JobIds.jobIds.drg->Int.toFloat,
    }),
  )->ignore
  run.log(0.0, "260 104:0:0:1:0")->ignore
  run
}
let marker = (id, target: Input.actor) => {
  `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
      target.name,
    )}:0000:0000:${id}:0000:0000:0000`
}
let tether = (id, source: Input.actor, target: Input.actor) => {
  `Tether 23:${Driver.text(source.id)}:${Driver.text(source.name)}:${Driver.text(
      target.id,
    )}:${Driver.text(target.name)}:0000:0000:${id}:0:0:0`
}
let addNorthBird = "AddCombatant 03:40000002:Sunbird:00:64:0000:00::0:13635:1:1:0:0:0:0:100:90:0:0"
let warningText = async (alerts, ~language="en", ()) => {
  let translator = await ContentRuntime.createI18n(language, entry().catalogs)
  alerts->Array.map((alert: SessionFrame.alert) => {
    let messageKey = alert.messageKey
    let values = renderValues(alert)
    let severity = severity(alert)
    let dueMs = alert.dueMs
    {
      "text": translatedMessage(translator, messageKey, Some({values: ?values})),
      "severity": severity,
      "dueMs": dueMs,
    }
  })
}
[
  (false, "0039", "South (away from bird)", "남쪽 (새와 멀리 떨어지기)"),
  (true, "0001", "North (away from Other)", "북쪽 (Other에게서 멀리 떨어지기)"),
]->Array.forEach(((chain, tetherId, text, korean)) =>
  checkAsync(
    "p3s",
    `uses the Sunbird's opposite side for a direct tether and its side for a chain (${Driver.text(
        tetherId,
      )})`,
    async () => {
      let run = enter()
      run.log(225000.0, Input.action("66D6", boss, None))->ignore
      run.log(226100.0, addNorthBird)->ignore
      if chain {
        run.log(240000.0, tether(tetherId, sunbird, other))->ignore
      }
      let source = chain ? other : sunbird
      let {alerts} = run.log(240001.0, tether(tetherId, source, player))
      let detail = {"severity": "alert", "dueMs": 240001.0}
      equal(
        await warningText(alerts, ()),
        [{"text": Some(text), "severity": detail["severity"], "dueMs": detail["dueMs"]}],
      )
      equal(
        await warningText(alerts, ~language="ko", ()),
        [{"text": Some(korean), "severity": detail["severity"], "dueMs": detail["dueMs"]}],
      )
      equal(run.log(240400.0, tether(tetherId, source, player)).alerts, [])
    },
  )
)

checkAsync(
  "p3s",
  "declines a chain with a missing parent and still accepts a later complete chain",
  async () => {
    let run = enter()
    run.log(225000.0, Input.action("66D6", boss, None))->ignore
    run.log(226100.0, addNorthBird)->ignore
    equal(run.log(240000.0, tether("0001", other, player)).alerts, [])
    run.log(240010.0, tether("0039", sunbird, other))->ignore
    let {alerts} = run.log(240020.0, tether("0039", other, player))
    equal(
      await warningText(alerts, ()),
      [{"text": "North (away from Other)", "severity": "alert", "dueMs": 240020.0}],
    )
    equal(run.failures, [])
  },
)

check("p3s", "closes the old Sunbird chain when only the Dead Rebirth effect is seen", () => {
  let run = enter()
  run.log(225000.0, Input.action("66D6", boss, None))->ignore
  run.log(226100.0, addNorthBird)->ignore
  run.log(240000.0, tether("0039", sunbird, other))->ignore
  run.log(300000.0, Input.action("66E4", boss, Some({targetCount: 8.0, targetIndex: 1.0})))->ignore
  equal(run.log(406000.0, tether("0001", other, player)).alerts, [])
})

checkAsync(
  "p3s",
  "learns the marker offset from another player and reverses Fledgling Flight on a party Death's Toll",
  async () => {
    let run = enter()
    run.log(58800.0, Input.action("66B9", boss, None))->ignore
    equal(run.log(65000.0, marker("00CF", other)).alerts, [])
    equal(
      await warningText(run.log(65002.0, marker("00D1", player)).alerts, ()),
      [{"text": "3", "severity": "alert", "dueMs": 65002.0}],
    )
    run.log(290000.0, Input.cast("66E4", boss, None, Some({castTimeSeconds: 10.0})))->ignore
    run.log(547600.0, Input.action("66AA", boss, None))->ignore
    equal(
      await warningText(run.log(548200.0, marker("00EB", player)).alerts, ()),
      [{"text": "East", "severity": "alert", "dueMs": 548200.0}],
    )
    run.log(762500.0, Input.gain("ACA", boss, other, Some("01"), Some(32.4)))->ignore
    run.log(768700.0, Input.action("66AA", boss, None))->ignore
    equal(
      await warningText(run.log(769300.0, marker("00EB", player)).alerts, ()),
      [{"text": "West", "severity": "alert", "dueMs": 769300.0}],
    )
    equal(run.tick(778000.0).alerts, [])
  },
)

[
  (290000.0, Input.cast("66E4", boss, None, Some({castTimeSeconds: 10.0}))),
  (300000.0, Input.action("66E4", boss, Some({targetCount: 8.0, targetIndex: 1.0}))),
]->Array.forEach(((atMs, row)) =>
  check(
    "p3s",
    `does not use a late marker as the Bright Fire baseline after Dead Rebirth at ${Driver.text(
        atMs,
      )}`,
    () => {
      let run = enter()
      run.log(atMs, row)->ignore
      equal(run.log(330000.0, marker("006B", player)).alerts, [])
      equal(run.log(397000.0, marker("007A", player)).alerts, [])
    },
  )
)

[
  ("01", "Out + Cardinals", "바깥 + 십자"),
  ("02", "Intercards + Out", "대각선 + 바깥"),
  ("04", "Middle", "중앙"),
]->Array.forEach(((count, text, korean)) =>
  checkAsync(
    "p3s",
    `announces Death's Toll ${Driver.text(count)} once, 15.5 seconds after the local status`,
    async () => {
      let run = enter()
      run.log(762500.0, Input.gain("ACA", boss, other, Some("01"), Some(32.4)))->ignore
      run.log(762510.0, Input.gain("ACA", boss, player, Some(count), Some(32.4)))->ignore
      run.log(762520.0, Input.gain("ACA", boss, player, Some(count), Some(32.4)))->ignore
      equal(run.tick(778009.0).alerts, [])
      let {alerts} = run.tick(778010.0)
      let detail = {"severity": "info", "dueMs": 778010.0}
      equal(
        await warningText(alerts, ()),
        [{"text": Some(text), "severity": detail["severity"], "dueMs": detail["dueMs"]}],
      )
      equal(
        await warningText(alerts, ~language="ko", ()),
        [{"text": Some(korean), "severity": detail["severity"], "dueMs": detail["dueMs"]}],
      )
      equal(run.tick(778020.0).alerts, [])
    },
  )
)

check("p3s", "calls each plume effect once across interleaved target rows", () => {
  let run = enter()
  let first = Input.action("66BE", boss, Some({actionSequence: "A0000001"}))
  let second = Input.action(
    "66C6",
    boss,
    Some({actionSequence: "A0000002", targetIndex: 2.0, targetCount: 3.0}),
  )
  let duplicate = Input.action(
    "66BE",
    boss,
    Some({actionSequence: "A0000001", targetIndex: 1.0, targetCount: 3.0}),
  )
  partial(run.log(34000.0, first).alerts, [{"messageKey": "global.getOut", "severity": "alert"}])
  partial(run.log(34001.0, second).alerts, [{"messageKey": "global.getOut", "severity": "alarm"}])
  equal(run.log(34002.0, duplicate).alerts, [])
})
