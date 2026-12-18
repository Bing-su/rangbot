open EncounterTimelineScenario
let registration = registration("dt-raid-r12s")
let boss: Input.actor = {id: "40000001", name: "Lindwurm"}
let zone = Driver.wire(Input.zone(1.0, 0.0, "52F"))
let actionTowardNorth = (abilityId, family, ~missing=false, ()) => {
  let fields = Input.action(abilityId, boss, None)->String.split("|")
  fields->Array.setUnsafe(0, family)
  fields->Array.setUnsafe(30, "100")
  fields->Array.setUnsafe(31, missing ? "" : "90")
  fields->Array.setUnsafe(40, "100")
  fields->Array.setUnsafe(41, "100")
  fields->Array.join("|")
}
[("B521", "S"), ("B522", "E"), ("B523", "N"), ("B524", "W")]->Array.forEach(((
  ability,
  direction,
)) =>
  check("r12s-sobat", `uses both recorded positions for ${ability}`, () => {
    ["21", "22"]->Array.forEach(
      family => {
        let {session: current} = Driver.runEncounter(
          EncounterCompiler.unknown(registration.encounter),
          [zone, Driver.wire(Input.log(2.0, 100.0, actionTowardNorth(ability, family, ())))],
          None,
          None,
        )
        partial(
          current.alerts,
          [{"messageKey": "getBehindDirection", "values": {"direction": direction}}],
        )
        equal(current.contentFailures, [])
      },
    )
  })
)

check(
  "r12s-sobat",
  "keeps a general rear instruction when the action's target position is unavailable",
  () => {
    let {session: current} = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      [
        zone,
        Driver.wire(Input.log(2.0, 100.0, actionTowardNorth("B522", "22", ~missing=true, ()))),
      ],
      None,
      None,
    )
    partial(current.alerts, [{"messageKey": "global.getBehind"}])
  },
)

[(100.0, "getBehindDirection"), (2000.0, "global.getBehind")]->Array.forEach(((
  castAt,
  messageKey,
)) =>
  check(
    "r12s-sobat",
    `uses fresh heading evidence and degrades stale evidence at ${Driver.text(castAt)}ms`,
    () => {
      let {session: current} = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        [
          zone,
          Driver.wire(Input.log(2.0, 0.0, "271 10F:40000001:0:00:00:100:100:0")),
          Driver.wire(Input.log(3.0, castAt, Input.cast("B527", boss, None, None))),
          Driver.wire(Input.tick(4.0, castAt +. 100.0)),
        ],
        None,
        None,
      )
      partial(current.alerts, [{"messageKey": messageKey}])
      equal(current.contentFailures, [])
    },
  )
)

[
  ("13", "finisherTankCleaves", "alert"),
  ("18", "finisherTankCleaves", "info"),
  ("19", "global.avoidTankCleave", "info"),
]->Array.forEach(((job, messageKey, severity)) =>
  check("r12s-sobat", `delivers Esoteric Finisher at cast completion for job ${job}`, () => {
    let {frames, session: current} = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      [
        zone,
        Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
        Driver.wire(
          Input.log(
            3.0,
            1.0,
            `AddCombatant 03:10000001:Player:${job}:64:0000:0::0:0:1:1:0:0:0:0:100:100:0:0`,
          ),
        ),
        Driver.wire(Input.log(4.0, 100.0, Input.cast("B525", boss, None, None))),
        Driver.wire(Input.tick(5.0, 1599.0)),
        Driver.wire(Input.tick(6.0, 1600.0)),
      ],
      None,
      None,
    )
    equal(frames->Array.get(4)->Option.map(item => item.alerts), [])
    partial(current.alerts, [{"messageKey": messageKey, "severity": severity, "dueMs": 1600.0}])
  })
)

check("r12s-sobat", "keeps the finisher silent when no role is known at cast completion", () => {
  let run = Driver.runEncounter(
    EncounterCompiler.unknown(registration.encounter),
    [
      zone,
      Driver.wire(Input.log(2.0, 100.0, Input.cast("B525", boss, None, None))),
      Driver.wire(Input.tick(3.0, 1600.0)),
    ],
    None,
    None,
  )
  equal(run.failures, [])
  equal(run.alerts, [])
  contains(
    run.session.ruleTrace,
    someObject({"ruleId": "esoteric-finisher", "reason": "insufficientEvidence", "atMs": 1600.0}),
  )
})

checkAsync(
  "r12s-sobat",
  "reads the role learned during a Korean cast in live input and routed replay",
  async () => {
    let inputs = [
      zone,
      Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
      Driver.wire(
        Input.log(
          3.0,
          100.0,
          Input.cast("B525", {...boss, name: "린드블룸"}, None, Some({castTimeSeconds: 2.25})),
        ),
      ),
      Driver.wire(
        Input.log(
          4.0,
          2000.0,
          "AddCombatant 03:10000001:Player:13:64:0000:0::0:0:1:1:0:0:0:0:100:100:0:0",
        ),
      ),
      Driver.wire(Input.tick(5.0, 2349.0)),
      Driver.wire(Input.tick(6.0, 2350.0)),
    ]
    let sourceId = "finisher"
    let context: option<Driver.context> = Some({logLanguage: "ko"})
    let live = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      inputs,
      Some(sourceId),
      context,
    )
    let {id, zoneIds, encounter} = registration
    let route: EncounterRouter.route = {
      id,
      zoneIds,
      encounter: EncounterCompiler.unknown(encounter),
    }
    let routed = Replay.runRouted(
      [route],
      sourceId,
      inputs->Array.map(routedInput(sourceId, _)),
      Some({logLanguage: "ko"}),
    )
    [live.frames, routed.frames->Array.map(frame => frame.state.session)]->Array.forEach(frames => {
      equal(frames->Array.slice(~start=0, ~end=5)->Array.flatMap(frame => frame.alerts), [])
      partial(
        frames->Array.get(5)->Option.map(item => item.alerts),
        [
          {
            "messageKey": "finisherTankCleaves",
            "speechKey": "finisherTankCleaves",
            "severity": "alert",
            "dueMs": 2350.0,
            "durationMs": 3000.0,
          },
        ],
      )
      equal(frames->Array.flatMap(frame => frame.contentFailures), [])
    })
    let i18n = await ContentRuntime.createI18n("ko", registration.catalogs)
    equal(translated(i18n, "finisherTankCleaves", None), Some("광역 탱버"))
    equal(
      translatedMessage(i18n, "finisherTankCleaves", Some({language: "en"})),
      Some("Tank Buster Cleaves"),
    )
  },
)

check(
  "r12s-sobat",
  "matches only Lindwurm and suppresses repeated kicks after the first receipt",
  () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      [
        zone,
        Driver.wire(Input.log(2.0, 10.0, Input.cast("B527", {...boss, name: "Other"}, None, None))),
        Driver.wire(Input.log(3.0, 20.0, Input.cast("B527", boss, None, None))),
        Driver.wire(Input.log(4.0, 50.0, Input.cast("B527", boss, None, None))),
        Driver.wire(Input.tick(5.0, 119.0)),
        Driver.wire(Input.tick(6.0, 120.0)),
        Driver.wire(Input.log(7.0, 250.0, Input.cast("B527", boss, None, None))),
        Driver.wire(Input.tick(8.0, 350.0)),
      ],
      None,
      None,
    )
    equal(run.frames->Array.get(4)->Option.map(item => item.alerts), [])
    partial(run.alerts, [{"dueMs": 120.0, "messageKey": "global.getBehind"}])
    equal(run.failures, [])
  },
)
