open EncounterDefinition
module Driver = EncounterDriver
module Input = CombatInputFixture
module Lab = ObservationLab
module Cases = ObservationCases
let equal = LogTest.equal
let partial = EncounterScenario.partial
let catalog = "[messages]\nsequence=\"Sequence\"\npair=\"Pair\"\nuncertain=\"Unknown\"\nconsistent=\"OK\""
let shared = (program: Lab.program<_>) =>
  compilerInput({
    id: "lab",
    zoneId: Zone("123"),
    initialState: program.initial,
    triggers: program.rules->Array.map(Lab.trigger),
  })
let local = triggers => compilerInput({id: "lab", zoneId: Zone("123"), triggers})
let compile = definition => {
  let {encounter} = EncounterCompiler.compileEncounter(definition, None, {en: catalog, ko: catalog})
  EncounterCompiler.unknown(encounter)
}
let session = encounter =>
  Driver.runEncounter(encounter, [Driver.wire(Input.zone(1.0, 0.0, "123"))], None, None)
let start = definition => session(compile(definition))
let boss: Input.actor = {id: "40000001", name: "Sally the Sweeper"}
let player: Input.actor = {id: "10000001", name: "Player"}
let gain = id => Input.gain(id, boss, player, None, None)
let pair = (a, b, id) => `Tether 23:${a}:One:${b}:Two:0000:0000:${id}:0000:0000:0000`

let compare = (name, sally, darkLight, replication) => {
  let check = (title, f) => Vitest.verify(name ++ " / " ++ title, f)
  check("Sally consumes overflow and starts over, independently per session", () => {
    let compiled = compile(sally)
    let a = session(compiled)
    let b = session(compiled)
    let cast = (run: Driver.driver, time, id) => run.log(time, Input.cast(id, boss, None, None))
    ["9636", "9637", "9638", "9637", "9638"]->Array.forEachWithIndex((id, i) =>
      cast(a, Int.toFloat(i) +. 1.0, id)->ignore
    )
    cast(b, 1.0, "9636")->ignore
    let overflow = cast(a, 10.0, "9639")
    equal(overflow.alerts, [])
    partial(overflow.ruleTrace, [{"reason": "insufficientEvidence"}])
    cast(b, 12.0, "9637")->ignore
    cast(b, 13.0, "9638")->ignore
    partial(
      cast(b, 14.0, "963B").alerts,
      [
        {
          "messageKey": "sequence",
          "values": {"first": "cardinals", "second": "in", "third": "out"},
        },
      ],
    )
    cast(a, 20.0, "9636")->ignore
    cast(a, 21.0, "9637")->ignore
    cast(a, 22.0, "9638")->ignore
    partial(
      cast(a, 23.0, "9639").alerts,
      [
        {
          "messageKey": "sequence",
          "values": {"first": "out", "second": "in", "third": "cardinals"},
        },
      ],
    )
    equal(a.failures, [])
    equal(b.failures, [])
  })
  check("P11S joins a late color to the second tether at the first deadline", () => {
    let run = start(darkLight)
    run.log(100.0, pair("10000003", "10000004", "00EC"))->ignore
    run.log(200.0, pair("10000002", "10000001", "00F1"))->ignore
    run.log(599.0, gain("DE3"))->ignore
    equal(run.alerts, [])
    partial(
      run.tick(600.0).alerts,
      [
        {
          "messageKey": "pair",
          "dueMs": 600.0,
          "values": {"partner": "10000002", "distance": "near", "color": "light"},
        },
      ],
    )
    equal(run.tick(700.0).alerts, [])
    equal(run.failures, [])
  })
  [("CFB", "consistent"), ("B79", "uncertain")]->Array.forEach(((second, key)) =>
    check("R12S repeated marks remain " ++ key, () => {
      let run = start(replication)
      run.log(10.0, gain("CFB"))->ignore
      run.log(20.0, gain(second))->ignore
      run.log(30.0, gain("CFB"))->ignore
      let result = run.tick(1310.0)
      partial(result.alerts, [{"messageKey": key, "dueMs": 1310.0}])
      equal(run.failures, [])
    })
  )
}

compare("observation", shared(Cases.sally), shared(Cases.darkLight), shared(Cases.replication))
compare(
  "memory",
  shared(MemoryCases.sally),
  shared(MemoryCases.darkLight),
  shared(MemoryCases.replication),
)

compare(
  "local",
  local([LocalCases.sally]),
  local([LocalCases.darkLight()]),
  local([LocalCases.replication]),
)

let boundary = (id, ability) =>
  bindAbility({
    id,
    eventKind: StartsUsing,
    match: {abilityId: One(ability)},
    postRun: (_): decision<unit> => {},
  })

Vitest.verify("local / reopening removes only the previous round's facts and pending call", () => {
  let run = start(
    local([
      boundary("open", "A001"),
      boundary("close", "A002"),
      LocalCases.darkLight(~round={startOn: "open", endOn: "close"}, ()),
      LocalCases.replication,
    ]),
  )
  let phase = (time, id) => run.log(time, Input.cast(id, boss, None, None))->ignore
  let link = pair("10000001", "10000002", "00EC")
  phase(10.0, "A001")
  run.log(20.0, gain("CFB"))->ignore
  run.log(30.0, gain("DE1"))->ignore
  run.log(40.0, link)->ignore
  phase(100.0, "A001")
  run.log(110.0, link)->ignore
  equal(run.tick(540.0).alerts, [])
  let missing = run.tick(610.0)
  partial(missing.ruleTrace, [{"reason": "insufficientEvidence"}])
  equal(missing.alerts, [])
  run.log(620.0, gain("DE1"))->ignore
  run.log(630.0, link)->ignore
  phase(640.0, "A002")
  equal(run.tick(1130.0).alerts, [])
  partial(run.tick(1320.0).alerts, [{"messageKey": "consistent"}])
  equal(run.failures, [])
})

Vitest.verify("local / removing the pair mechanic leaves the mark decision intact", () => {
  let run = start(local([LocalCases.replication]))
  run.log(10.0, gain("CFB"))->ignore
  run.log(20.0, gain("DE1"))->ignore
  run.log(30.0, pair("10000001", "10000002", "00F0"))->ignore
  equal(run.tick(530.0).alerts, [])
  partial(run.tick(1310.0).alerts, [{"messageKey": "consistent"}])
  equal(run.session.sharedState, dict{})
  equal(run.failures, [])
})

compare(
  "explicit facts",
  local([ExplicitFacts.sally]),
  local([ExplicitFacts.darkLight()]),
  local([ExplicitFacts.replication]),
)

Vitest.verify("facts / consuming a triple preserves both assignments for the same actor", () => {
  let models = FactLab.triple(LabMechanics.models)
  let mixed = FactLab.mechanic("mixed", registry => {
    let color = FactLab.remember(registry, FactLab.byTarget(LabMechanics.colors))
    let sequence = FactLab.remember(registry, models)
    let mark = FactLab.remember(registry, FactLab.byTarget(LabMechanics.marks))
    let again = FactLab.remember(registry, models)
    [
      LocalMechanic.listen(
        LabMechanics.finishers,
        ~resolve=(memory, _) => {
          let {steps, cleared} = sequence(memory)
          let key = switch (
            steps,
            again(memory).steps,
            color(memory)(player.id),
            mark(memory)(player.id),
          ) {
          | (Some(("out", "in", "cardinals")), Some(_), Some("light"), Some("fire")) => "consistent"
          | (None, None, Some("light"), Some("fire")) => "pair"
          | _ => "uncertain"
          }
          announce(key, ~state=cleared)
        },
        (),
      ),
    ]
  })
  let run = start(local([mixed]))
  run.log(1.0, gain("DE1"))->ignore
  run.log(2.0, gain("B79"))->ignore
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))
  cast(3.0, "9636")->ignore
  cast(4.0, "9637")->ignore
  cast(5.0, "9638")->ignore
  partial(cast(6.0, "9639").alerts, [{"messageKey": "consistent"}])
  partial(cast(7.0, "9639").alerts, [{"messageKey": "pair"}])
  equal(run.failures, [])
})

compare(
  "automatic facts",
  local([AutoCases.sally]),
  local([AutoCases.darkLight()]),
  local([AutoCases.replication]),
)

Vitest.verify("automatic facts / independent deadlines share one observation", () => {
  let marks = FactLab.consistent(LabMechanics.marks)
  let check = delay =>
    AutoFacts.on(LabMechanics.marks, ~using=marks, ~afterFirstMs=delay, (consistent, _) =>
      announce(consistent ? "consistent" : "uncertain")
    )
  let rule = AutoFacts.mechanic("two-deadlines", [check(100.0), check(300.0)])
  let run = start(local([rule]))
  run.log(10.0, gain("CFB"))->ignore
  partial(run.tick(110.0).alerts, [{"messageKey": "consistent", "dueMs": 110.0}])
  run.log(150.0, gain("B79"))->ignore
  partial(run.tick(250.0).alerts, [{"messageKey": "uncertain", "dueMs": 250.0}])
  partial(run.tick(310.0).alerts, [{"messageKey": "uncertain", "dueMs": 310.0}])
  equal(run.tick(450.0).alerts, [])
  equal(run.failures, [])
})

Vitest.verify(
  "automatic facts / reusing a query in a different slot never redirects the first reader",
  () => {
    let color = AutoCases.myColor
    let mark = AutoFacts.at(FactLab.byTarget(LabMechanics.marks), player.id)
    let build = (id, query, expected) =>
      AutoFacts.mechanic(
        id,
        [
          AutoFacts.on(LabMechanics.finishers, ~using=query, (observed, _) =>
            announce(observed == expected ? "consistent" : "uncertain")
          ),
        ],
      )
    let a = build("first", AutoFacts.both(color, mark), (Some("light"), Some("fire")))
    let b = build("second", AutoFacts.both(mark, color), (Some("fire"), Some("light")))
    let run = start(local([a, b]))
    run.log(1.0, gain("DE1"))->ignore
    run.log(2.0, gain("B79"))->ignore
    let result = run.log(3.0, Input.cast("9639", boss, None, None))
    partial(result.alerts, [{"messageKey": "consistent"}, {"messageKey": "consistent"}])
    equal(run.failures, [])
  },
)
