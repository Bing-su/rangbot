open EndwalkerDungeonScenario
@module("$project/tests/fixtures/cactbot/p7n.txt?raw") external source: string = "default"
@module("$project/src/content/encounters/06-ew/raids/p7n/timeline.kdl?raw")
external authored: string = "default"
let boss: Input.actor = {id: "40000001", name: "Agdistis"}
let entry = registration("ew-raid-p7n")
let registration = entry
let enter = () => {
  let driver = createDriver(registration, "p7n", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "43D", "elapsedMs": 0.0}))->ignore
  driver.log(0.0, "260|2026-11-27T00:00:00Z|0|0|0|0|0123456789abcdef")->ignore
  driver.log(1.0, "260|2026-11-27T00:00:00Z|0|1|0|1|0123456789abcdef")->ignore
  driver
}
check("p7n", "retains each original source block and the two precast routes between blocks", () => {
  let document = readDocument(authored)
  let parsed = TimelineSourceParity.parse({path: "p7n.txt", source})
  equal(parsed.diagnostics, [])
  let rows = parsed.rows->Array.filter(row => row.kind == "event")
  [
    ("fight/opening", 0.0, 400000.0),
    ("fight/forbidden-fruit", 400000.0, 1000000.0),
    ("fight/hemitheos-holy", 1000000.0, Float.Constants.positiveInfinity),
  ]->Array.forEach(((id, origin, end)) => {
    let body = document.phases->Array.find(phase => phase.id == id)
    if body == None {
      JsError.throwWithMessage(`Missing P7N step ${Driver.text(id)}`)
    }
    scheduleMatches(
      rows->Array.filter(
        row =>
          row.atMs >= origin &&
          row.atMs < end &&
          row.jump == None &&
          (origin == 0.0 || row.atMs != origin),
      ),
      body,
      origin,
    )->ignore
  })
  [("fight/forbidden-fruit", 400000.0), ("fight/hemitheos-holy", 1000000.0)]->Array.forEach(((
    step,
    target,
  )) => {
    let signals =
      rows
      ->Array.filter(
        ({jump}) =>
          jump->Option.map(jump => jump.TimelineSourceParity.target) == Some(Replay.raw(target)),
      )
      ->Array.map(
        row => {
          let origin = if row.atMs >= 1000000.0 {
            1000000.0
          } else if row.atMs >= 400000.0 {
            400000.0
          } else {
            0.0
          }
          {
            "kind": row.signal->Option.map(item => item.kind),
            "fields": row.signal->Option.map(item => item.fields),
            "atMs": row.atMs -. origin,
            "beforeMs": row.beforeMs,
            "afterMs": row.afterMs,
          }
        },
      )
    equal(
      document.phases
      ->Array.find(({id}) => id == step)
      ->Option.map(item => item.enter)
      ->Option.map(values => values->Array.map(TimelineSourceParity.authoredSignal)),
      signals,
    )
  })
})

checkAsync(
  "p7n",
  "warns for Burst four seconds ahead only after Forbidden Fruit is selected",
  async () => {
    let fruit = enter()
    fruit.log(250000.0, Input.cast("7800", boss, None, None))->ignore
    equal(fruit.tick(351399.0).alerts, [])
    let {alerts} = fruit.tick(351400.0)
    partial(alerts, [{"messageKey": "getTowers", "speechKey": "getTowers", "dueMs": 351400.0}])
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    equal(translatedMessage(i18n, "getTowers", Some({language: "en"})), Some("Get towers"))
    equal(translatedMessage(i18n, "getTowers", Some({language: "ko"})), Some("기둥 들어가기"))
    let holy = enter()
    holy.log(250000.0, Input.cast("7807", boss, None, None))->ignore
    equal(holy.tick(351400.0).alerts, [])
    holy.log(473000.0, Input.cast("7800", boss, None, None))->ignore
    partial(holy.tick(574400.0).alerts, [{"messageKey": "getTowers", "dueMs": 574400.0}])
    let unresolved = enter()
    equal(unresolved.tick(351400.0).alerts, [])
  },
)

check("p7n", "closes the timeline and cancels its next warning on combat exit", () => {
  let driver = enter()
  driver.log(250000.0, Input.cast("7800", boss, None, None))->ignore
  let stopped = driver.log(300000.0, "260|2026-11-27T00:00:00Z|0|0|0|1|0123456789abcdef")
  equal(running(stopped), Some(false))
  equal(driver.tick(351400.0).alerts, [])
  let restarted = driver.log(360000.0, "260|2026-11-27T00:00:00Z|0|1|0|1|0123456789abcdef")
  equal(
    timelineFrame(restarted)->Option.flatMap(frame => frame.TimelineState.phaseId),
    Some("fight/opening"),
  )
})

check("p7n", "recovers the opening on Agdistis's observed opening ability", () => {
  let driver = createDriver(registration, "p7n-recovery", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "43D", "elapsedMs": 0.0}))->ignore
  driver.log(100.0, "260|2026-11-27T00:00:00Z|0|1|0|1|0123456789abcdef")->ignore
  let recovered = driver.log(200.0, Input.action("78E3", boss, None))
  equal(
    timelineFrame(recovered)->Option.flatMap(frame => frame.TimelineState.phaseId),
    Some("fight/opening"),
  )
  contains(
    driver.upcoming(),
    someObject({"id": "fight/opening/bough-of-attis-out-158", "remainingMs": 12800.0}),
  )
})
