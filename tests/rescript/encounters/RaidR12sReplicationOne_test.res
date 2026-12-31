open EncounterTimelineScenario
open R12sReplicationOneModel
let registration = registration("dt-raid-r12s")
let boss: Input.actor = {id: "40000001", name: "Lindwurm"}
let clone: Input.actor = {id: "40000010", name: "Lindschrat"}
let party = Array.fromInitializer(~length=8, ordinal => {
  let index = Int.toFloat(ordinal)
  `1000000${Driver.text(index +. 1.0)}`
})
let slamAt = (id, x, y) => {
  let fields = Input.action("B4D9", {...clone, id}, None)->String.split("|")
  fields->Array.setUnsafe(40, Driver.text(x))
  fields->Array.setUnsafe(41, Driver.text(y))
  fields->Array.setUnsafe(42, "0")
  fields->Array.setUnsafe(43, "0")
  fields->Array.join("|")
}
[
  ("CFB", "dark", "replicationDebuffDark", "B79"),
  ("B79", "fire", "replicationDebuffFire", "CFB"),
]->Array.forEach(((effect, debuff, messageKey, conflicting)) =>
  check("r12s-replication-one", `announces the first ${debuff} but records later conflicts`, () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      [
        Driver.wire(Input.zone(1.0, 0.0, "52F")),
        Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
      ],
      None,
      None,
    )
    let memory = () => {
      let owner = run.session.mechanicOwner->Option.getOrThrow
      let key = RuleTask.stateKey("replication-one", owner, None)
      run.session.logRuleState->InstanceStore.inspect->Map.get(key)->Option.getOrThrow
    }
    let gain = id => Input.gain(id, boss, {id: "10000001", name: "Player"}, None, None)
    partial(run.log(100.0, gain(effect)).alerts, [{"messageKey": messageKey}])
    partial(memory(), {"localState": {"debuffs": {"10000001": debuff}}})
    equal(run.log(200.0, gain(conflicting)).alerts, [])
    partial(memory(), {"localState": {"conflicting": true}})
    equal(run.log(300.0, gain(effect)).alerts, [])
    partial(memory(), {"localState": {"conflicting": true}})
    partial(
      run.tick(1400.0).alerts,
      [{"messageKey": "replicationDebuffUncertain", "dueMs": 1400.0}],
    )
  })
)

check(
  "r12s-replication-one",
  "uses the first fire clone when both valid clones are observed",
  () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      [
        Driver.wire(Input.zone(1.0, 0.0, "52F")),
        Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
        Driver.wire(
          Input.log(
            3.0,
            1.0,
            Input.gain("CFB", boss, {id: "10000001", name: "Player"}, None, None),
          ),
        ),
        Driver.wire(Input.log(4.0, 100.0, Input.action("B527", boss, None))),
      ],
      None,
      None,
    )
    run.log(150.0, "271 10F:40000010:0:00:00:105.5:105.5:0")->ignore
    run.log(151.0, "271 10F:40000011:0:00:00:110.5:110.5:0")->ignore
    run.log(200.0, slamAt("40000010", 105.5, 105.5))->ignore
    run.log(210.0, slamAt("40000011", 110.5, 110.5))->ignore
    run.log(500.0, "271 10F:40000010:0:00:00:95.5:95.5:0")->ignore
    equal(run.tick(1199.0).alerts, [])
    let current = run.tick(1200.0)
    partial(
      current.alerts,
      [
        {
          "messageKey": "replicationBaitFire",
          "dueMs": 1200.0,
          "durationMs": 3000.0,
          "values": {"first": "NW", "second": "SE"},
        },
      ],
    )
    equal(current.contentFailures, [])
  },
)

check("r12s-replication-one", "retries a missing layout after the original timer has fired", () => {
  let run = Driver.runEncounter(
    EncounterCompiler.unknown(registration.encounter),
    [
      Driver.wire(Input.zone(1.0, 0.0, "52F")),
      Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
      Driver.wire(Input.log(3.0, 100.0, Input.action("B527", boss, None))),
    ],
    None,
    None,
  )
  run.log(150.0, "271 10F:40000010:0:00:00:105.5:105.5:0")->ignore
  run.log(200.0, slamAt(clone.id, 105.5, 105.5))->ignore
  run.log(500.0, "271 10F:40000010:0:00:00:100:100:0")->ignore
  equal(run.tick(1200.0).alerts, [])
  run.log(1300.0, slamAt(clone.id, 100.0, 100.0))->ignore
  run.log(1500.0, "271 10F:40000010:0:00:00:95.5:95.5:0")->ignore
  equal(run.tick(2299.0).alerts, [])
  partial(run.tick(2300.0).alerts, [{"messageKey": "replicationBaitUncertain", "dueMs": 2300.0}])
  run.log(2400.0, slamAt(clone.id, 95.5, 95.5))->ignore
  equal(run.tick(3400.0).alerts, [])
  equal(run.failures, [])
})

check("r12s-replication-one", "does not treat missing heading as evidence of a fire clone", () => {
  let run = Driver.runEncounter(
    EncounterCompiler.unknown(registration.encounter),
    [
      Driver.wire(Input.zone(1.0, 0.0, "52F")),
      Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
      Driver.wire(
        Input.log(3.0, 1.0, Input.gain("CFB", boss, {id: "10000001", name: "Player"}, None, None)),
      ),
      Driver.wire(Input.log(4.0, 100.0, Input.action("B527", boss, None))),
    ],
    None,
    None,
  )
  run.log(150.0, "261 105:Add:40000010:PosX:105:PosY:105:PosZ:0")->ignore
  run.log(200.0, slamAt("40000010", 105.0, 105.0))->ignore
  run.log(500.0, "261 105:Change:40000010:PosX:105:PosY:105:PosZ:0")->ignore
  equal(run.tick(1200.0).alerts, [])
  run.log(1250.0, "261 105:Add:40000011:PosX:95.5:PosY:95.5:PosZ:0")->ignore
  run.log(1300.0, slamAt("40000011", 95.5, 95.5))->ignore
  run.log(1800.0, "261 105:Change:40000011:PosX:95.5:PosY:95.5:PosZ:0")->ignore
  equal(run.tick(2299.0).alerts, [])
  partial(
    run.tick(2300.0).alerts,
    [
      {
        "messageKey": "replicationBaitFire",
        "dueMs": 2300.0,
        "durationMs": 3000.0,
        "values": {"first": "NW", "second": "SE"},
      },
    ],
  )
  equal(run.failures, [])
})

check(
  "r12s-replication-one",
  "does not use a replacement clone's position for an earlier slam",
  () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      [
        Driver.wire(Input.zone(1.0, 0.0, "52F")),
        Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
        Driver.wire(
          Input.log(
            3.0,
            1.0,
            Input.gain("CFB", boss, {id: "10000001", name: "Player"}, None, None),
          ),
        ),
        Driver.wire(Input.log(4.0, 100.0, Input.action("B527", boss, None))),
      ],
      None,
      None,
    )
    run.log(150.0, "271 10F:40000010:0:00:00:105.5:105.5:0")->ignore
    run.log(200.0, slamAt("40000010", 105.5, 105.5))->ignore
    run.log(300.0, "261 105:Remove:40000010")->ignore
    run.log(400.0, "261 105:Add:40000010")->ignore
    run.log(500.0, "271 10F:40000010:0:00:00:95.5:95.5:0")->ignore
    let current = run.tick(1200.0)
    equal(current.alerts, [])
    equal(current.contentFailures, [])
  },
)

check(
  "r12s-replication-one",
  "requires full party evidence to establish an unmarked assignment and ignores exact refreshes",
  () => {
    let state = ref(initialReplicationOne())
    party
    ->Array.slice(~start=0, ~end=6)
    ->Array.forEachWithIndex((id, ordinal) => {
      let index = Int.toFloat(ordinal)
      state := collectDebuff(state.contents, id, index < 2.0 ? R12sReplicationOneModel.Fire : Dark)
    })
    equal(replicationAssignment(state.contents, Some("10000008"), None), "unknown")
    equal(replicationAssignment(state.contents, Some("10000008"), Some(party)), "unmarked")
    equal(collectDebuff(state.contents, "10000001", Fire), state.contents)
    equal(
      replicationAssignment(
        collectDebuff(state.contents, "10000001", Dark),
        Some("10000008"),
        Some(party),
      ),
      "unknown",
    )
  },
)

[false, true]->Array.forEach(roster =>
  check(
    "r12s-replication-one",
    `reports an unmarked player only with complete roster=${Driver.text(roster)}`,
    () => {
      let prefix = [
        Driver.wire(Input.zone(1.0, 0.0, "52F")),
        Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000008:Player")),
      ]
      let run = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        prefix,
        None,
        None,
      )
      if roster {
        run.log(0.0, `PartyList 0B:8:${Driver.text(party->Array.join(":"))}`)->ignore
      }
      party
      ->Array.slice(~start=0, ~end=6)
      ->Array.forEachWithIndex(
        (id, ordinal) => {
          let index = Int.toFloat(ordinal)
          run.log(
            1.0 +. index *. 200.0,
            Input.gain(index < 2.0 ? "B79" : "CFB", boss, {id, name: "Other"}, None, None),
          )->ignore
        },
      )
      let current = run.tick(1301.0)
      partial(
        current.alerts,
        [{"messageKey": roster ? "replicationDebuffUnmarked" : "replicationDebuffUncertain"}],
      )
    },
  )
)

check(
  "r12s-replication-one",
  "keeps inner/outer plans separate and declines a center or cardinal observation",
  () => {
    equal(
      fireLayout({x: 105.0, y: 105.0}),
      {"fireIn": "SE", "fireOut": "NW", "darkIn": "NW", "darkOut": "SE"},
    )
    equal(
      fireLayout({x: 110.0, y: 110.0}),
      {"fireIn": "NW", "fireOut": "SE", "darkIn": "SE", "darkOut": "NW"},
    )
    equal(fireLayout({x: 100.0, y: 100.0}), None)
    equal(fireLayout({x: 100.0, y: 110.0}), None)
  },
)

[
  ("CFB", "replicationBaitFire", "NW", "SE"),
  ("B79", "replicationBaitDark", "SE", "NW"),
]->Array.forEach(((effect, messageKey, first, second)) =>
  check(
    "r12s-replication-one",
    `uses the observed fire clone's latest position for ${effect}`,
    () => {
      let {session: current} = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        [
          Driver.wire(Input.zone(1.0, 0.0, "52F")),
          Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
          Driver.wire(
            Input.log(
              3.0,
              1.0,
              Input.gain(effect, boss, {id: "10000001", name: "Player"}, None, None),
            ),
          ),
          Driver.wire(Input.log(4.0, 100.0, Input.action("B527", boss, None))),
          Driver.wire(Input.log(5.0, 150.0, "271 10F:40000010:0:00:00:105.5:105.5:0")),
          Driver.wire(Input.log(6.0, 200.0, slamAt(clone.id, 105.5, 105.5))),
          Driver.wire(Input.log(7.0, 500.0, "271 10F:40000010:0:00:00:95.5:95.5:0")),
          Driver.wire(Input.tick(8.0, 1200.0)),
        ],
        None,
        None,
      )
      partial(
        current.alerts,
        [{"messageKey": messageKey, "values": {"first": first, "second": second}}],
      )
      equal(current.contentFailures, [])
    },
  )
)

[
  (86.9, "EastWest"),
  (87.0, "NorthSouth"),
  (113.0, "NorthSouth"),
  (113.1, "EastWest"),
]->Array.forEach(((x, location)) =>
  check(
    "r12s-replication-one",
    `uses the actual cast x=${Driver.text(x)} for Winged Scourge`,
    () => {
      [("B4DA", "NorthSouth"), ("B4DB", "EastWest")]->Array.forEach(
        ((ability, axis)) => {
          let fields = Input.cast(ability, clone, None, None)->String.split(":")
          fields->Array.setUnsafe(8, Driver.text(x))
          let {session: current} = Driver.runEncounter(
            EncounterCompiler.unknown(registration.encounter),
            [
              Driver.wire(Input.zone(1.0, 0.0, "52F")),
              Driver.wire(Input.log(2.0, 100.0, fields->Array.join(":"))),
            ],
            None,
            None,
          )
          partial(
            current.alerts,
            [{"messageKey": `replicationWinged${location}${Driver.text(axis)}`}],
          )
        },
      )
    },
  )
)

let startMarkCheck = () =>
  Driver.runEncounter(
    EncounterCompiler.unknown(registration.encounter),
    [
      Driver.wire(Input.zone(1.0, 0.0, "52F")),
      Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
    ],
    None,
    None,
  )
let peer = id => Input.gain(id, boss, {id: "10000002", name: "Other"}, None, None)
let mine = Input.gain("B79", boss, {id: "10000001", name: "Player"}, None, None)

[true, false]->Array.forEach(personalFirst =>
  [true, false]->Array.forEach(conflict =>
    check(
      "r12s-replication-one",
      `personal first=${Driver.text(personalFirst)}, conflicting peer=${Driver.text(conflict)}`,
      () => {
        let run = startMarkCheck()
        let marks = [peer("CFB"), peer(conflict ? "B79" : "CFB")]
        let lines = personalFirst ? [mine, ...marks] : [...marks, mine]
        lines->Array.forEachWithIndex(
          (line, i) => {
            let frame = run.log(100.0 +. 100.0 *. Int.toFloat(i), line)
            if i == (personalFirst ? 0 : 2) {
              partial(frame.alerts, [{"messageKey": "replicationDebuffFire"}])
            } else {
              equal(frame.alerts, [])
            }
          },
        )
        equal(run.tick(1399.0).alerts, [])
        let due = run.tick(1400.0)
        if conflict {
          partial(due.alerts, [{"messageKey": "replicationDebuffUncertain", "dueMs": 1400.0}])
          partial(due.ruleTrace, [{"reason": "insufficientEvidence"}])
        } else {
          equal(due.alerts, [])
        }
        equal(run.tick(1600.0).alerts, [])
        equal(run.failures, [])
      },
    )
  )
)

check(
  "r12s-replication-one",
  "a contradictory peer mark after the check cannot schedule another first check",
  () => {
    let run = startMarkCheck()
    run.log(100.0, peer("CFB"))->ignore
    run.log(200.0, mine)->ignore
    equal(run.tick(1400.0).alerts, [])
    equal(run.log(1401.0, peer("B79")).alerts, [])
    equal(run.tick(2701.0).alerts, [])
    equal(run.failures, [])
  },
)
