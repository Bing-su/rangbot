open EncounterTimelineScenario
let registration = registration("dt-raid-r12s")
type expectations = {clones: dict<string>, guidance: dict<dict<string>>}
@module("$project/tests/fixtures/r12s-tether-guidance.json")
external expectedGuidance: dict<expectations> = "default"
let directions8 = CompassGeometry.directions8
let boss: Input.actor = {id: "40000001", name: "Lindwurm"}
type replicaSlot = {
  x: float,
  y: float,
  cloneId: string,
  playerId: string,
  ability: option<string>,
}
let slots = [
  (100.0, 80.0),
  (120.0, 80.0),
  (120.0, 100.0),
  (120.0, 120.0),
  (100.0, 120.0),
  (80.0, 120.0),
  (80.0, 100.0),
  (80.0, 80.0),
]
let abilities = strategy =>
  switch strategy {
  | "banana" => [
      Some("016F"),
      Some("0170"),
      None,
      Some("0170"),
      Some("016F"),
      Some("0171"),
      Some("0176"),
      Some("0171"),
    ]
  | "nukemaru" => [
      Some("016F"),
      Some("0171"),
      Some("0176"),
      Some("0171"),
      Some("016F"),
      Some("0170"),
      None,
      Some("0170"),
    ]
  | _ => [
      Some("0176"),
      Some("016F"),
      Some("0171"),
      Some("0170"),
      None,
      Some("0170"),
      Some("0171"),
      Some("016F"),
    ]
  }
let makeSlot = (pattern, index): replicaSlot => {
  let (x, y) = at(slots, index)
  let sequence = Int.toFloat(index)
  {
    x,
    y,
    cloneId: hex(1073741840.0 +. sequence)->String.toUpperCase,
    playerId: hex(268435457.0 +. sequence)->String.toUpperCase,
    ability: pattern->Array.get(index)->Option.flatMap(value => value),
  }
}
let personalSlot = makeSlot(abilities("dn"), _)
let add = (id, name, x, y) =>
  `AddCombatant 03:${id}:${name}:0:64:0000:0::0:0:1:1:0:0:0:0:${Driver.text(x)}:${Driver.text(
      y,
    )}:0:0`
let tether = (id, sourceId, targetId) =>
  `Tether 23:${sourceId}:Clone:${targetId}:Player:0000:0000:${id}:0000:0000:0000`
let observations = (~omittedPlayer=?, ~strategy="dn", ~playerIndex=4, ()) => {
  let pattern = abilities(strategy)
  let scenarioSlots = slots->Array.mapWithIndex(((x, y), ordinal): replicaSlot => {
    let offset = Int.toFloat(ordinal)
    {
      x,
      y,
      cloneId: hex(1073741840.0 +. offset)->String.toUpperCase,
      playerId: hex(268435457.0 +. offset)->String.toUpperCase,
      ability: pattern->Array.get(ordinal)->Option.flatMap(value => value),
    }
  })
  let player =
    scenarioSlots->Array.get(playerIndex)->Option.mapOr("10000005", slot => slot.playerId)
  let lines =
    [`ChangePrimaryPlayer 02:${player}:Player`, Input.action("B4DC", boss, None)]
    ->Array.concat(
      scenarioSlots->Array.map(slot => add(slot.cloneId, "Understudy", slot.x, slot.y)),
    )
    ->Array.concat([Input.cast("B4E1", boss, None, None)])
    ->Array.concat(
      scenarioSlots->Array.filterMap(slot =>
        omittedPlayer == Some(slot.playerId)
          ? None
          : Some(tether("0175", slot.cloneId, slot.playerId))
      ),
    )
    ->Array.concat([Input.action("B4D8", boss, None)])
    ->Array.concat(
      scenarioSlots->Array.filterMap(slot =>
        slot.ability->Option.map(ability =>
          tether(ability, ability == "0176" ? boss.id : slot.cloneId, boss.id)
        )
      ),
    )
    ->Array.concat(
      scenarioSlots->Array.filterMap(slot =>
        slot.ability->Option.map(ability =>
          tether("0175", ability == "0176" ? boss.id : slot.cloneId, slot.playerId)
        )
      ),
    )
  [Driver.wire(Input.zone(1.0, 0.0, "52F"))]->Array.concat(
    lines->Array.mapWithIndex((line, ordinal) => {
      let index = Int.toFloat(ordinal)
      Driver.wire(Input.log(index +. 2.0, index *. 100.0, line))
    }),
  )
}

check(
  "r12s-replication-replay",
  "collects real protocol input before a sparse tick assigns the observed no-tether player",
  () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      observations(),
      None,
      None,
    )
    let current = run.tick(10000.0)
    equal(current.contentFailures, [])
    partial(current.alerts, [{"messageKey": "replicationAssignednone"}])
    partial(
      current.sharedState,
      {"replicationCounter": 2.0, "replication2": {"plan": {"detectedStrategy": "dn"}}},
    )
  },
)

["en", "ko"]->Array.forEach(language =>
  checkAsync(
    "r12s-replication-replay",
    `preserves all initial tether instructions in ${language}`,
    async () => {
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      ["none", "dn", "banana", "nukemaru"]->Array.forEach(
        strategy => {
          directions8->Array.forEachWithIndex(
            (direction, ordinal) => {
              let run = Driver.runEncounter(
                EncounterCompiler.unknown(registration.encounter),
                observations(~strategy="dn", ~playerIndex=ordinal, ()),
                Some("r12s"),
                Some({
                  logLanguage: "unknown",
                  options: dict{"dt-raid-r12s.replication2Strategy": strategy},
                }),
              )
              run.tick(10000.0)->ignore
              let {alerts} = run
              let clone =
                alerts->Array.find(alert => alert.messageKey->String.startsWith("replicationClone"))
              let guidance =
                alerts->Array.find(alert => alert.messageKey->String.startsWith("replicationGet"))
              equal(clone->Option.isSome, true)
              equal(guidance->Option.isSome, true)
              let expectations = expectedGuidance->Dict.get(language)->Option.getOrThrow
              let directions = expectations.guidance->Dict.get(strategy)->Option.getOrThrow
              [
                (clone, expectations.clones->Dict.get(direction)->Option.getOrThrow),
                (guidance, directions->Dict.get(direction)->Option.getOrThrow),
              ]->Array.forEach(
                ((observed, expected)) => {
                  let alert = observed->Option.getOrThrow
                  partial(alert, {"severity": "info", "durationMs": 3000.0})
                  equal(
                    translatedMessage(
                      i18n,
                      alert.messageKey,
                      Some({language, values: ?renderValues(alert)}),
                    ),
                    Some(expected),
                  )
                },
              )
            },
          )
        },
      )
    },
  )
)

[
  (0.0, 3000.0, "replicationAssignedboss"),
  (7.0, 3150.0, "replicationPlacementDirection"),
]->Array.forEach(((playerIndex, personalAt, messageKey)) =>
  check(
    "r12s-replication-replay",
    `announces a personal lock at ${Driver.text(
        personalAt,
      )} plus 100 ms independently of the collection window`,
    () => {
      let run = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        observations(~strategy="dn", ~playerIndex=Int.fromFloat(playerIndex), ())->Array.slice(
          ~start=0,
          ~end=-7,
        ),
        None,
        None,
      )
      slots->Array.forEachWithIndex(
        (_, ordinal) => {
          let index = Int.toFloat(ordinal)
          let slot = personalSlot(ordinal)
          if slot.ability != None && index != playerIndex {
            run.log(
              3000.0,
              tether("0175", slot.ability == Some("0176") ? boss.id : slot.cloneId, slot.playerId),
            )->ignore
          }
        },
      )
      let personal = personalSlot(Int.fromFloat(playerIndex))
      run.log(
        personalAt,
        tether("0175", playerIndex == 0.0 ? boss.id : personal.cloneId, personal.playerId),
      )->ignore
      equal(run.tick(personalAt +. 99.0).alerts, [])
      partial(
        run.tick(personalAt +. 100.0).alerts,
        [
          {
            "messageKey": messageKey,
            "dueMs": personalAt +. 100.0,
            "durationMs": 3000.0,
            "severity": "info",
          },
        ],
      )
      run.tick(4000.0)->ignore
      equal(run.alerts->Array.filter(alert => alert.messageKey == messageKey)->Array.length, 1)
      partial(run.session.sharedState, {"replication2": {"plan": {"detectedStrategy": "dn"}}})
      equal(run.failures, [])
    },
  )
)

check(
  "r12s-replication-replay",
  "waits 200 ms before announcing the observed no-tether assignment",
  () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      observations()->Array.slice(~start=0, ~end=-7),
      None,
      None,
    )
    slots->Array.forEachWithIndex((_, index) => {
      let slot = personalSlot(index)
      if slot.ability != None {
        run.log(
          3000.0,
          tether("0175", slot.ability == Some("0176") ? boss.id : slot.cloneId, slot.playerId),
        )->ignore
      }
    })
    equal(run.tick(3199.0).alerts, [])
    partial(
      run.tick(3200.0).alerts,
      [
        {
          "messageKey": "replicationAssignednone",
          "dueMs": 3200.0,
          "durationMs": 3000.0,
          "severity": "info",
        },
      ],
    )
    equal(run.failures, [])
  },
)

[
  ("en", "B52E", "replicationReplayNear", "Near Baits"),
  ("en", "B52F", "replicationReplayFar", "Far Baits"),
  ("ko", "B52E", "replicationReplayNear", "가까운 유도"),
  ("ko", "B52F", "replicationReplayFar", "먼 유도"),
]->Array.forEach(((language, ability, messageKey, text)) =>
  checkAsync(
    "r12s-replication-replay",
    `keeps observed ${language} ${ability} bait guidance without clone assignments`,
    async () => {
      let run = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        [
          Driver.wire(Input.zone(1.0, 0.0, "52F")),
          Driver.wire(Input.log(2.0, 400.0, Input.cast(ability, boss, None, None))),
        ],
        None,
        None,
      )
      partial(
        run.session.alerts,
        [
          {
            "messageKey": messageKey,
            "speechKey": messageKey,
            "dueMs": 400.0,
            "severity": "info",
            "durationMs": 3000.0,
          },
        ],
      )
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translated(i18n, messageKey, None), Some(text))
      partial(run.session.sharedState, {"phase": "doorboss", "replication2": {"plan": Null.null}})
      equal(run.failures, [])
    },
  )
)

let resolveLockedAssignments = (run: Driver.driver) => {
  run.tick(10000.0)->ignore
  run.log(10100.0, Input.action("B4E7", boss, None))->ignore
  run.log(11000.0, Input.action("B4EC", boss, None))->ignore
  run.log(12000.0, Input.cast("B52E", boss, None, None))->ignore
  run.log(13000.0, Input.cast("B52F", boss, None, None))->ignore
  run.log(14000.0, Input.action("B922", boss, None))->ignore
  run.log(15000.0, Input.action("BE5D", boss, None))->ignore
  run.log(16000.0, Input.action("B8E1", boss, None))->ignore
  run
}
check(
  "r12s-replication-replay",
  "recovers the first reenactment from its action and ignores delayed duplicate casts",
  () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      observations(),
      None,
      None,
    )
    run.tick(10000.0)->ignore
    equal(
      run.log(11000.0, Input.action("B4EC", boss, None)).sharedState->Option.map(item =>
        item.phase
      ),
      Some("reenactment1"),
    )
    equal(
      run.log(12300.0, Input.cast("B4EC", boss, None, None)).sharedState->Option.map(item =>
        item.phase
      ),
      Some("reenactment1"),
    )
    equal(
      run.log(13600.0, Input.cast("B4EC", boss, None, None)).sharedState->Option.map(item =>
        item.phase
      ),
      Some("reenactment1"),
    )
  },
)

[
  (
    "reenactment",
    Input.action("B4EC", boss, None),
    Replay.raw({"phase": "reenactment1", "replication2": {"plan": {"detectedStrategy": "dn"}}}),
    [{"messageKey": "replicationReplayNearStacks"}],
  ),
  (
    "wipe",
    "Director 21:80000001:4000000F:52F:00:00:00",
    Replay.raw({"phase": "doorboss", "replication2": {"plan": Null.null}}),
    [{"messageKey": "replicationReplayNear"}],
  ),
]->Array.forEach(((boundary, signal, expectedState, expectedAlerts)) =>
  check(
    "r12s-replication-replay",
    `resolves collected replication evidence across ${Driver.text(
        boundary,
      )} with its encounter lifetime`,
    () => {
      let run = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        observations(),
        Some("r12s"),
        None,
      )
      let end = run.session.elapsedMs
      equal(run.session.logRuleTasks->Array.length, 1)
      run.log(end +. 50.0, signal)->ignore
      run.tick(end +. 200.0)->ignore
      let replay = run.log(end +. 300.0, Input.cast("B52E", boss, None, None))
      partial(replay.sharedState, expectedState)
      partial(replay.alerts, expectedAlerts)
      equal(run.session.logRuleTasks, [])
      equal(run.failures, [])
    },
  )
)

check(
  "r12s-replication-replay",
  "retains the second replication and collected assignments across late repeated signals",
  () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      observations(),
      None,
      None,
    )
    let collected =
      run.tick(10000.0).sharedState->Option.flatMap(state => state->Dict.get("replication2"))
    run.log(11000.0, Input.cast("B4D8", boss, None, None))->ignore
    run.log(12000.0, Input.action("B4D8", boss, None))->ignore
    let current = run.log(13000.0, Input.action("B4DC", boss, None))
    partial(current.sharedState, {"phase": "replication2", "replicationCounter": 2.0})
    equal(current.sharedState->Option.flatMap(state => state->Dict.get("replication2")), collected)
  },
)

["banana", "nukemaru"]->Array.forEach(strategy =>
  checkAsync(
    "r12s-replication-replay",
    `detects and replays every ${strategy} assignment from protocol evidence`,
    async () => {
      let i18n = await ContentRuntime.createI18n("ko", registration.catalogs)
      for roundIndex in 0 to 8 - 1 {
        let playerIndex = Int.toFloat(roundIndex)
        let run = Driver.runEncounter(
          EncounterCompiler.unknown(registration.encounter),
          observations(~strategy, ~playerIndex=Int.fromFloat(playerIndex), ()),
          Some("r12s"),
          Some({
            logLanguage: "unknown",
            options: dict{"dt-raid-r12s.replication2Strategy": strategy},
          }),
        )
        let {session: current, alerts} = resolveLockedAssignments(run)
        equal(current.contentFailures, [])
        partial(current.sharedState, {"replication2": {"plan": {"detectedStrategy": strategy}}})
        let placement =
          alerts->Array.find(alert => alert.messageKey->String.startsWith("replicationPlacement"))
        equal(placement->Option.isSome, true)
        let expectedPositions =
          strategy == "banana"
            ? ["WSW", "NNE", "E", "SSE", "WNW", "W", "W", "W"]
            : ["ENE", "E", "E", "E", "ESE", "SSW", "W", "NNW"]
        equal(
          alertValues(placement)->Option.flatMap(values => values->Dict.get("position")),
          Some(
            ContentRuntime.Text(
              EncounterScenario.at(expectedPositions, Int.fromFloat(playerIndex)),
            ),
          ),
        )
        let proteans =
          (strategy == "banana" ? [0.0, 4.0, 5.0, 7.0] : [0.0, 1.0, 3.0, 4.0])->Array.includes(
            playerIndex,
          )
        let messages = alerts->Array.map(alert => alert.messageKey)
        equal(
          messages->Array.includes(
            `replicationReplay${strategy}${Driver.text(proteans ? "Bait" : "Hitbox")}Near`,
          ),
          true,
        )
        equal(
          messages->Array.includes(
            `replicationReplay${strategy}${Driver.text(proteans ? "Bait" : "Hitbox")}Far`,
          ),
          true,
        )
        ["second", "third", "fourth"]->Array.forEach(
          step => {
            let key = `replicationFollowup${strategy}${Driver.text(step)}${Driver.text(
                proteans ? "Protean" : "Stack",
              )}`
            equal(messages->Array.includes(key), true)
            equal(
              alerts->Array.find(alert => alert.messageKey == key)->Option.map(severity),
              Some(
                if step == "third" {
                  if proteans {
                    "alert"
                  } else {
                    "info"
                  }
                } else if proteans {
                  "info"
                } else {
                  "alert"
                },
              ),
            )
          },
        )
        alerts->Array.forEach(
          alert => {
            equal(
              translatedMessage(
                i18n,
                alert.messageKey,
                Some({values: ?renderValues(alert)}),
              )->Option.isSome,
              true,
            )
          },
        )
      }
    },
  )
)

["10000005", "10000002"]->Array.forEach(omitted =>
  check(
    "r12s-replication-replay",
    `keeps an observed personal cone warning when staging ownership ${omitted} is missing`,
    () => {
      let run = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        observations(~omittedPlayer=omitted, ~strategy="dn", ~playerIndex=1, ()),
        None,
        None,
      )
      run.tick(10000.0)->ignore
      let current = run.log(10100.0, Input.action("B4E7", boss, None))
      partial(current.sharedState, {"replication2": {"plan": Null.null}})
      let key =
        omitted == "10000002" ? "replicationAssignedprojection" : "replicationPlacementDirection"
      equal(run.alerts->Array.filter(alert => alert.messageKey == key)->Array.length, 1)
      partial(current.alerts, [{"messageKey": "replicationHeavySlamLookAway"}])
      equal(current.contentFailures, [])
    },
  )
)

checkAsync(
  "r12s-replication-replay",
  "replays the stored assignment after clone positions have been removed",
  async () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      observations(),
      Some("r12s"),
      None,
    )
    run.tick(10000.0)->ignore
    slots->Array.forEachWithIndex((_, ordinal) => {
      let index = Int.toFloat(ordinal)
      let slot = personalSlot(ordinal)
      run.log(10100.0 +. index, `261 105:Remove:${Driver.text(slot.cloneId)}`)->ignore
    })
    run.log(11000.0, Input.cast("B4EC", boss, None, None))->ignore
    let current = run.log(12000.0, Input.cast("B52E", boss, None, None))
    equal(current.contentFailures, [])
    partial(current.alerts, [{"messageKey": "replicationReplayNearStacks"}])
    let instance = await ContentRuntime.createI18n("ko", registration.catalogs)
    equal(
      translatedMessage(
        instance,
        "replicationReplayNearOrder",
        Some({
          values: dict{
            "first": ContentRuntime.Text("boss"),
            "second": Text("none"),
            "third": Text("projection"),
            "fourth": Text("defamation"),
          },
        }),
      )->Option.isSome,
      true,
    )
  },
)

check(
  "r12s-replication-replay",
  "does not infer no-tether from seven locked tethers when staging ownership is missing",
  () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      observations(~omittedPlayer="10000005", ()),
      None,
      None,
    )
    let current = run.tick(10000.0)
    equal(current.alerts, [])
    partial(current.sharedState, {"replication2": {"plan": Null.null}})
    partial(current.ruleTrace, [{"reason": "insufficientEvidence"}])
  },
)

check(
  "r12s-replication-replay",
  "a lock before the ability tethers holds immediate calls through the deadline",
  () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      observations()->Array.slice(~start=0, ~end=-14),
      None,
      None,
    )
    slots->Array.forEachWithIndex((_, index) => {
      let slot = personalSlot(index)
      slot.ability->Option.forEach(
        ability => {
          let source = ability == "0176" ? boss.id : slot.cloneId
          run.log(3000.0, tether("0175", source, slot.playerId))->ignore
        },
      )
    })
    slots->Array.forEachWithIndex((_, index) => {
      let slot = personalSlot(index)
      slot.ability->Option.forEach(
        ability => {
          let source = ability == "0176" ? boss.id : slot.cloneId
          let atMs = index == 7 ? 3200.0 : 3100.0
          equal(run.log(atMs, tether(ability, source, boss.id)).alerts, [])
        },
      )
    })
    partial(run.tick(3200.0).alerts, [{"messageKey": "replicationAssignednone", "dueMs": 3200.0}])
    partial(
      run.session.sharedState,
      {"replication2": {"initialAnnounced": false, "plan": {"detectedStrategy": "dn"}}},
    )
    equal(run.failures, [])
  },
)
