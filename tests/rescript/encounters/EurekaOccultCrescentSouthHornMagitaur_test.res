open FieldContentScenario
type furyCase = {job: float, key: string}
let registration = registration("dt-eureka-occult-crescent-south-horn")
let southHorn = registration
let magitaur: Input.actor = {id: "40000001", name: "Magitaur"}
let lance: Input.actor = {id: "40000002", name: "Luminous Lance"}
let local: Input.actor = {id: "10000009", name: "Player"}
let other: Input.actor = {id: "10000001", name: "Other"}
let dagger = (id, y) => `263 107:${id}:A261:672:${Driver.text(y)}:0:0`
let mark = (marker, id, name) => `TargetIcon 1B:${id}:${name}:0000:0000:${marker}:0000:0000:0000`
let localHit = abilityId => {
  let fields = Input.action(abilityId, magitaur, None)->String.split("|")
  fields->Array.setUnsafe(6, local.id)
  fields->Array.setUnsafe(7, local.name)
  fields->Array.join("|")
}
let enter = (~strategy="none", ~job=19.0, ()) => {
  let run = createDriver(
    southHorn,
    "magitaur-mechanics",
    Some("en"),
    Some(dict{"dt-eureka-occult-crescent-south-horn.magitaurDaggers": strategy}),
  )
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4E4")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": local.id,
      "playerName": local.name,
      "job": job,
    }),
  )->ignore
  run
}
checkAsync(
  "occult-crescent-south-horn-magitaur",
  "identifies both dagger shapes, ignores unrecognized coordinates and uses separate flipped-Y speech",
  async () => {
    let run = enter()
    equal(run.log(100.0, dagger("40000300", -675.0)).alerts, [])
    let alert = at(run.log(110.0, dagger("40000301", -689.963)).alerts, 0)
    partial(alert, {"messageKey": "daggersFlipped", "speechKey": "daggersFlippedSpeech"})
    equal(run.log(120.0, dagger("40000302", -642.11)).alerts, [])
    partial(
      run.log(2000.0, dagger("40000303", -705.435)).alerts,
      [{"messageKey": "daggersY", "dueMs": 2000.0}],
    )
    let ko = await ContentRuntime.createI18n("ko", southHorn.catalogs)
    let en = await ContentRuntime.createI18n("en", southHorn.catalogs)
    equal(translated(ko, "daggersFlipped", None), Some("⅄ 단검"))
    equal(translated(en, "daggersFlippedSpeech", None), Some("Flipped Y Daggers"))
  },
)

[(-642.11, "daggersStartLetters"), (-658.071, "daggersStartNumbers")]->Array.forEach(((y, key)) =>
  check(
    "occult-crescent-south-horn-magitaur",
    `calls '${Driver.text(key)}' with the BAP strategy`,
    () => {
      let run = enter(~strategy="bap", ())
      partial(run.log(100.0, dagger("40000300", y)).alerts, [{"messageKey": key}])
    },
  )
)

(
  [
    {job: 19.0, key: "magitaurFuryTank"},
    {job: 24.0, key: "magitaurFuryParty"},
    {job: 0.0, key: "magitaurFury"},
  ]: array<furyCase>
)->Array.forEach(({job, key}) =>
  check(
    "occult-crescent-south-horn-magitaur",
    `selects '${Driver.text(key)}' for Forked Fury with job ${Driver.text(job)}`,
    () => {
      let run = enter(~strategy="none", ~job, ())
      partial(
        run.log(100.0, Input.cast("A265", magitaur, None, None)).alerts,
        [{"messageKey": key}],
      )
    },
  )
)

check(
  "occult-crescent-south-horn-magitaur",
  "warns for canister color at receipt and raidwide and staff at the original delays",
  () => {
    let run = enter()
    let canisters = Input.cast("A25B", magitaur, None, None)->String.replace(":1.50:", ":18.70:")
    partial(run.log(1000.0, canisters).alerts, [{"messageKey": "magitaurBlueCanisters"}])
    equal(run.tick(14699.0).alerts, [])
    partial(run.tick(14700.0).alerts, [{"messageKey": "global.aoe", "dueMs": 14700.0}])
    run.log(20000.0, Input.action("A25E", magitaur, None))->ignore
    run.log(20100.0, Input.action("A25E", magitaur, None))->ignore
    equal(run.tick(28499.0).alerts, [])
    partial(run.tick(28500.0).alerts, [{"messageKey": "magitaurStaffLineStack", "dueMs": 28500.0}])
    equal(run.tick(28600.0).alerts, [])
  },
)

check(
  "occult-crescent-south-horn-magitaur",
  "recovers Rune Axe and keeps its two overlapping personal assignments independent",
  () => {
    let run = enter()
    run.log(1000.0, Input.action("A24F", magitaur, None))->ignore
    equal(observedPhase(run.session), Some("magitaur/staff-end"))
    partial(
      run.log(2000.0, Input.gain("10F0", magitaur, local, Some("00"), Some(13.0))).alerts,
      [{"messageKey": "runeFirstSmall", "severity": "info"}],
    )
    partial(
      run.log(2200.0, Input.gain("10F1", magitaur, local, Some("00"), Some(21.0))).alerts,
      [{"messageKey": "runeBigLater"}],
    )
    partial(
      run.log(11100.0, Input.action("A251", magitaur, None)).alerts,
      [{"messageKey": "runeStayThenIn", "dueMs": 11100.0}],
    )
    run.log(14800.0, mark("023D", local.id, local.name))->ignore
    partial(run.log(15200.0, localHit("A250")).alerts, [{"messageKey": "runeInThenWall"}])
    equal(run.log(15700.0, Input.cast("A24B", magitaur, None, None)).alerts, [])
    partial(
      run.log(16400.0, Input.action("A24D", magitaur, None)).alerts,
      [{"messageKey": "runeBigWall", "dueMs": 16400.0}],
    )
    equal(
      run.log(16500.0, Input.action("A24E", magitaur, None)).alerts->Array.concat(
        run.log(22900.0, localHit("A250")).alerts,
      ),
      [],
    )
  },
)

checkAsync(
  "occult-crescent-south-horn-magitaur",
  "collects distinct Rune Axe marks while tolerating an out-of-order second volley",
  async () => {
    let run = enter()
    run.log(1000.0, Input.action("A24F", magitaur, None))->ignore
    partial(
      run.log(3100.0, mark("023D", other.id, other.name)).alerts,
      [{"messageKey": "runeFirstBigTarget", "values": {"player": "Other"}}],
    )
    equal(run.log(7000.0, mark("0159", other.id, other.name)).alerts, [])
    equal(run.log(7010.0, mark("0159", other.id, other.name)).alerts, [])
    run.log(7020.0, mark("0159", "10000002", "First"))->ignore
    partial(
      run.log(7030.0, mark("0159", "10000003", "Second")).alerts,
      [
        {
          "messageKey": "runeFirstSmallTargets",
          "values": {"first": "Other", "second": "First", "third": "Second"},
        },
      ],
    )
    run.log(11100.0, Input.action("A251", magitaur, None))->ignore
    run.log(14900.0, mark("0159", "10000002", "First"))->ignore
    run.log(14910.0, mark("0159", "10000003", "Second"))->ignore
    partial(
      run.log(14920.0, mark("023D", other.id, other.name)).alerts,
      [
        {
          "messageKey": "runeSecondTargets",
          "values": {"first": "Other", "second": "First", "third": "Second"},
        },
      ],
    )
    let alert = at(run.log(16600.0, Input.action("A24E", magitaur, None)).alerts, 0)
    partial(alert, {"messageKey": "runeAvoidSmallTargets"})
    let ko = await ContentRuntime.createI18n("ko", southHorn.catalogs)
    equal(
      translatedMessage(ko, "runeAvoidSmallTargets", Some({values: ?renderValues(alert)})),
      Some("네모 칸 안에서 First, Second 피하기"),
    )
  },
)

check(
  "occult-crescent-south-horn-magitaur",
  "warns at the Lanceblow cast if the Rune Axe preview was missed",
  () => {
    let run = enter()
    run.log(1000.0, Input.action("A24F", magitaur, None))->ignore
    partial(
      run.log(15700.0, Input.cast("A24B", magitaur, None, None)).alerts,
      [{"messageKey": "magitaurIn", "dueMs": 15700.0}],
    )
  },
)

check(
  "occult-crescent-south-horn-magitaur",
  "omits unobserved second rune assignments from the personal dodge warning",
  () => {
    let run = enter()
    run.log(1000.0, Input.action("A24F", magitaur, None))->ignore
    run.log(15200.0, Input.action("A250", magitaur, None))->ignore
    partial(run.log(15250.0, localHit("A250")).alerts, [{"messageKey": "magitaurIn"}])
    equal(run.log(15300.0, localHit("A250")).alerts, [])
  },
)

[(0.0, false), (1100.0, true)]->Array.forEach(((offset, holyIvFirst)) =>
  check(
    "occult-crescent-south-horn-magitaur",
    `announces the observed Lancelight sequence with an offset of ${Driver.text(
        offset,
      )} ms and Holy IV first: ${Driver.text(holyIvFirst)}`,
    () => {
      let run = enter()
      run.log(1000.0, Input.action("A255", magitaur, None))->ignore
      let warnings = Map.fromArray([
        (1.0, "lanceNortheastOff"),
        (4.0, "lanceNortheastOn"),
        (5.0, "lanceSouthOff"),
        (8.0, "lanceSouthOn"),
        (9.0, "lanceNorthwestOff"),
        (12.0, "magitaurOut"),
      ])
      for ordinal in 1 to 12 {
        let number = Int.toFloat(ordinal)
        let at = 15100.0 +. (number -. 1.0) *. 2000.0 +. offset
        let warning = warnings->Map.get(number)
        let holyIv = number == 3.0 || number == 7.0 || number == 11.0
        if holyIv && holyIvFirst {
          run.log(at, Input.action("A257", magitaur, None))->ignore
        }
        partial(
          run.log(at, Input.action("A256", lance, None)).alerts,
          warning->Option.mapOr([], key => [{"messageKey": key, "dueMs": at}]),
        )
        if holyIv && !holyIvFirst {
          run.log(at, Input.action("A257", magitaur, None))->ignore
        }
      }
    },
  )
)

check(
  "occult-crescent-south-horn-magitaur",
  "counts Lancelight without the Holy Lance impact and clears its count on arena unseal",
  () => {
    let run = enter()
    partial(
      run.log(15100.0, Input.action("A256", lance, None)).alerts,
      [{"messageKey": "lanceNortheastOff", "dueMs": 15100.0}],
    )
    run.log(23000.0, "SystemLogMessage 29:00:7DE:00:00:00")->ignore
    partial(
      run.log(40000.0, Input.action("A256", lance, None)).alerts,
      [{"messageKey": "lanceNortheastOff", "dueMs": 40000.0}],
    )
  },
)

check(
  "occult-crescent-south-horn-magitaur",
  "recovers Holy Lance and uses Holy IV to rejoin after missed Lancelight observations",
  () => {
    let run = enter()
    run.log(1000.0, Input.action("A255", magitaur, None))->ignore
    equal(observedPhase(run.session), Some("magitaur/staff-end"))
    partial(
      run.log(2000.0, Input.gain("10F2", magitaur, local, Some("00"), Some(25.0))).alerts,
      [{"messageKey": "lanceStackMedium", "durationMs": 25000.0}],
    )
    equal(run.log(2050.0, Input.gain("10F2", magitaur, local, Some("00"), Some(25.0))).alerts, [])
    partial(
      run.log(15100.0, Input.action("A256", lance, None)).alerts,
      [{"messageKey": "lanceNortheastOff", "dueMs": 15100.0}],
    )
    equal(run.log(15200.0, Input.action("A256", lance, None)).alerts, [])
    run.log(19100.0, Input.action("A257", magitaur, None))->ignore
    run.log(19100.0, Input.action("A256", lance, None))->ignore
    partial(
      run.log(21100.0, Input.action("A256", lance, None)).alerts,
      [{"messageKey": "lanceNortheastOn", "dueMs": 21100.0}],
    )
    partial(
      run.log(23100.0, Input.action("A256", lance, None)).alerts,
      [{"messageKey": "lanceSouthOff", "dueMs": 23100.0}],
    )
    run.log(27100.0, Input.action("A257", magitaur, None))->ignore
    run.log(27100.0, Input.action("A256", lance, None))->ignore
    run.log(29100.0, Input.action("A256", lance, None))->ignore
    run.log(31100.0, Input.action("A256", lance, None))->ignore
    run.log(35100.0, Input.action("A257", magitaur, None))->ignore
    run.log(35100.0, Input.action("A256", lance, None))->ignore
    partial(
      run.log(37100.0, Input.action("A256", lance, None)).alerts,
      [{"messageKey": "magitaurOut", "dueMs": 37100.0}],
    )
  },
)
