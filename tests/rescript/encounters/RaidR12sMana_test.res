open EncounterTimelineScenario
open R12sManaModel
let registration = registration("dt-raid-r12s")
let boss: Input.actor = {id: "40000001", name: "Lindwurm"}
let add = (id, npc) =>
  `AddCombatant 03:${id}:Mana Sphere:0:64:0000:0::0:${npc}:1:1:0:0:0:0:90:100:0:0`
let position = (id, x) => `264 108:${id}:B4FD:00000001:1:${Driver.text(x)}:100:0:0:E0000000`
let first = "40000010"
let second = "40000011"
let sphere = (element, x): sphere => {
  element,
  point: Null.make(({x, y: 100.0}: CompassGeometry.point)),
}
let pair = (one, two) => dict{"first": one, "second": two}

[(Water, Fire, "E"), (Water, Lightning, "E"), (Fire, Wind, "W")]->Array.forEach(((
  one,
  two,
  blackHole,
)) =>
  check(
    "r12s-mana",
    `solves close ${elementKey(one)}/${elementKey(two)} evidence independently of arrival order`,
    () => {
      let first = sphere(one, 84.0)
      let second = sphere(two, 86.0)
      let solved = solveMana(pair(first, second))
      partial(solved, {"popSide": "E", "blackHole": blackHole})
      equal(solveMana(dict{"second": second, "first": first}), solved)
    },
  )
)
[(Water, Wind), (Fire, Lightning), (Lightning, Wind), (Fire, Fire)]->Array.forEach(((one, two)) =>
  check(
    "r12s-mana",
    `declines contradictory close ${elementKey(one)}/${elementKey(two)} evidence`,
    () => equal(solveMana(pair(sphere(one, 84.0), sphere(two, 86.0))), None),
  )
)
check(
  "r12s-mana",
  "preserves source rounding at the close-distance boundary and requires one platform",
  () => {
    let second = sphere(Fire, 86.0)
    equal(solveMana(pair(sphere(Water, 83.51), second))->Option.isSome, true)
    equal(solveMana(pair(sphere(Water, 83.5), second)), None)
    equal(solveMana(pair(sphere(Water, 104.0), second)), None)
  },
)

check("r12s-mana", "remembers the solved side after a sphere leaves", () => {
  let run = createDriver(registration, "r12s", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "52F")))->ignore
  run.log(2.0, add(first, "19206"))->ignore
  run.log(3.0, add(second, "19209"))->ignore
  run.log(100.0, position(first, 84.0))->ignore
  run.log(150.0, position(second, 86.0))->ignore
  run.log(
    200.0,
    `RemoveCombatant 04:${first}:Mana Sphere:0:64:0000:0::0:19206:1:1:0:0:0:0:90:100:0:0`,
  )->ignore
  partial(
    run.log(600.0, Input.action("B501", boss, None)).alerts,
    [{"messageKey": "manaMovePlan", "values": {"next": "W"}}],
  )
})

["alpha", "beta"]->Array.forEach(mutation =>
  checkAsync(
    "r12s-mana",
    `remembers the ${mutation} shape plan for black-hole and movement followups`,
    async () => {
      let {frames, session: current} = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        [
          Driver.wire(Input.zone(1.0, 0.0, "52F")),
          Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
          Driver.wire(
            Input.log(
              3.0,
              1.0,
              Input.gain(
                mutation == "alpha" ? "12A1" : "12A3",
                boss,
                {id: "10000001", name: "Player"},
                None,
                None,
              ),
            ),
          ),
          Driver.wire(Input.log(4.0, 2.0, add(first, "19206"))),
          Driver.wire(Input.log(5.0, 3.0, add(second, "19209"))),
          Driver.wire(Input.log(6.0, 100.0, position(first, 84.0))),
          Driver.wire(Input.log(7.0, 101.0, position(first, 84.0))),
          Driver.wire(Input.log(8.0, 150.0, position(second, 86.0))),
          Driver.wire(
            Input.log(9.0, 200.0, Input.action("B4FD", {id: first, name: "Mana Sphere"}, None)),
          ),
          Driver.wire(Input.tick(10.0, 400.0)),
          Driver.wire(Input.log(11.0, 500.0, Input.action("B507", boss, None))),
          Driver.wire(Input.log(12.0, 600.0, Input.action("B501", boss, None))),
        ],
        None,
        None,
      )
      partial(
        frames->Array.get(9)->Option.map(item => item.alerts),
        [
          {
            "messageKey": `manaShapes${mutation}Plan`,
            "durationMs": 8300.0,
            "values": {"popSide": "E", "blackHole": "E"},
          },
        ],
      )
      partial(
        frames->Array.get(10)->Option.map(item => item.alerts),
        [{"messageKey": `manaBlackHole${mutation}Plan`, "durationMs": 15000.0}],
      )
      partial(current.alerts, [{"messageKey": "manaMovePlan", "values": {"next": "W"}}])
      let i18n = await ContentRuntime.createI18n("ko", registration.catalogs)
      let elementAlert =
        frames
        ->Array.get(9)
        ->Option.map(item => item.alerts)
        ->Option.flatMap(values => values->Array.get(0))
      equal(
        translatedMessage(
          i18n,
          elementAlert->Option.map(alert => alert.SessionFrame.messageKey)->Option.getOr("missing"),
          Some({values: ?alertValues(elementAlert)}),
        )->Option.isSome,
        true,
      )
      equal(current.contentFailures, [])
    },
  )
)

check(
  "r12s-mana",
  "does not turn repeated position packets for one sphere into a two-sphere plan",
  () => {
    let {frames, session: current} = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      [
        Driver.wire(Input.zone(1.0, 0.0, "52F")),
        Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
        Driver.wire(
          Input.log(
            3.0,
            1.0,
            Input.gain("12A1", boss, {id: "10000001", name: "Player"}, None, None),
          ),
        ),
        Driver.wire(Input.log(4.0, 2.0, add(first, "19206"))),
        Driver.wire(Input.log(5.0, 100.0, position(first, 84.0))),
        Driver.wire(Input.log(6.0, 101.0, position(first, 84.0))),
        Driver.wire(
          Input.log(7.0, 200.0, Input.action("B4FD", {id: first, name: "Mana Sphere"}, None)),
        ),
        Driver.wire(
          Input.log(8.0, 300.0, Input.action("B4FD", {id: second, name: "Mana Sphere"}, None)),
        ),
        Driver.wire(Input.tick(9.0, 399.0)),
        Driver.wire(Input.tick(10.0, 400.0)),
        Driver.wire(Input.tick(11.0, 500.0)),
      ],
      None,
      None,
    )
    partial(current.sharedState, {"mana": {"plan": Null.null}})
    equal(frames->Array.get(8)->Option.map(frame => frame.alerts), Some([]))
    partial(
      frames->Array.get(9)->Option.map(frame => frame.alerts),
      [{"messageKey": "manaShapesalpha"}],
    )
    equal(current.alerts, [])
  },
)

check(
  "r12s-mana",
  "does not select beta instructions without a personal mutation observation",
  () => {
    let {session: current} = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      [
        Driver.wire(Input.zone(1.0, 0.0, "52F")),
        Driver.wire(Input.log(2.0, 1.0, Input.cast("B52B", boss, None, None))),
      ],
      None,
      None,
    )
    equal(current.alerts, [])
    partial(current.ruleTrace, [{"reason": "insufficientEvidence"}])
  },
)

[
  ("12A1", "alpha", "B52B", "Near", "칼끝딜"),
  ("12A1", "alpha", "B52C", "Far", "밑으로 이동"),
  ("12A3", "beta", "B52B", "Near", "베타"),
  ("12A3", "beta", "B52C", "Far", "베타"),
]->Array.forEach(((effect, mutation, ability, distance, spoken)) =>
  checkAsync(
    "r12s-mana",
    `keeps personal ${effect} ${mutation}/${ability} display and speech separate`,
    async () => {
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
          Driver.wire(Input.log(4.0, 100.0, Input.cast(ability, boss, None, None))),
        ],
        None,
        None,
      )
      let key = `manaNetherworld${mutation}${distance}`
      partial(
        current.alerts,
        [{"messageKey": key, "speechKey": `${key}Speech`, "severity": "alert", "dueMs": 100.0}],
      )
      let i18n = await ContentRuntime.createI18n("ko", registration.catalogs)
      equal(
        translated(i18n, `${key}Speech`, None)->Option.mapOr(
          false,
          text => text->String.includes(spoken),
        ),
        true,
      )
      equal(current.contentFailures, [])
    },
  )
)
