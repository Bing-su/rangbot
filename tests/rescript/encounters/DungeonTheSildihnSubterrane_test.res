open EndwalkerDungeonScenario
let geryon: Input.actor = {id: "40000001", name: "Geryon the Steer"}
let createRun = () => {
  let found = registration("ew-dungeon-the-sildihn-subterrane")

  let run = createDriver(found, "variant-sildihn-test", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "42D")))->ignore
  run.log(0.0, "260 104:0:0:1:0")->ignore
  run
}
[("74DA", Some("avoidBoulders")), ("74D9", None)]->Array.forEach(((selector, third)) =>
  check(
    "the-sildihn-subterrane",
    `warns on the boulder route only after the observed ${selector} route and 6.5 seconds`,
    () => {
      let run = createRun()
      [1000.0, 25000.0, 49000.0]->Array.forEachWithIndex(
        (at, ordinal) => {
          let i = Int.toFloat(ordinal)
          let cast = Input.cast("74C7", geryon, None, Some({castTimeSeconds: 5.0}))
          if i == 2.0 {
            run.log(
              at -. 50.0,
              Input.action(selector, geryon, Some({targetIndex: 1.0, targetCount: 2.0})),
            )->ignore
          }
          run.log(at, cast)->ignore
          run.tick(at +. 6499.0)->ignore
          equal(
            run.tick(at +. 6500.0).alerts->Array.map(({messageKey}) => messageKey),
            i < 2.0 ? ["standOnBlue"] : third->Option.mapOr([], name => [name]),
          )
        },
      )
      equal(run.failures, [])
    },
  )
)

check(
  "the-sildihn-subterrane",
  "keeps the newest catapult's barrel window if an earlier catapult's window expires",
  () => {
    let run = createRun()
    run.log(1000.0, Input.cast("74C7", geryon, None, None))->ignore
    run.log(15000.0, Input.cast("74C7", geryon, None, None))->ignore
    run.log(19000.0, Input.cast("74D1", geryon, None, None))->ignore
    run.log(32000.0, Input.cast("74D1", geryon, None, None))->ignore
    partial(
      run.alerts->Array.filter(({messageKey}) =>
        messageKey->String.endsWith("Behind") || messageKey == "behindOnBlue"
      ),
      [
        {"messageKey": "behindOnBlue", "dueMs": 19000.0},
        {"messageKey": "global.getBehind", "dueMs": 32000.0},
      ],
    )
  },
)

check(
  "the-sildihn-subterrane",
  "recovers the catapult count from one effect when the earlier cast start is absent",
  () => {
    let run = createRun()
    run.log(1000.0, "SystemLogMessage 29:00:7DC:00:1070:00")->ignore
    run.log(16100.0, Input.cast("74C7", geryon, None, Some({castTimeSeconds: 5.0})))->ignore
    run.log(21100.0, Input.action("74C7", geryon, Some({actionSequence: "30"})))->ignore
    partial(run.tick(22600.0).alerts, [{"messageKey": "standOnBlue"}])
    run.log(
      42400.0,
      Input.action(
        "74C7",
        geryon,
        Some({actionSequence: "31", targetIndex: 1.0, targetCount: 3.0}),
      ),
    )->ignore
    run.log(42401.0, Input.action("74C7", geryon, Some({actionSequence: "0031"})))->ignore
    run.log(42402.0, Input.action("74C7", geryon, Some({actionSequence: "30"})))->ignore
    run.log(
      59000.0,
      "257|2021-04-26T14:21:48.0400000-04:00|800375A5|20000004|0A|0|0|0123456789abcdef",
    )->ignore
    run.log(64100.0, Input.cast("74C7", geryon, None, Some({castTimeSeconds: 5.0})))->ignore
    run.log(69100.0, Input.action("74C7", geryon, Some({actionSequence: "32"})))->ignore
    equal(run.tick(70599.0).alerts, [])
    partial(run.tick(70600.0).alerts, [{"messageKey": "avoidBoulders"}])
  },
)

check(
  "the-sildihn-subterrane",
  "each overlapping catapult keeps its index and reads the route at its own deadline",
  () => {
    let run = createRun()
    let launch = at => run.log(at, Input.cast("74C7", geryon, None, None))->ignore
    launch(1000.0)
    launch(1100.0)
    launch(1200.0)
    equal(run.tick(7499.0).alerts, [])
    partial(run.tick(7500.0).alerts, [{"messageKey": "standOnBlue", "dueMs": 7500.0}])
    partial(run.tick(7600.0).alerts, [{"messageKey": "standOnBlue", "dueMs": 7600.0}])
    run.log(7699.0, Input.action("74DA", geryon, None))->ignore
    partial(run.tick(7700.0).alerts, [{"messageKey": "avoidBoulders", "dueMs": 7700.0}])
    equal(run.failures, [])
  },
)

check("the-sildihn-subterrane", "a new seal invalidates only the preceding catapult", () => {
  let run = createRun()
  let launch = at => run.log(at, Input.cast("74C7", geryon, None, None))->ignore
  launch(1000.0)
  run.log(1100.0, "SystemLogMessage 29:00:7DC:00:1070:00")->ignore
  launch(1200.0)
  equal(run.tick(7500.0).alerts, [])
  partial(run.tick(7700.0).alerts, [{"messageKey": "standOnBlue", "dueMs": 7700.0}])
  equal(run.failures, [])
})

[("763F", "outsideInner"), ("7640", "outsideMiddle"), ("7641", "outsideOuter")]->Array.forEach(((
  id,
  key,
)) =>
  check("the-sildihn-subterrane", `pairs the ${id} ring with a shared follow-up cooldown`, () => {
    let run = createRun()
    let boss: Input.actor = {id: "40000002", name: "Gladiator of Sil'dih"}
    partial(run.log(100.0, Input.cast(id, boss, None, None)).alerts, [{"messageKey": key}])
    equal(run.log(200.0, Input.action(id, geryon, None)).alerts, [])
    partial(run.log(500.0, Input.action(id, boss, None)).alerts, [{"messageKey": "global.getIn"}])
    equal(run.log(1499.0, Input.action("7640", boss, None)).alerts, [])
    partial(
      run.log(1500.0, Input.action("7641", boss, None)).alerts,
      [{"messageKey": "global.getIn"}],
    )
    equal(run.failures, [])
  })
)

check(
  "the-sildihn-subterrane",
  "the third catapult samples route evidence in delivery order at 7700 ms",
  () => {
    let prepare = () => {
      let run = createRun()
      [1000.0, 1100.0, 1200.0]->Array.forEach(ms =>
        run.log(ms, Input.cast("74C7", geryon, None, None))->ignore
      )
      run.tick(7699.0)->ignore
      run
    }
    let early = prepare()
    early.log(7700.0, Input.action("74DA", geryon, None))->ignore
    partial(early.tick(7700.0).alerts, [{"messageKey": "avoidBoulders", "dueMs": 7700.0}])
    let late = prepare()
    equal(late.tick(7700.0).alerts, [])
    equal(late.log(7700.0, Input.action("74DA", geryon, None)).alerts, [])
    equal(late.tick(7701.0).alerts, [])
    equal(early.failures, [])
    equal(late.failures, [])
  },
)
