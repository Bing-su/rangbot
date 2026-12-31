open EndwalkerDungeonScenario
let registration = registration("ew-dungeon-mount-rokkon")
let yozakura: Input.actor = {id: "40000001", name: "Yozakura the Fleeting"}
let moko: Input.actor = {id: "40000002", name: "Moko the Restless"}
let gorai: Input.actor = {id: "40000003", name: "Gorai the Uncaged"}
let createRun = () => {
  let run = createDriver(registration, "mount-rokkon-test", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "471")))->ignore
  run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  run.log(0.0, "260 104:0:0:1:0")->ignore
  run
}
check(
  "mount-rokkon",
  "uses the remaining pair of flower seals even if the first 21 target row is absent",
  () => {
    let run = createRun()
    ["837A", "837C", "837B", "837D"]->Array.forEachWithIndex((ability, ordinal) => {
      let index = Int.toFloat(ordinal)
      run.log(
        index *. 1000.0 +. 100.0,
        Input.action(ability, yozakura, Some({targetIndex: 1.0, targetCount: 2.0})),
      )->ignore
    })
    equal(run.log(4000.0, Input.cast("8374", yozakura, None, None)).alerts, [])
    run.log(5000.0, Input.cast("8375", yozakura, None, None))->ignore
    run.log(6000.0, Input.cast("8378", yozakura, None, None))->ignore
    partial(
      run.log(7000.0, Input.cast("8374", yozakura, None, None)).alerts,
      [{"messageKey": "inAndCards"}],
    )
  },
)

check("mount-rokkon", "needs distinct shaking locations before calling a safe Tatami spot", () => {
  let run = createRun()
  let shake = (at, location) => {
    run.log(
      at,
      `257|2021-04-26T14:21:48.0400000-04:00|800375A5|00020001|${location}|0|0|0123456789abcdef`,
    )->ignore
  }
  shake(950.0, "38")->ignore
  run.log(1000.0, Input.cast("8394", yozakura, None, None))->ignore
  shake(4000.0, "37")->ignore
  shake(4001.0, "37")->ignore
  partial(
    run.log(17000.0, Input.cast("8395", yozakura, None, None)).alerts,
    [{"messageKey": "avoidShakenTatami"}],
  )
  run.log(68000.0, Input.cast("8394", yozakura, None, None))->ignore
  shake(71000.0, "37")->ignore
  shake(71001.0, "38")->ignore
  partial(
    run.log(98000.0, Input.cast("8395", yozakura, None, None)).alerts,
    [{"messageKey": "insideSouth"}],
  )
})

check(
  "mount-rokkon",
  "pairs two Kasumi directions and clears them before the next single cleave",
  () => {
    let run = createRun()
    run.log(1000.0, Input.cast("858C", moko, None, None))->ignore
    partial(
      run.log(1100.0, Input.gain("B9A", moko, moko, Some("249"), None)).alerts,
      [{"messageKey": "kasumiFirst", "severity": "info", "values": {"direction": "left"}}],
    )
    partial(
      run.log(1300.0, Input.gain("B9A", moko, moko, Some("24A"), None)).alerts,
      [
        {
          "messageKey": "kasumiCombo",
          "values": {"direction": "left", "followup": "front"},
          "durationMs": 6000.0,
        },
      ],
    )
    run.log(10000.0, Input.cast("8587", moko, None, None))->ignore
    partial(
      run.log(10200.0, Input.gain("B9A", moko, moko, Some("248"), None)).alerts,
      [{"messageKey": "kasumiDirection", "values": {"direction": "back"}}],
    )
  },
)

check(
  "mount-rokkon",
  "consumes each summon on either Gorai follow-up before giving the next instruction",
  () => {
    let run = createRun()
    run.log(500.0, Input.cast("84D5", gorai, None, None))->ignore
    run.log(1000.0, Input.cast("84D7", gorai, None, None))->ignore
    partial(
      run.log(2000.0, Input.cast("84D8", gorai, None, None)).alerts,
      [{"messageKey": "avoidExpandingRocksAndLines"}],
    )
    equal(run.log(3000.0, Input.cast("84D9", gorai, None, None)).alerts, [])
    run.log(3500.0, Input.cast("84D5", gorai, None, None))->ignore
    equal(run.log(3600.0, Input.cast("84D9", moko, None, None)).alerts, [])
    partial(
      run.log(3700.0, Input.cast("84D9", gorai, None, None)).alerts,
      [{"messageKey": "getMiddle"}],
    )
    run.log(4000.0, Input.cast("84D6", gorai, None, None))->ignore
    partial(
      run.log(5000.0, Input.cast("84D9", gorai, None, None)).alerts,
      [{"messageKey": "standOnRock"}],
    )
  },
)

check(
  "mount-rokkon",
  "uses the two outward swipes for Shishio's safe side and skips a partial formation",
  () => {
    let run = createRun()
    let poses = [
      (-40.0, -312.0, 0.0),
      (-28.0, -300.0, -.Math.Constants.pi /. 2.0),
      (-40.0, -288.0, Math.Constants.pi /. 2.0),
      (-52.0, -300.0, Math.Constants.pi),
    ]
    let replay = (start, count) => {
      poses
      ->Array.slice(~start=0, ~end=count)
      ->Array.forEachWithIndex(((x, y, heading), ordinal) => {
        let index = Int.toFloat(ordinal)
        let actor: Input.actor = {id: `4000001${Driver.text(index)}`, name: "Devilish Thrall"}
        run.log(start +. index *. 25.0, Input.cast("83F0", actor, None, None))->ignore
        run.log(
          start +. index *. 25.0 +. 1.0,
          `271 10F:${actor.id}:${Driver.text(heading)}:00:00:${Driver.text(x)}:${Driver.text(y)}:0`,
        )->ignore
      })
    }
    replay(1000.0, 4)->ignore
    equal(run.tick(1499.0).alerts, [])
    partial(run.tick(1500.0).alerts, [{"messageKey": "global.direction.SW"}])
    replay(3000.0, 3)->ignore
    equal(run.tick(3500.0).alerts, [])
  },
)

check("mount-rokkon", "a single Kasumi abandons an unfinished pair", () => {
  let run = createRun()
  run.log(100.0, Input.cast("858C", moko, None, None))->ignore
  run.log(200.0, Input.gain("B9A", moko, moko, Some("249"), None))->ignore
  run.log(3000.0, Input.cast("8587", moko, None, None))->ignore
  partial(
    run.log(3100.0, Input.gain("B9A", moko, moko, Some("248"), None)).alerts,
    [{"messageKey": "kasumiDirection", "values": {"direction": "back"}}],
  )
})
