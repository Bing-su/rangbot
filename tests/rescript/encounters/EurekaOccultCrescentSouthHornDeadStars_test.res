open FieldContentScenario
let registration = registration("dt-eureka-occult-crescent-south-horn")
let southHorn = registration
let phobos: Input.actor = {id: "40000001", name: "Phobos"}
let triton: Input.actor = {id: "40000002", name: "Triton"}
let jump = (id, x, y) =>
  `264 108:${id}:A5B4:00000664:1:${Driver.text(x)}:${Driver.text(y)}:0:0:1234ABCD`
let enter = strategy => {
  let run = createDriver(
    southHorn,
    "dead-stars",
    Some("en"),
    Some(dict{"dt-eureka-occult-crescent-south-horn.deadStarsVengefulDirection": strategy}),
  )
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4E4")))->ignore
  run.log(100.0, "SystemLogMessage 29:00:7DC:00:1451:00")->ignore
  run
}
[
  ("direction", "global.dirN", "N"),
  ("waymark", "vengefulWaymark", "A"),
  ("both", "vengefulCombined", "A (N)"),
]->Array.forEach(((strategy, key, text)) =>
  checkAsync(
    "occult-crescent-south-horn-dead-stars",
    `preserves the ${strategy} Vengeful strategy and requires two distinct landings`,
    async () => {
      let run = enter(strategy)
      equal(run.log(200.0, jump(phobos.id, -810.0, 340.0)).alerts, [])
      run.log(300.0, Input.action("A5BC", phobos, None))->ignore
      run.log(2300.0, jump(phobos.id, -810.0, 340.0))->ignore
      equal(run.log(2301.0, jump(phobos.id, -810.0, 340.0)).alerts, [])
      let alert = at(run.log(2302.0, jump(triton.id, -790.0, 340.0)).alerts, 0)
      partial(alert, {"messageKey": key, "dueMs": 2302.0, "durationMs": 7500.0})
      let i18n = await ContentRuntime.createI18n("en", southHorn.catalogs)
      equal(
        translatedMessage(i18n, alert.messageKey, Some({values: ?renderValues(alert)})),
        Some(text),
      )
    },
  )
)

check(
  "occult-crescent-south-horn-dead-stars",
  "discards an incomplete set before an unrelated later jump",
  () => {
    let run = enter("both")
    run.log(200.0, Input.action("A5BC", phobos, None))->ignore
    run.log(2200.0, jump(phobos.id, -810.0, 340.0))->ignore
    run.log(10000.0, Input.action("A5BF", phobos, None))->ignore
    equal(run.log(12000.0, jump(triton.id, -790.0, 340.0)).alerts, [])
    run.log(13000.0, Input.action("A5BC", triton, None))->ignore
    run.log(15000.0, jump(triton.id, -788.0, 371.0))->ignore
    partial(
      run.log(15002.0, jump(phobos.id, -786.0, 373.0)).alerts,
      [{"messageKey": "vengefulCombined", "values": {"direction": "SE", "waymark": "C/D"}}],
    )
  },
)
