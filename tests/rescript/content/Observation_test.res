open EncounterDefinition
module Input = CombatInputFixture
module Driver = EncounterDriver
let actor: Input.actor = {id: "10000001", name: "Player"}
let boss: Input.actor = {id: "40000001", name: "Boss"}
let catalog = "[messages]\nassignment=\"Assignment\""

let start = triggers => {
  let input = compilerInput({id: "combine", zoneId: Zone("123"), triggers})
  let {encounter} = EncounterCompiler.compileEncounter(input, None, {en: catalog, ko: catalog})
  let run = Driver.runEncounter(
    EncounterCompiler.unknown(encounter),
    [Driver.wire(Input.zone(1.0, 0.0, "123"))],
    None,
    None,
  )
  run.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  run
}

Vitest.verify(
  "only the leading effect starts the clock, even with two sources of the same kind",
  () => {
    let color = Observation.byTarget([("DE1", "light"), ("DE2", "dark")])
    let element = Observation.byTarget([("B79", "fire")])
    let rule = Observation.on(element(Observation.player)).withLatest(
      color(Observation.player),
    ).consume("combine", ~afterFirstMs=100.0, ((element, color)) => Show([
      authoredAlert("assignment", ~options={values: dict{"element": element, "color": color}}),
    ]))
    let run = start([rule])
    let gain = id => Input.gain(id, boss, actor, None, None)
    run.log(10.0, gain("DE1"))->ignore
    LogTest.equal(run.tick(110.0).ruleTrace, [])
    run.log(200.0, gain("B79"))->ignore
    run.log(299.0, gain("DE2"))->ignore
    EncounterScenario.partial(
      run.tick(300.0).alerts,
      [
        {
          "messageKey": "assignment",
          "dueMs": 300.0,
          "values": {"element": "fire", "color": "dark"},
        },
      ],
    )
    run.log(400.0, gain("B79"))->ignore
    let missing = run.tick(500.0)
    LogTest.equal(missing.alerts, [])
    EncounterScenario.partial(missing.ruleTrace, [{"reason": "insufficientEvidence"}])
    LogTest.equal(run.failures, [])
  },
)

Vitest.verify("player and partner share one effect collector and resolve the current link", () => {
  let color = Observation.byTarget([("DE1", "light"), ("DE2", "dark")])
  let pair = Observation.partnerOf(Observation.player, [("00EC", "far"), ("00F0", "near")])
  let own = color(Observation.player)
  let other = color(Observation.actorOf(pair))
  let rule = Observation.on(pair).withLatest(own).withLatest(other).consume(
    "colors",
    ~afterFirstMs=500.0,
    (((pair, me), partner)) => Show([
      authoredAlert(
        "assignment",
        ~options={values: dict{"me": me, "partner": partner, "distance": pair.link}},
      ),
    ]),
  )
  let run = start([rule])
  LogTest.equal(run.session.encounter.encounterLogRules->Array.length, 2)
  let gain = (target, id) => Input.gain(id, boss, target, None, None)
  let first: Input.actor = {id: "10000002", name: "First"}
  let second: Input.actor = {id: "10000003", name: "Second"}
  let tether = (other: Input.actor, id) =>
    `Tether 23:${other.id}:${other.name}:10000001:Player:0000:0000:${id}:0000:0000:0000`
  run.log(10.0, gain(actor, "DE1"))->ignore
  run.log(20.0, gain(first, "DE1"))->ignore
  run.log(100.0, tether(first, "00EC"))->ignore
  run.log(200.0, tether(second, "00F0"))->ignore
  run.log(599.0, gain(second, "DE2"))->ignore
  LogTest.equal(run.alerts, [])
  EncounterScenario.partial(
    run.tick(600.0).alerts,
    [
      {
        "messageKey": "assignment",
        "dueMs": 600.0,
        "values": {"me": "light", "partner": "dark", "distance": "near"},
      },
    ],
  )
  run.log(700.0, gain(actor, "DE2"))->ignore
  run.log(710.0, tether(second, "00EC"))->ignore
  let missing = run.tick(1210.0)
  LogTest.equal(missing.alerts, [])
  EncounterScenario.partial(missing.ruleTrace, [{"reason": "insufficientEvidence"}])
  LogTest.equal(run.failures, [])
})

Vitest.verify("a decision can request more evidence without closing the phase", () => {
  let color = Observation.byTarget([("DE1", "light"), ("DE2", "dark")])
  let rule = Observation.on(color(Observation.player)).oncePerPhase(
    "retry",
    ~phase=_ => Some("opening"),
    ~cancelOn={triggerId: One("end")},
    value => value == "light" ? MissingEvidence : Observation.show("assignment"),
  )
  let end = enemy("Boss").cast("end", ["A001"], callout("assignment"))
  let run = start([rule, end])
  let gain = id => Input.gain(id, boss, actor, None, None)
  let missing = run.log(10.0, gain("DE1"))
  EncounterScenario.partial(missing.ruleTrace, [{"reason": "insufficientEvidence"}])
  LogTest.equal(missing.alerts, [])
  EncounterScenario.partial(
    run.log(11.0, gain("DE2")).alerts,
    [{"messageKey": "assignment", "dueMs": 11.0}],
  )
  LogTest.equal(run.log(12.0, gain("DE2")).alerts, [])
  LogTest.equal(run.failures, [])
})
