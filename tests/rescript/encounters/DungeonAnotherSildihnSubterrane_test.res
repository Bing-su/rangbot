open EndwalkerDungeonScenario
type facePosition = {x: float, y: float, heading: float}
let silkie: Input.actor = {id: "40000001", name: "Silkie"}
let shadowcaster: Input.actor = {id: "40000081", name: "Shadowcaster Zeless Gah"}
let player: Input.actor = {id: "10000001", name: "Player"}
let brand: Input.actor = {id: "40000084", name: "Infern Brand"}
type puff = {id: string, name: string, x: float, y: float, effect: string}
let puffs: array<puff> = [
  {id: "40000010", name: "Silken Puff", x: -335.0, y: -160.0, effect: "CE9"},
  {id: "40000011", name: "Silken Puff", x: -340.0, y: -150.0, effect: "CEA"},
  {id: "40000012", name: "Silken Puff", x: -330.0, y: -150.0, effect: "CE9"},
]
type difficulty = {
  suffix: string,
  zone: string,
  freshPuff: string,
  right: string,
  mirages: (string, string),
}
let difficulties: array<difficulty> = [
  {suffix: "", zone: "433", freshPuff: "7766", right: "7751", mirages: ("765A", "7659")},
  {suffix: "-savage", zone: "434", freshPuff: "7789", right: "7774", mirages: ("779C", "779B")},
]
let runTest = ({suffix, zone}) => {
  let registration = registration("ew-dungeon-another-sildihn-subterrane" ++ suffix)

  let run = createDriver(registration, "criterion-test", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, zone)))->ignore
  run.log(0.0, "260 104:0:0:1:0")->ignore
  run
}
difficulties->Array.forEach(difficulty =>
  check(
    "another-sildihn-subterrane",
    `uses the unaffected puff in the first stack path for ${difficulty.zone}`,
    () => {
      let run = runTest(difficulty)
      run.log(1000.0, Input.cast(difficulty.freshPuff, silkie, None, None))->ignore
      puffs->Array.forEachWithIndex(
        (puff, ordinal) => {
          let i = Int.toFloat(ordinal)
          let at = 1010.0 +. i *. 10.0
          run.log(
            at,
            `AddCombatant 03:${puff.id}:${puff.name}:00:64:0000:00::0:1:1:1:0:0:0:0:${Driver.text(
                puff.x,
              )}:${Driver.text(puff.y)}:0:0`,
          )->ignore
          run.log(
            at +. 1.0,
            Input.gain(puff.effect, silkie, {id: puff.id, name: puff.name}, None, None),
          )->ignore
        },
      )
      run.log(2000.0, Input.cast(difficulty.right, silkie, None, None))->ignore
      run.tick(10999.0)->ignore
      equal(run.alerts->Array.some(({messageKey}) => messageKey == "puffStack"), false)
      run.tick(11000.0)->ignore
      contains(
        run.alerts,
        someObject({
          "messageKey": "puffStack",
          "values": {"first": "SE", "second": "N"},
          "dueMs": 11000.0,
          "durationMs": 8000.0,
        }),
      )
      equal(run.failures, [])
    },
  )
)

check(
  "another-sildihn-subterrane",
  "uses the source's generic stack call when the unaffected puff is missing",
  () => {
    let difficulty = at(difficulties, 0)
    let run = runTest(difficulty)
    run.log(1000.0, Input.cast(difficulty.freshPuff, silkie, None, None))->ignore
    run.log(2000.0, Input.cast(difficulty.right, silkie, None, None))->ignore
    run.tick(11000.0)->ignore
    contains(run.alerts, someObject({"messageKey": "puffStackFallback", "dueMs": 11000.0}))
  },
)

difficulties->Array.forEach(difficulty =>
  check("another-sildihn-subterrane", `pairs two mirage rushes in ${difficulty.zone}`, () => {
    let run = runTest(difficulty)
    let (first, second) = difficulty.mirages
    let mirage = "Gladiator of Mirage"
    run.log(
      1000.0,
      `StartsCasting 14:40000020:${mirage}:${Driver.text(
          first,
        )}:Rush of Might:E0000000::10.20:-20:-278:0:0`,
    )->ignore
    equal(run.alerts, [])
    run.log(
      1200.0,
      `StartsCasting 14:40000021:${mirage}:${Driver.text(
          second,
        )}:Rush of Might:E0000000::10.20:-40:-278:0:0`,
    )->ignore
    contains(run.alerts, someObject({"messageKey": "rushLeft3Right2"}))
    equal(run.failures, [])
  })
)

check(
  "another-sildihn-subterrane",
  "waits through vulnerability before calling the alternate brand color",
  () => {
    let run = runTest(at(difficulties, 0))
    run.log(1.0, `ChangePrimaryPlayer 02:${player.id}:${player.name}`)->ignore
    [100.0, 1000.0]->Array.forEach(at => {
      run.log(at, Input.cast("7491", shadowcaster, None, None))->ignore
    })
    ["40000090", "40000091", "40000092"]->Array.forEachWithIndex((id, ordinal) => {
      let index = Int.toFloat(ordinal)
      run.log(
        1010.0 +. index *. 10.0,
        `AddCombatant 03:${id}:Arcane Font:00:64:0000:00::0:1:1:1:0:0:0:0:300:-100:0:0`,
      )->ignore
    })
    run.log(1050.0, Input.gain("CC5", shadowcaster, player, Some("00"), Some(40.0)))->ignore
    run.tick(1250.0)->ignore
    let loss = count =>
      `StatusRemove 1E:95D:Effect:0.00:${shadowcaster.id}:${shadowcaster.name}:${brand.id}:${brand.name}:${count}:50000:50000`
    run.log(2200.0, loss("1C6"))->ignore
    contains(
      run.alerts,
      someObject({"messageKey": "cutBlue", "dueMs": 2200.0, "values": {"num": 2.0}}),
    )
    run.log(2300.0, Input.action("74B7", brand, Some({target: player})))->ignore
    run.log(9100.0, loss("1C2"))->ignore
    run.tick(10259.0)->ignore
    equal(run.alerts->Array.some(({messageKey}) => messageKey == "cutOrange"), false)
    run.tick(10260.0)->ignore
    contains(
      run.alerts,
      someObject({"messageKey": "cutOrange", "dueMs": 10260.0, "values": {"num": 2.0}}),
    )
    equal(run.failures, [])
  },
)

type visageDifficulty = {
  difficulty: difficulty,
  hateful: string,
  accursed: string,
  gold: string,
  silver: string,
}
let visageDifficulties: array<visageDifficulty> = [
  {
    difficulty: at(difficulties, 0),
    hateful: "766E",
    accursed: "768D",
    gold: "766F",
    silver: "7670",
  },
  {
    difficulty: at(difficulties, 1),
    hateful: "77B0",
    accursed: "77BE",
    gold: "77B1",
    silver: "77B2",
  },
]
let visageBeams = (run: Driver.driver, atMs, gold, silver, ~omitWestBeam=false, ()) => {
  let faces: array<facePosition> = [
    {x: -35.0, y: -276.0, heading: Math.Constants.pi /. 2.0},
    {x: -35.0, y: -256.0, heading: -.Math.Constants.pi /. 2.0},
    {x: -50.0, y: -271.0, heading: 0.0},
    {x: -30.0, y: -271.0, heading: 0.0},
  ]
  faces->Array.forEachWithIndex(({x, y, heading}, ordinal) => {
    let index = Int.toFloat(ordinal)
    let source = `400000${Driver.text(10.0 +. index)}:Hateful Visage`
    let cast = ability =>
      `StartsCasting 14:${source}:${ability}:Flame:E0000000::4.00:${Driver.text(x)}:${Driver.text(
          y,
        )}:0:${Driver.text(heading)}`
    let at = atMs +. index *. 10.0
    run.log(at, cast(gold))->ignore
    run.log(at +. 1.0, cast(index == 0.0 && omitWestBeam ? gold : silver))->ignore
  })
  run.tick(atMs +. 300.0)
}
visageDifficulties->Array.forEach(({difficulty, hateful, gold, silver}) =>
  check(
    "another-sildihn-subterrane",
    `requires all four pairs of Visage beams in ${difficulty.zone}`,
    () => {
      let replay = omitWestBeam => {
        let gladiator: Input.actor = {id: "40000001", name: "Gladiator of Sil'dih"}
        let run = runTest(difficulty)
        run.log(1.0, `ChangePrimaryPlayer 02:${player.id}:${player.name}`)->ignore
        run.log(136600.0, Input.cast(hateful, gladiator, None, None))->ignore
        visageBeams(run, 146700.0, gold, silver, ~omitWestBeam, ()).alerts
      }
      partial(replay(false), [{"messageKey": "neitherFate", "values": {"loc": "insideSW"}}])
      partial(replay(true), [{"messageKey": "neitherFate", "values": {"loc": "unknown"}}])
    },
  )
)

visageDifficulties->Array.forEach(({difficulty, accursed, gold, silver}) =>
  check(
    "another-sildihn-subterrane",
    `requires a complete individual Fate assignment even with all eight beams in ${difficulty.zone}`,
    () => {
      let replay = (effects, ~omitCast=false, ()) => {
        let gladiator: Input.actor = {id: "40000001", name: "Gladiator of Sil'dih"}
        let run = runTest(difficulty)
        run.log(1.0, `ChangePrimaryPlayer 02:${player.id}:${player.name}`)->ignore
        run.log(1000.0, "SystemLogMessage 29:00:7DC:00:1088:00")->ignore
        if !omitCast {
          run.log(
            167600.0,
            Input.cast(accursed, gladiator, None, Some({castTimeSeconds: 5.0})),
          )->ignore
        }
        run.log(172600.0, Input.action(accursed, gladiator, None))->ignore
        effects->Array.forEachWithIndex(
          ((id, count), ordinal) => {
            let index = Int.toFloat(ordinal)
            run.log(172610.0 +. index, Input.gain(id, gladiator, player, Some(count), None))->ignore
          },
        )
        visageBeams(run, 182700.0, gold, silver, ())
      }
      partial(
        replay([("CDF", "01"), ("CE0", "01")], ()).alerts,
        [{"messageKey": "bothFates", "values": {"loc": "insideNE"}}],
      )
      partial(
        replay([("CDF", "02")], ()).alerts,
        [{"messageKey": "gildedFate", "values": {"loc": "outsideWNW"}}],
      )
      let missing = [
        replay([("CDF", "01")], ()),
        replay([("CE0", "01")], ()),
        replay([], ()),
        replay([], ~omitCast=true, ()),
      ]
      missing->Array.forEach(
        frame => {
          equal(frame.alerts, [])
          contains(frame.ruleTrace, someObject({"reason": "insufficientEvidence"}))
        },
      )
    },
  )
)

difficulties->Array.forEach(difficulty =>
  check(
    "another-sildihn-subterrane",
    `drops removed Lingering Echoes in ${difficulty.zone}`,
    () => {
      let run = runTest(difficulty)
      run.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
      let gladiator: Input.actor = {id: "40000002", name: "Gladiator of Sil'dih"}
      let echo = Input.gain("CDC", gladiator, player, Some("00"), Some(10.0))
      run.log(100.0, echo)->ignore
      run.log(
        500.0,
        "StatusRemove 1E:CDC:Effect:0.00:40000002:Gladiator of Sil'dih:10000001:Player:00:50000:50000",
      )->ignore
      equal(run.tick(8100.0).alerts, [])
      run.log(12100.0, echo)->ignore
      partial(run.tick(20100.0).alerts, [{"messageKey": "curseMoveAway", "dueMs": 20100.0}])
    },
  )
)

difficulties->Array.forEach(difficulty =>
  check(
    "another-sildihn-subterrane",
    `counts Slippery Soap once per stack across delayed targets in ${difficulty.zone}`,
    () => {
      let run = runTest(difficulty)
      run.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
      let soap = (actionSequence, target, targetIndex) =>
        Input.action("79FB", silkie, Some({actionSequence, target, targetIndex, targetCount: 2.0}))
      let other: Input.actor = {id: "10000002", name: "Other"}
      equal(run.log(90.0, soap("AA", other, 1.0)).alerts, [])
      partial(run.log(100.0, soap("AA", player, 0.0)).alerts, [{"messageKey": "behindPuff"}])
      equal(run.log(10100.0, soap("AB", other, 1.0)).alerts, [])
      equal(run.log(10101.0, soap("AA", other, 1.0)).alerts, [])
      partial(run.log(20100.0, soap("AC", player, 0.0)).alerts, [{"messageKey": "behindPuffs"}])
      equal(run.log(20101.0, soap("AB", player, 0.0)).alerts, [])
      partial(run.log(30100.0, soap("AD", other, 0.0)).alerts, [{"messageKey": "frontOfStack"}])
    },
  )
)

difficulties->Array.forEach(difficulty =>
  check(
    "another-sildihn-subterrane",
    `names only the primary Sculptor's Passion target in ${difficulty.zone}`,
    () => {
      let run = runTest(difficulty)
      run.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
      let gladiator: Input.actor = {id: "40000002", name: "Gladiator of Sil'dih"}
      let (first, second) = Input.twoTargetRows("6854", gladiator, "5E")
      equal(run.log(100.0, second).alerts, [])
      partial(
        run.log(120.0, first).alerts,
        [{"messageKey": "chargeOn", "values": {"player": "First Player"}}],
      )
    },
  )
)

difficulties->Array.forEach(difficulty =>
  check(
    "another-sildihn-subterrane",
    `closes Slippery Soap without a primary target or suds in ${difficulty.zone}`,
    () => {
      let run = runTest(difficulty)
      let impact = difficulty.suffix == "" ? "775E" : "7781"
      let (primary, secondary) = Input.twoTargetRows("79FB", silkie, "A0")
      equal(run.log(100.0, secondary).alerts, [])
      equal(run.log(6000.0, Input.action(impact, silkie, None)).alerts, [])
      equal(run.log(6100.0, primary).alerts, [])
    },
  )
)
