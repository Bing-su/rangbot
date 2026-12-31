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
    let color = Mechanic.byTarget([("DE1", "light"), ("DE2", "dark")])
    let element = Mechanic.byTarget([("B79", "fire")])
    let rule = Mechanic.on(
      Mechanic.pair(element(Mechanic.player), color(Mechanic.player)),
      ~afterFirstMs=100.0,
    ).consume("combine", ((element, color)) => Show([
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

let announceColors = ((partner: Mechanic.partnership<string>, (myColor, partnerColor))) =>
  Mechanic.show(
    "assignment",
    ~options={values: dict{"me": myColor, "partner": partnerColor, "distance": partner.link}},
  )

Vitest.verify("the same partner and color inputs can start separate decision windows", () => {
  let pair = Mechanic.partnerOf(Mechanic.player, [("00EC", "far")])
  let color = Mechanic.byTarget([("DE1", "light"), ("DE2", "dark")])
  let partnerColor = color(Mechanic.actorOf(pair))
  let show = (key, value) =>
    Mechanic.show("assignment", ~options={values: dict{"start": key, "color": value}})
  let run = start([
    Mechanic.on(Mechanic.pair(pair, partnerColor), ~afterFirstMs=100.0).consume("link", ((
      _,
      value,
    )) => show("link", value)),
    Mechanic.on(partnerColor, ~afterFirstMs=100.0).consume("color", value => show("color", value)),
  ])
  let first: Input.actor = {id: "10000002", name: "First"}
  let second: Input.actor = {id: "10000003", name: "Second"}
  let link = (time, partner: Input.actor) =>
    run.log(
      time,
      `Tether 23:${partner.id}:${partner.name}:10000001:Player:0000:0000:00EC:0000:0000:0000`,
    )->ignore
  link(10.0, first)
  run.log(50.0, Input.gain("DE1", boss, first, None, None))->ignore
  run.log(60.0, Input.gain("DE2", boss, second, None, None))->ignore
  EncounterScenario.partial(
    run.tick(110.0).alerts,
    [{"dueMs": 110.0, "values": {"start": "link", "color": "light"}}],
  )
  link(120.0, second)
  EncounterScenario.partial(
    run.tick(150.0).alerts,
    [{"dueMs": 150.0, "values": {"start": "color", "color": "dark"}}],
  )
  LogTest.equal(run.failures, [])
})

Vitest.verify("player and partner share one effect collector and resolve the current link", () => {
  let color = Mechanic.byTarget([("DE1", "light"), ("DE2", "dark")])
  let pair = Mechanic.partnerOf(Mechanic.player, [("00EC", "far"), ("00F0", "near")])
  let own = color(Mechanic.player)
  let other = color(Mechanic.actorOf(pair))
  let assignment = Mechanic.pair(pair, Mechanic.pair(own, other))
  let rule = Mechanic.on(assignment, ~afterFirstMs=500.0).consume("colors", announceColors)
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
  let color = Mechanic.byTarget([("DE1", "light"), ("DE2", "dark")])
  let rule = Mechanic.on(color(Mechanic.player)).oncePerPhase(
    "retry",
    ~phase=_ => Some("opening"),
    ~cancelOn={triggerId: One("end")},
    value => value == "light" ? MissingEvidence : Mechanic.show("assignment"),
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

Vitest.verify("an immediate consumer cannot clear a delayed phase assignment", () => {
  let color = Mechanic.byTarget([("DE1", "light"), ("DE2", "dark")])
  let element = Mechanic.byTarget([("B79", "fire")])
  let fire = element(Mechanic.player)
  let mine = color(Mechanic.player)
  let announce = ((_, value)) =>
    Mechanic.show("assignment", ~options={values: dict{"color": value}})
  let assignment = Mechanic.pair(fire, mine)
  let immediate = Mechanic.on(assignment).consume("now", announce)
  let delayed = Mechanic.on(assignment, ~afterFirstMs=100.0).oncePerPhase(
    "later",
    ~phase=_ => Some("opening"),
    ~cancelOn={triggerId: One("end")},
    announce,
  )
  let end = enemy("Boss").cast("end", ["A001"], callout("assignment"))
  let run = start([immediate, delayed, end])
  let gain = (time, id) => run.log(time, Input.gain(id, boss, actor, None, None))
  gain(10.0, "DE1")->ignore
  EncounterScenario.partial(
    gain(20.0, "B79").alerts,
    [{"dueMs": 20.0, "values": {"color": "light"}}],
  )
  LogTest.equal(gain(30.0, "B79").alerts, [])
  gain(119.0, "DE2")->ignore
  EncounterScenario.partial(run.tick(120.0).alerts, [{"dueMs": 120.0, "values": {"color": "dark"}}])
  LogTest.equal(run.tick(130.0).alerts, [])
  EncounterScenario.partial(
    gain(140.0, "B79").alerts,
    [{"dueMs": 140.0, "values": {"color": "dark"}}],
  )
  LogTest.equal(run.tick(240.0).alerts, [])
  LogTest.equal(run.failures, [])
})

Vitest.verify("one cast mapping drives both the immediate call and a later consumer", () => {
  let enemy = enemy("Boss")
  let direction = enemy.casts([("A001", "east"), ("0000a002", "west"), ("A003", "west")])
  let preview = direction.on(
    "preview",
    Decide((_, side) => announce("assignment", ~options={values: dict{"side": side}})),
  )
  let stored = Mechanic.latest(direction)
  let finish = enemy.casts([("A004", ())])
  let resolve =
    finish->Mechanic.consumeOnCast("resolve", ~read=stored, ((_, side)) =>
      Mechanic.show("assignment", ~options={values: dict{"side": side}})
    )
  let run = start([preview, resolve])
  let cast = (time, id, source) => run.log(time, Input.cast(id, source, None, None))
  let expectSide = (time, id, side) =>
    EncounterScenario.partial(
      cast(time, id, boss).alerts,
      [{"messageKey": "assignment", "dueMs": time, "values": {"side": side}}],
    )
  expectSide(10.0, "A001", "east")
  expectSide(20.0, "A002", "west")
  LogTest.equal(cast(30.0, "A001", {...boss, name: "Other"}).alerts, [])
  expectSide(40.0, "A004", "west")
  let missing = cast(50.0, "A004", boss)
  LogTest.equal(missing.alerts, [])
  EncounterScenario.partial(missing.ruleTrace, [{"reason": "insufficientEvidence"}])
  expectSide(60.0, "A003", "west")
  expectSide(70.0, "A004", "west")
  LogTest.equal(run.failures, [])
})

Vitest.verify("consuming one cast history leaves another rule's copy intact", () => {
  let source = enemy("Boss")
  let shared = source.casts([("A001", "north")])->Mechanic.latest
  let consumer = (id, ability) => {
    let finish = source.casts([(ability, ())])
    finish->Mechanic.consumeOnCast(id, ~read=shared, ((_, side)) =>
      Mechanic.show("assignment", ~options={values: dict{"side": side}})
    )
  }
  let run = start([consumer("first", "A002"), consumer("second", "A003")])
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))
  LogTest.equal(cast(10.0, "A001").alerts, [])
  EncounterScenario.partial(cast(20.0, "A002").alerts, [{"values": {"side": "north"}}])
  LogTest.equal(cast(30.0, "A002").alerts, [])
  EncounterScenario.partial(cast(40.0, "A003").alerts, [{"values": {"side": "north"}}])
  LogTest.equal(cast(50.0, "A003").alerts, [])
  LogTest.equal(run.failures, [])
})

Vitest.verify("one assignment declaration supports independent single and repeated reads", () => {
  let source = enemy("Boss")
  let directions = source.casts([("A001", "north"), ("A002", "south")])
  let first = source.casts([("A003", ())])
  let second = source.casts([("A004", ())])
  let show = side => authoredAlert("assignment", ~options={values: dict{"side": side}})
  let read = ((_, value)) => RaidTrigger.Show([show(value->Option.getOr("missing"))])
  let run = start([
    directions.on("direction", Decide((_, side) => {alerts: [show(side)]})),
    Mechanic.onEach("first", first, ~latest=directions, ~access=Once, read),
    Mechanic.onEach(
      "second",
      second,
      ~latest=directions,
      ~access=Once,
      ~trigger=OnCast(AfterStart(100.0)),
      read,
    ),
    Mechanic.onEach("impact", ~trigger=OnImpact, first, ~latest=directions, ~access=Repeat, read),
  ])
  let rules = run.session.encounter.encounterLogRules
  let owners = rules->Array.filterMap(rule => rule.collect->Option.isSome ? rule.groupId : None)
  LogTest.equal(owners, ["first", "second", "impact"])
  LogTest.equal(rules->Array.length, 7)
  let expectSide = (alerts, side) => EncounterScenario.partial(alerts, [{"values": {"side": side}}])
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None)).alerts
  expectSide(cast(10.0, "A003"), "missing")
  expectSide(cast(20.0, "A001"), "north")
  LogTest.equal(cast(30.0, "A004"), [])
  expectSide(cast(40.0, "A003"), "north")
  expectSide(cast(50.0, "A003"), "missing")
  expectSide(run.tick(130.0).alerts, "north")
  expectSide(run.log(140.0, Input.action("A003", boss, None)).alerts, "north")
  expectSide(cast(150.0, "A001"), "north")
  expectSide(cast(160.0, "A003"), "north")
  LogTest.equal(cast(170.0, "A004"), [])
  LogTest.equal(cast(180.0, "A004"), [])
  expectSide(cast(190.0, "A002"), "south")
  expectSide(run.tick(270.0).alerts, "south")
  expectSide(run.tick(280.0).alerts, "missing")
  expectSide(cast(290.0, "A003"), "south")
  LogTest.equal(run.failures, [])
})

Vitest.verify("independent readers preserve declaration order and their own cast mappings", () => {
  let source = enemy("Boss")
  let north = source.casts([("A001", "north")])
  let south = source.casts([("A001", "south")])
  let attack = source.casts([("A002", ())])
  let read = (id, latest) =>
    Mechanic.onEach(id, attack, ~latest, ~access=Once, ((_, value)) =>
      Mechanic.show("assignment", ~options={values: dict{"side": value->Option.getOr("missing")}})
    )
  let run = start([read("one", north), read("two", south), read("three", north)])
  LogTest.equal(run.session.encounter.encounterLogRules->Array.length, 6)
  LogTest.equal(run.log(10.0, Input.cast("A001", boss, None, None)).alerts, [])
  let result = run.log(20.0, Input.cast("A002", boss, None, None))
  EncounterScenario.partial(
    result.alerts,
    [{"values": {"side": "north"}}, {"values": {"side": "south"}}, {"values": {"side": "north"}}],
  )
  LogTest.equal(run.failures, [])
})

Vitest.verify("only the named reader cancels a pending call", () => {
  let source = enemy("Boss")
  let fact = source.casts([("A001", ())])
  let read = (id, ability) =>
    Mechanic.onEach(id, source.casts([(ability, ())]), ~latest=fact, ~access=Repeat, _ =>
      Mechanic.show("assignment")
    )
  let run = start([
    source.cast(
      "pending",
      ["A004"],
      callout("assignment"),
      ~at=AfterStart(100.0),
      ~cancelOn={triggerId: One("stop")},
    ),
    read("other", "A002"),
    read("stop", "A003"),
  ])
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))
  cast(10.0, "A004")->ignore
  cast(20.0, "A001")->ignore
  cast(30.0, "A002")->ignore
  EncounterScenario.partial(run.tick(110.0).alerts, [{"dueMs": 110.0}])
  cast(120.0, "A004")->ignore
  cast(130.0, "A003")->ignore
  LogTest.equal(run.tick(220.0).alerts, [])
  LogTest.equal(run.failures, [])
})

Vitest.verify("a cast can read itself without moving a later preview ahead of the reader", () => {
  let source = enemy("Boss").casts([("A001", "east")])
  let show = side => authoredAlert("assignment", ~options={values: dict{"side": side}})
  let preview = source.on("preview", Decide((_, _) => {alerts: [show("preview")]}))
  let read = Mechanic.onEach("read", source, ~latest=source, ~access=Once, ((_, value)) => Show([
    show(value->Option.getOr("missing")),
  ]))
  let calls = triggers => {
    let run = start(triggers)
    let result = run.log(10.0, Input.cast("A001", boss, None, None))
    LogTest.equal(run.failures, [])
    result.alerts
  }
  EncounterScenario.partial(
    calls([preview, read]),
    [{"values": {"side": "preview"}}, {"values": {"side": "east"}}],
  )
  EncounterScenario.partial(
    calls([read, preview]),
    [{"values": {"side": "east"}}, {"values": {"side": "preview"}}],
  )
})

Vitest.verify("a reader's suppression cannot block a new assignment or a sibling", () => {
  let source = enemy("Boss")
  let assignments = source.casts([("A001", "north"), ("A002", "south")])
  let attacks = source.casts([("A003", ())])
  let read = ((_, value)) =>
    Mechanic.show("assignment", ~options={values: dict{"side": value->Option.getOr("missing")}})
  let run = start([
    Mechanic.onEach("limited", attacks, ~latest=assignments, ~access=Once, ~suppressMs=100.0, read),
    Mechanic.onEach(
      "impact",
      ~trigger=OnImpact,
      attacks,
      ~latest=assignments,
      ~access=Repeat,
      read,
    ),
  ])
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None)).alerts
  cast(10.0, "A001")->ignore
  EncounterScenario.partial(cast(20.0, "A003"), [{"values": {"side": "north"}}])
  cast(30.0, "A002")->ignore
  LogTest.equal(cast(40.0, "A003"), [])
  EncounterScenario.partial(
    run.log(50.0, Input.action("A003", boss, None)).alerts,
    [{"values": {"side": "south"}}],
  )
  LogTest.equal(cast(119.0, "A003"), [])
  EncounterScenario.partial(cast(120.0, "A003"), [{"values": {"side": "south"}}])
  LogTest.equal(run.failures, [])
})

Vitest.verify(
  "a missing decision can retry, a completed silent decision spends its assignment",
  () => {
    let source = enemy("Boss")
    let assignments = source.casts([("A001", ())])
    let attack = source.casts([("A002", "retry"), ("A003", "silent"), ("A004", "show")])
    let run = start([
      Mechanic.onEach("try", attack, ~latest=assignments, ~access=Once, input =>
        switch input {
        | (_, None) | ("retry", _) => MissingEvidence
        | ("silent", _) => Silent
        | _ => Mechanic.show("assignment")
        }
      ),
    ])
    let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))
    cast(10.0, "A001")->ignore
    EncounterScenario.partial(cast(20.0, "A002").ruleTrace, [{"reason": "insufficientEvidence"}])
    EncounterScenario.partial(cast(30.0, "A004").alerts, [{"messageKey": "assignment"}])
    cast(40.0, "A001")->ignore
    let silent = cast(50.0, "A003")
    LogTest.equal(silent.alerts, [])
    LogTest.equal(
      silent.ruleTrace->Array.some(trace => trace.reason == "insufficientEvidence"),
      false,
    )
    EncounterScenario.partial(cast(60.0, "A004").ruleTrace, [{"reason": "insufficientEvidence"}])
    LogTest.equal(run.failures, [])
  },
)

Vitest.verify("cancelling a reminder preserves both the assignment and a sibling deadline", () => {
  let source = enemy("Boss")
  let assignments = source.casts([("A001", ())])
  let attack = source.casts([("A002", ())])
  let show = ((_, value)) =>
    value->Option.isSome ? Mechanic.show("assignment") : RaidTrigger.MissingEvidence
  let run = start([
    Mechanic.onEach(
      "short",
      attack,
      ~latest=assignments,
      ~access=Once,
      ~trigger=OnCast(AfterStart(100.0)),
      ~cancelOn={triggerId: One("stop")},
      show,
    ),
    Mechanic.onEach(
      "long",
      attack,
      ~latest=assignments,
      ~access=Repeat,
      ~trigger=OnCast(AfterStart(200.0)),
      show,
    ),
    source.cast("stop", ["A003"], callout("assignment")),
  ])
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))->ignore
  cast(10.0, "A001")
  cast(20.0, "A002")
  cast(30.0, "A003")
  LogTest.equal(run.tick(120.0).alerts, [])
  EncounterScenario.partial(run.tick(220.0).alerts, [{"dueMs": 220.0}])
  cast(250.0, "A002")
  EncounterScenario.partial(run.tick(350.0).alerts, [{"dueMs": 350.0}])
  LogTest.equal(run.failures, [])
})

Vitest.verify(
  "removing the first reader or preview preserves a surviving reader's deadline",
  () => {
    let source = enemy("Boss")
    let fact = source.casts([("A001", "north"), ("A002", "north")])
    let attacks = source.casts([("A003", ())])
    let preview = fact.on("preview", Decide((_, _) => announce("assignment")))
    let read = (id, delayMs) =>
      Mechanic.onEach(
        id,
        attacks,
        ~latest=fact,
        ~access=Once,
        ~trigger=OnCast(AfterStart(delayMs)),
        ((_, side)) =>
          switch side {
          | Some(side) => Mechanic.show("assignment", ~options={values: dict{"side": side}})
          | None => MissingEvidence
          },
      )
    let first = read("first", 10.0)
    let second = read("second", 100.0)
    [[preview, first, second], [first, second], [second]]->Array.forEach(triggers => {
      let run = start(triggers)
      run.log(10.0, Input.cast("A002", boss, None, None))->ignore
      run.log(20.0, Input.cast("A003", boss, None, None))->ignore
      run.tick(30.0)->ignore
      LogTest.equal(run.tick(119.0).alerts, [])
      EncounterScenario.partial(
        run.tick(120.0).alerts,
        [{"dueMs": 120.0, "values": {"side": "north"}}],
      )
      LogTest.equal(run.failures, [])
    })
  },
)

Vitest.verify(
  "a silent phase decision closes the phase without a missing-evidence diagnostic",
  () => {
    let charge = Mechanic.personalEffect([("DE1", "light"), ("DE2", "dark")])
    let rule = Mechanic.on(charge).oncePerPhase(
      "charge",
      ~phase=_ => Some("opening"),
      ~cancelOn={triggerId: One("end")},
      color => color == "light" ? Silent : Mechanic.show("assignment"),
    )
    let run = start([rule, enemy("Boss").cast("end", ["A001"], callout("assignment"))])
    let gain = (time, id) => run.log(time, Input.gain(id, boss, actor, None, None))
    let first = gain(10.0, "DE1")
    LogTest.equal(first.alerts, [])
    LogTest.equal(
      first.ruleTrace->Array.some(trace => trace.reason == "insufficientEvidence"),
      false,
    )
    LogTest.equal(gain(20.0, "DE2").alerts, [])
    LogTest.equal(run.failures, [])
  },
)

Vitest.verify("boss warnings and decisions use the received cast duration", () => {
  let source = enemy("Boss")
  let run = start([
    source.cast("early", ["A001"], callout("assignment"), ~at=BeforeCastEnd(300.0)),
    source.decideCast("end", ["A001"], _ => announce("assignment"), ~at=CastEnd),
  ])
  let cast = (time, seconds) =>
    run.log(time, Input.cast("A001", boss, None, Some({castTimeSeconds: seconds})))
  LogTest.equal(cast(100.0, 1.5).alerts, [])
  LogTest.equal(run.tick(1299.0).alerts, [])
  EncounterScenario.partial(run.tick(1300.0).alerts, [{"dueMs": 1300.0}])
  LogTest.equal(run.tick(1599.0).alerts, [])
  EncounterScenario.partial(run.tick(1600.0).alerts, [{"dueMs": 1600.0}])
  EncounterScenario.partial(cast(2200.0, 0.2).alerts, [{"dueMs": 2200.0}])
  EncounterScenario.partial(run.tick(2400.0).alerts, [{"dueMs": 2400.0}])
  LogTest.equal(run.failures, [])
})

Vitest.verify(
  "scheduled cast warnings and observed impacts read assignments at different times",
  () => {
    let source = enemy("Boss")
    let marks = source.casts([("A001", "north"), ("A002", "south")])
    let attack = source.casts([("A003", ())])
    let warn = (id, trigger) =>
      Mechanic.onEach(id, attack, ~latest=marks, ~access=Repeat, ~trigger, ((_, side)) =>
        Mechanic.show(
          "assignment",
          ~options={values: dict{"cue": id, "side": side->Option.getOr("missing")}},
        )
      )
    let run = start([
      warn("early", OnCast(BeforeCastEnd(300.0))),
      warn("end", OnCast(CastEnd)),
      warn("impact", OnImpact),
    ])
    let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))->ignore
    let expectCue = (alerts, cue, side) =>
      EncounterScenario.partial(alerts, [{"values": {"cue": cue, "side": side}}])
    cast(10.0, "A001")
    cast(100.0, "A003")
    LogTest.equal(run.tick(1299.0).alerts, [])
    expectCue(run.tick(1300.0).alerts, "early", "north")
    cast(1599.0, "A002")
    expectCue(run.tick(1600.0).alerts, "end", "south")
    LogTest.equal(run.tick(1800.0).alerts, [])
    cast(1900.0, "A001")
    expectCue(run.log(2000.0, Input.action("A003", boss, None)).alerts, "impact", "north")
    let short = Input.cast("A003", boss, None, Some({castTimeSeconds: 0.2}))
    expectCue(run.log(2200.0, short).alerts, "early", "north")
    expectCue(run.tick(2400.0).alerts, "end", "north")
    LogTest.equal(run.tick(5000.0).alerts, [])
    LogTest.equal(run.failures, [])
  },
)

Vitest.verify("two one-use reactions independently spend the same assignment", () => {
  let source = enemy("Boss")
  let marks = source.casts([("A001", "north")])
  let attacks = source.casts([("A002", ())])
  let read = ((_, side)) =>
    Mechanic.show("assignment", ~options={values: dict{"side": side->Option.getOr("missing")}})
  let run = start([
    Mechanic.onEach(
      "preview",
      attacks,
      ~latest=marks,
      ~access=Once,
      ~trigger=OnCast(CastStart),
      read,
    ),
    Mechanic.onEach("impact", attacks, ~latest=marks, ~access=Once, ~trigger=OnImpact, read),
  ])
  LogTest.equal(run.session.encounter.encounterLogRules->Array.length, 4)
  let expectSide = (time, body, side) =>
    EncounterScenario.partial(run.log(time, body).alerts, [{"values": {"side": side}}])
  let mark = Input.cast("A001", boss, None, None)
  let cast = Input.cast("A002", boss, None, None)
  run.log(10.0, mark)->ignore
  expectSide(20.0, cast, "north")
  expectSide(30.0, cast, "missing")
  expectSide(40.0, Input.action("A002", boss, None), "north")
  expectSide(50.0, Input.action("A002", boss, None), "missing")
  run.log(60.0, mark)->ignore
  expectSide(70.0, Input.action("A002", boss, None), "north")
  expectSide(80.0, cast, "north")
  LogTest.equal(run.failures, [])
})

Vitest.verify("cancelling a personal preview leaves the refreshed expiry reminder active", () => {
  let react = EffectReminder.forPlayer({effectId: One("DE1")})
  let warn = _ => announce("assignment")
  let run = start([
    react("preview", AfterGain(500.0), ~cancelOn={triggerId: One("stop")}, warn),
    react("expiry", BeforeExpiry(1000.0), warn),
    enemy("Boss").cast("stop", ["A003"], callout("assignment")),
  ])
  let gain = seconds => Input.gain("DE1", boss, actor, None, Some(seconds))
  run.log(100.0, gain(2.0))->ignore
  run.log(200.0, gain(3.0))->ignore
  run.log(300.0, Input.cast("A003", boss, None, None))->ignore
  LogTest.equal(run.tick(700.0).alerts, [])
  LogTest.equal(run.tick(1100.0).alerts, [])
  EncounterScenario.partial(
    run.tick(2200.0).alerts,
    [{"dueMs": 2200.0, "messageKey": "assignment"}],
  )
  LogTest.equal(run.failures, [])
})

Vitest.verify("an interrupted preview cannot suppress a sibling impact or a new assignment", () => {
  let source = enemy("Boss")
  let marks = source.casts([("A001", "north"), ("A002", "south")])
  let attacks = source.casts([("A003", ())])
  let show = ((_, side)) =>
    Mechanic.show("assignment", ~options={values: dict{"side": side->Option.getOr("missing")}})
  let run = start([
    Mechanic.onEach(
      "preview",
      attacks,
      ~latest=marks,
      ~access=Repeat,
      ~trigger=OnCast(AfterStart(100.0)),
      ~suppressMs=200.0,
      ~cancelOn={triggerId: One("stop")},
      show,
    ),
    Mechanic.onEach("impact", attacks, ~latest=marks, ~access=Repeat, ~trigger=OnImpact, show),
    source.cast("stop", ["A004"], callout("assignment")),
  ])
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))->ignore
  cast(10.0, "A001")
  cast(20.0, "A003")
  cast(30.0, "A004")
  cast(40.0, "A002")
  cast(50.0, "A003")
  EncounterScenario.partial(
    run.log(60.0, Input.action("A003", boss, None)).alerts,
    [{"values": {"side": "south"}}],
  )
  LogTest.equal(run.tick(150.0).alerts, [])
  cast(220.0, "A003")
  EncounterScenario.partial(run.tick(320.0).alerts, [{"values": {"side": "south"}}])
  LogTest.equal(run.failures, [])
})

Vitest.verify("a party color update can trigger a read without changing my color", () => {
  let colors = [("DE1", "light"), ("DE2", "dark")]
  let color = Mechanic.byTarget(colors)
  let other: Input.actor = {id: "10000002", name: "Other"}
  let run = start([
    Mechanic.on(color(Mechanic.player), ~afterFirstMs=100.0).consume("party", value =>
      Mechanic.show("assignment", ~options={values: dict{"color": value}})
    ),
    Mechanic.on(Mechanic.personalEffect(colors)).consume("personal", value =>
      Mechanic.show("assignment", ~options={values: dict{"gain": value}})
    ),
  ])
  let gain = (time, target, id) => run.log(time, Input.gain(id, boss, target, None, None))
  LogTest.equal(gain(10.0, other, "DE2").alerts, [])
  EncounterScenario.partial(gain(20.0, actor, "DE1").alerts, [{"values": {"gain": "light"}}])
  LogTest.equal(gain(30.0, other, "DE2").alerts, [])
  EncounterScenario.partial(
    run.tick(110.0).alerts,
    [{"dueMs": 110.0, "values": {"color": "light"}}],
  )
  EncounterScenario.partial(gain(120.0, actor, "DE1").alerts, [{"values": {"gain": "light"}}])
  LogTest.equal(run.failures, [])
})

Vitest.verify("two finishers close independent batches of the same sequence", () => {
  let source = enemy("Boss")
  let order = source.casts([("A001", "L"), ("A002", "R")])->Mechanic.sequence(~limit=2)
  let finish = (id, ability) => {
    let endCast = source.casts([(ability, ())])
    endCast->Mechanic.consumeOnCast(id, ~read=order, ((_, steps)) =>
      Mechanic.show("assignment", ~options={values: dict{"order": steps->Array.join("")}})
    )
  }
  let run = start([finish("early", "A003"), finish("late", "A004")])
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))
  cast(10.0, "A001")->ignore
  cast(20.0, "A002")->ignore
  EncounterScenario.partial(cast(30.0, "A003").alerts, [{"values": {"order": "LR"}}])
  cast(40.0, "A002")->ignore
  let overflow = cast(50.0, "A004")
  LogTest.equal(overflow.alerts, [])
  EncounterScenario.partial(overflow.ruleTrace, [{"reason": "insufficientEvidence"}])
  cast(60.0, "A001")->ignore
  EncounterScenario.partial(cast(70.0, "A003").alerts, [{"values": {"order": "RL"}}])
  EncounterScenario.partial(cast(80.0, "A004").alerts, [{"values": {"order": "L"}}])
  LogTest.equal(run.failures, [])
})

Vitest.verify("reversed pairs keep their own deadlines and argument order", () => {
  let mark = Mechanic.byTarget([("B79", "fire"), ("CFB", "dark")])(Mechanic.player)
  let color = Mechanic.byTarget([("DE1", "light")])(Mechanic.player)
  let show = ((first, second)) =>
    Mechanic.show("assignment", ~options={values: dict{"first": first, "second": second}})
  let run = start([
    Mechanic.on(Mechanic.pair(mark, color), ~afterFirstMs=100.0).consume("quick", show),
    Mechanic.on(Mechanic.pair(color, mark), ~afterFirstMs=300.0).consume("slow", show),
  ])
  let gain = (time, id) => run.log(time, Input.gain(id, boss, actor, None, None))->ignore
  gain(10.0, "B79")
  gain(20.0, "DE1")
  EncounterScenario.partial(
    run.tick(110.0).alerts,
    [{"dueMs": 110.0, "values": {"first": "fire", "second": "light"}}],
  )
  gain(150.0, "CFB")
  EncounterScenario.partial(
    run.tick(320.0).alerts,
    [{"dueMs": 320.0, "values": {"first": "light", "second": "dark"}}],
  )
  LogTest.equal(run.failures, [])
})

Vitest.verify("cancellation on the next lead replaces only the old phase deadline", () => {
  let color = Mechanic.personalEffect([("DE1", "light"), ("DE2", "dark")])
  let rule = Mechanic.on(color, ~afterFirstMs=100.0).oncePerPhase(
    "charge",
    ~phase=_ => Some("opening"),
    ~cancelOn={triggerId: One("end")},
    value => Mechanic.show("assignment", ~options={values: dict{"color": value}}),
  )
  let end = bindEffect({
    id: "end",
    eventKind: GainsEffect,
    match: {effectId: One("DE2")},
    postRun: (_): decision<unit> => {},
  })
  let run = start([rule, end])
  let gain = id => Input.gain(id, boss, actor, None, None)
  run.log(10.0, gain("DE1"))->ignore
  run.log(50.0, gain("DE2"))->ignore
  LogTest.equal(run.tick(110.0).alerts, [])
  EncounterScenario.partial(run.tick(150.0).alerts, [{"dueMs": 150.0, "values": {"color": "dark"}}])
  LogTest.equal(run.failures, [])
})

Vitest.verify(
  "relinking drops displaced partners and preserves other players' arrival order",
  () => {
    let pair = Mechanic.partnerOf(Mechanic.player, [("00EC", "far"), ("00F0", "near")])
    let rule = Mechanic.on(pair, ~afterFirstMs=100.0).consume("links", partner => {
      let others = partner.others->Array.map(((name, link)) => name ++ "-" ++ link)->Array.join(",")
      Mechanic.show(
        "assignment",
        ~options={values: dict{"partner": partner.name, "others": others}},
      )
    })
    let run = start([rule])
    let link = (time, source, target, id) =>
      run.log(time, `Tether 23:${source}:${target}:0000:0000:${id}:0000:0000:0000`)->ignore
    link(10.0, "10000001:Player", "10000002:Old", "00EC")
    link(20.0, "10000009:Nine", "10000003:Three", "00F0")
    link(30.0, "10000004:Four", "10000005:Five", "00EC")
    link(40.0, "10000004:Four", "10000001:Player", "00F0")
    EncounterScenario.partial(
      run.tick(110.0).alerts,
      [{"values": {"partner": "Four", "others": "Nine-near,Three-near"}}],
    )
    LogTest.equal(run.failures, [])
  },
)

Vitest.verify("an observed None and unit are present even though neither is a JSON value", () => {
  let source = enemy("Boss")
  let mark = Mechanic.personalEffect([("DE1", None)])
  let cast = Mechanic.latest(source.casts([("A001", ())]))
  let read = Mechanic.pair(mark, cast)
  let rule =
    source.casts([("A002", ())])->Mechanic.consumeOnCast("finish", ~read, ((_, (value, ()))) =>
      value == None ? Mechanic.show("assignment") : Silent
    )
  let run = start([rule])
  run.log(10.0, Input.gain("DE1", boss, actor, None, None))->ignore
  run.log(20.0, Input.cast("A001", boss, None, None))->ignore
  EncounterScenario.partial(
    run.log(30.0, Input.cast("A002", boss, None, None)).alerts,
    [{"messageKey": "assignment"}],
  )
  LogTest.equal(run.failures, [])
})

Vitest.verify(
  "one cast can update a sequence, distinct targets and the latest value independently",
  () => {
    let enemy = enemy("Boss")
    let moves = enemy.casts([("A001", "L"), ("A002", "R")])
    let steps = moves->Mechanic.sequence(~limit=3)
    let marked = Mechanic.castTargets(enemy, "A001")
    let read = Mechanic.pair(steps, Mechanic.pair(marked, Mechanic.latest(moves)))
    let finish = enemy.casts([("A003", ())])
    let rule = finish->Mechanic.consumeOnCast("finish", ~read, ((_, (steps, (marked, last)))) =>
      Mechanic.show(
        "assignment",
        ~options={
          values: dict{
            "order": steps->Array.join(""),
            "targets": marked.targets->Array.join(","),
            "last": last,
          },
        },
      )
    )
    let run = start([rule])
    let cast = (time, id) => run.log(time, Input.cast(id, boss, Some(actor), None))
    cast(10.0, "A001")->ignore
    cast(20.0, "A001")->ignore
    cast(30.0, "A002")->ignore
    EncounterScenario.partial(
      cast(40.0, "A003").alerts,
      [{"values": {"order": "LLR", "targets": "10000001", "last": "R"}}],
    )
    cast(50.0, "A002")->ignore
    EncounterScenario.partial(
      cast(60.0, "A003").alerts,
      [{"values": {"order": "R", "targets": "", "last": "R"}}],
    )
    LogTest.equal(run.failures, [])
  },
)

type checkStep = Begin | Check

Vitest.verify(
  "timed reactions sample a pair at delivery and consume it without cancelling the next check",
  () => {
    let enemy = enemy("Boss")
    let side = Mechanic.latest(enemy.casts([("A001", "left"), ("A002", "right")]))
    let color = Mechanic.personalEffect([("DE1", "light"), ("DE2", "dark")])
    let react = (value, message, _): Mechanic.reaction<checkStep> =>
      switch (message, value) {
      | (Begin, _) => {timers: [After(100.0, Check), After(200.0, Check)]}
      | (Check, None) => {diagnostic: InsufficientEvidence}
      | (Check, Some((side, color))) => {
          consume: true,
          alerts: [
            authoredAlert("assignment", ~options={values: dict{"side": side, "color": color}}),
          ],
        }
      }
    let startChecks = Mechanic.Timed.onCast(enemy.casts([("A003", ())]), "begin", (_, _) => Begin)
    let rule = Mechanic.react(~id="checks", ~read=Mechanic.pair(side, color), ~react, [startChecks])
    let run = start([rule])
    let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))->ignore
    cast(10.0, "A001")
    cast(20.0, "A003")
    run.log(40.0, Input.gain("DE1", boss, actor, None, None))->ignore
    cast(119.0, "A002")
    EncounterScenario.partial(
      run.tick(120.0).alerts,
      [{"dueMs": 120.0, "values": {"side": "right", "color": "light"}}],
    )
    run.log(150.0, Input.gain("DE2", boss, actor, None, None))->ignore
    let second = run.tick(220.0)
    LogTest.equal(second.alerts, [])
    EncounterScenario.partial(second.ruleTrace, [{"reason": "insufficientEvidence"}])
    LogTest.equal(run.failures, [])
  },
)

type countState = {count: int}

Vitest.verify("a collector and a scheduled check share updates in declaration order", () => {
  let enemy = enemy("Boss")
  let casts = enemy.casts([("A001", ())])
  let react = (state: countState, message, _): Mechanic.Timed.decision<countState, checkStep> =>
    switch message {
    | Begin => {localState: {count: state.count + 10}, timers: [After(100.0, Check)]}
    | Check => {
        alerts: [
          authoredAlert("assignment", ~options={values: dict{"count": Int.toString(state.count)}}),
        ],
      }
    }
  let rule = Mechanic.Timed.make(
    ~id="counter",
    ~initial=() => {count: 0},
    ~react,
    ~collectors=[
      Mechanic.cast({
        match: casts.match,
        collect: ({localState}: Mechanic.context<countState, _>) => {count: localState.count + 1},
      }),
    ],
    [
      Mechanic.Timed.cast(casts.match, "begin", (state: countState, _, _) =>
        state.count == 1 ? Now(Begin) : Ignore
      ),
    ],
  )
  let run = start([rule])
  run.log(10.0, Input.cast("A001", boss, None, None))->ignore
  run.log(30.0, Input.cast("A001", boss, None, None))->ignore
  EncounterScenario.partial(run.tick(110.0).alerts, [{"values": {"count": "12"}}])
  LogTest.equal(run.tick(130.0).alerts, [])
  LogTest.equal(run.failures, [])
})

Vitest.verify("a window can start from the second member of its result pair", () => {
  let color = Mechanic.personalEffect([("DE1", "light"), ("DE2", "dark")])
  let mark = Mechanic.personalEffect([("B79", "fire")])
  let assignment = Mechanic.pair(color, mark)
  let rule = Mechanic.on(mark, ~afterFirstMs=100.0).read(assignment).consume("read", ((
    color,
    mark,
  )) => Mechanic.show("assignment", ~options={values: dict{"color": color, "mark": mark}}))
  let run = start([rule])
  LogTest.equal(run.session.encounter.encounterLogRules->Array.length, 2)
  let gain = (time, id) => run.log(time, Input.gain(id, boss, actor, None, None))->ignore
  gain(10.0, "DE1")
  gain(50.0, "B79")
  LogTest.equal(run.tick(110.0).alerts, [])
  gain(149.0, "DE2")
  EncounterScenario.partial(
    run.tick(150.0).alerts,
    [{"dueMs": 150.0, "values": {"color": "dark", "mark": "fire"}}],
  )
  LogTest.equal(run.tick(249.0).alerts, [])
  LogTest.equal(run.failures, [])
})

Vitest.verify("a diagnostic spends only readers configured to consume every attempt", () => {
  let source = enemy("Boss")
  let input = Mechanic.latest(source.casts([("A001", "left")]))
  let attacks = source.casts([("A002", false), ("A003", true)])
  let reader = (id, consume) =>
    Mechanic.rule({
      id,
      on: attacks,
      at: CastStart,
      read: input,
      consume,
      decide: ((ready, value)) =>
        ready
          ? {
              alerts: [
                authoredAlert(
                  "assignment",
                  ~options={values: dict{"id": id, "side": value->Option.getOr("unknown")}},
                ),
              ],
            }
          : {diagnostic: InsufficientEvidence},
    })
  let run = start([
    reader("attempt", OnAttempt),
    reader("success", OnSuccess),
    reader("repeat", Never),
  ])
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))
  cast(10.0, "A001")->ignore
  cast(20.0, "A002")->ignore
  EncounterScenario.partial(
    cast(30.0, "A003").alerts,
    [
      {"values": {"id": "attempt", "side": "unknown"}},
      {"values": {"id": "success", "side": "left"}},
      {"values": {"id": "repeat", "side": "left"}},
    ],
  )
  EncounterScenario.partial(
    cast(40.0, "A003").alerts,
    [
      {"values": {"id": "attempt", "side": "unknown"}},
      {"values": {"id": "success", "side": "unknown"}},
      {"values": {"id": "repeat", "side": "left"}},
    ],
  )
  LogTest.equal(run.failures, [])
})

Vitest.verify("a visible fallback leaves the assignment available to an OnSuccess reader", () => {
  let source = enemy("Boss")
  let input = Mechanic.latest(source.casts([("A001", "left")]))
  let run = start([
    Mechanic.rule({
      id: "retry",
      on: source.casts([("A002", false), ("A003", true)]),
      at: CastStart,
      read: input,
      consume: OnSuccess,
      decide: ((ready, side)) => {
        let answer = ready ? side : None
        {
          alerts: [
            authoredAlert(
              "assignment",
              ~options={values: dict{"side": answer->Option.getOr("unknown")}},
            ),
          ],
          diagnostic: ?(answer->Option.isNone ? Some(InsufficientEvidence) : None),
        }
      },
    }),
  ])
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))
  cast(10.0, "A001")->ignore
  let fallback = cast(20.0, "A002")
  EncounterScenario.partial(fallback.alerts, [{"values": {"side": "unknown"}}])
  EncounterScenario.partial(fallback.ruleTrace, [{"reason": "insufficientEvidence"}])
  EncounterScenario.partial(cast(30.0, "A003").alerts, [{"values": {"side": "left"}}])
  EncounterScenario.partial(cast(40.0, "A003").alerts, [{"values": {"side": "unknown"}}])
  LogTest.equal(run.failures, [])
})

Vitest.verify("an unsuccessful finisher spends partial evidence before the next sequence", () => {
  let source = enemy("Boss")
  let steps = Mechanic.sequence(source.casts([("A001", "left"), ("A002", "right")]), ~limit=3)
  let finish = source.casts([("A003", ())])
  let rule = finish->Mechanic.consumeOnCast("finish", ~read=steps, ((_, steps)) =>
    switch steps {
    | [first, _, _] => Mechanic.show("assignment", ~options={values: dict{"first": first}})
    | _ => MissingEvidence
    }
  )
  let run = start([rule])
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))
  cast(10.0, "A001")->ignore
  EncounterScenario.partial(cast(20.0, "A003").ruleTrace, [{"reason": "insufficientEvidence"}])
  cast(30.0, "A002")->ignore
  cast(40.0, "A002")->ignore
  LogTest.equal(cast(50.0, "A003").alerts, [])
  cast(60.0, "A001")->ignore
  cast(70.0, "A002")->ignore
  cast(80.0, "A002")->ignore
  EncounterScenario.partial(cast(90.0, "A003").alerts, [{"values": {"first": "left"}}])
  LogTest.equal(run.failures, [])
})
