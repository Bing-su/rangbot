open EncounterDefinition
module Input = CombatInputFixture
module Driver = EncounterDriver
let equal = LogTest.equal
let partial = EncounterScenario.partial
let boss: Input.actor = {id: "40000001", name: "Boss"}
let source = enemy(boss.name)
let marker = (id, target) => `TargetIcon 1B:${target}:Target:0000:0000:${id}:0000:0000:0000`
let catalog = "[messages]\npair=\"Pair\"\nstack=\"Stack\""

let start = (initialState, triggers) => {
  let definition = compilerInput({id: "boundaries", zoneId: Zone("123"), initialState, triggers})
  let {encounter} = EncounterCompiler.compileEncounter(definition, None, {en: catalog, ko: catalog})
  let run = Driver.runEncounter(
    EncounterCompiler.unknown(encounter),
    [Driver.wire(Input.zone(1.0, 0.0, "123"))],
    None,
    None,
  )
  run.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  run
}

// E12S reduced to two independent batches. Stock closes the current batch even if incomplete.
module Stock = {
  type state = {current: array<string>, stored: array<string>}
  type event = {id: string}
  type context = {state: state, event: event}
  type action = Save | Cast | Release
  let actions = source.casts([("5892", Save), ("4E43", Cast), ("5893", Release)])
  let initial = () => {current: [], stored: []}
  let collect = ({state, event}: context) =>
    switch state.current {
    | [_, _, _] => state
    | _ => {...state, current: state.current->Array.concat([event.id])}
    }
  let resolve = (state, action): decision<state> => {
    let (links, next) = switch action {
    | Save => (state.current, {current: [], stored: state.current})
    | Cast => (state.current, {...state, current: []})
    | Release => (state.stored, {...state, stored: []})
    }
    let guidance: Observation.guidance = switch links {
    | [first, second] =>
      Observation.show("pair", ~options={values: dict{"first": first, "second": second}})
    | _ => MissingEvidence
    }
    Observation.outcome(guidance, ~state=next)
  }
  let rules = [
    bindTether({
      id: "links",
      eventKind: Tether,
      match: {id: Many(["008E", "008F", "0090", "0091"])},
      updateState: collect,
    }),
    actions.on("read", Decide(resolve)),
  ]
  let tether = id => `Tether 23:40000001:Boss:40000002:Other:0000:0000:${id}:0000:0000:0000`
}

Vitest.verify(
  "E12S stock survives an intervening cast and a release cannot spend a later batch",
  () => {
    let run = start(Stock.initial, Stock.rules)
    let link = (time, id) => run.log(time, Stock.tether(id))->ignore
    let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))
    let pair = (time, id, first, second) =>
      partial(
        cast(time, id).alerts,
        [{"messageKey": "pair", "values": {"first": first, "second": second}}],
      )
    link(10.0, "008E")
    link(20.0, "008F")
    pair(30.0, "5892", "008E", "008F")
    link(40.0, "0090")
    link(50.0, "0091")
    pair(60.0, "4E43", "0090", "0091")
    link(70.0, "008F")
    pair(80.0, "5893", "008E", "008F")
    partial(cast(90.0, "5893").ruleTrace, [{"reason": "insufficientEvidence"}])
    link(100.0, "0090")
    pair(110.0, "4E43", "008F", "0090")
    equal(run.failures, [])
  },
)

Vitest.verify("E12S incomplete stock replaces an older complete pair", () => {
  let run = start(Stock.initial, Stock.rules)
  run.log(10.0, Stock.tether("008E"))->ignore
  run.log(20.0, Stock.tether("008F"))->ignore
  run.log(30.0, Input.cast("5892", boss, None, None))->ignore
  run.log(40.0, Stock.tether("0090"))->ignore
  let incomplete = run.log(50.0, Input.cast("5892", boss, None, None))
  equal(incomplete.alerts, [])
  partial(incomplete.ruleTrace, [{"reason": "insufficientEvidence"}])
  let release = run.log(60.0, Input.cast("5893", boss, None, None))
  equal(release.alerts, [])
  partial(release.ruleTrace, [{"reason": "insufficientEvidence"}])
  equal(run.failures, [])
})

// O12S Archive All, one wave. Four fires and one stack must have distinct owners.
module Archive = {
  type state = {marks: dict<string>, closed: bool}
  type event = {targetId: string, markerId: string}
  type context = {state: state, event: event, world: WorldState.queries}
  let initial = () => {marks: dict{}, closed: false}
  let classify = (marks, player): Observation.guidance => {
    let entries = Dict.toArray(marks)
    let stacks = entries->Array.filter(((_, id)) => id == "003E")
    switch (player, stacks) {
    | (Some(me), [(target, _)]) if entries->Array.length == 5 =>
      marks->Dict.has(me)
        ? Silent
        : Observation.show("stack", ~options={values: dict{"target": target}})
    | _ => MissingEvidence
    }
  }
  let rule = bindMarker({
    id: "archive",
    eventKind: HeadMarker,
    match: {markerId: Many(["003E", "0060"])},
    condition: ({state}: context) => !state.closed,
    postRun: ({state, event, world}: context) => {
      let marks = Dict.copy(state.marks)
      marks->Dict.set(event.targetId, event.markerId)
      let guidance = classify(marks, world.player.id)
      let closed = switch guidance {
      | MissingEvidence => false
      | Show(_) | Silent => true
      }
      Observation.outcome(guidance, ~state={marks, closed})
    },
  })
  let startWave = () => {
    let run = start(initial, [rule])
    let mark = (time, id, target) => run.log(time, marker(id, target))
    mark(10.0, "003E", "10000002")->ignore
    mark(20.0, "0060", "10000003")->ignore
    mark(30.0, "0060", "10000004")->ignore
    mark(40.0, "0060", "10000005")->ignore
    let duplicate = mark(50.0, "0060", "10000005")
    equal(duplicate.alerts, [])
    partial(duplicate.ruleTrace, [{"reason": "insufficientEvidence"}])
    (run, mark)
  }
}

Vitest.verify("O12S absence is actionable only after five distinct targets and one stack", () => {
  let (run, mark) = Archive.startWave()
  let conflict = mark(60.0, "003E", "10000006")
  equal(conflict.alerts, [])
  partial(conflict.ruleTrace, [{"reason": "insufficientEvidence"}])
  let complete = mark(70.0, "0060", "10000006")
  partial(complete.alerts, [{"messageKey": "stack", "values": {"target": "10000002"}}])
  equal(mark(80.0, "0060", "10000006").alerts, [])
  equal(run.failures, [])
})

Vitest.verify("O12S a marked player completes the wave silently", () => {
  let (run, mark) = Archive.startWave()
  let complete = mark(60.0, "0060", "10000001")
  equal(complete.alerts, [])
  equal(complete.ruleTrace->Array.some(trace => trace.reason == "insufficientEvidence"), false)
  partial(complete.sharedState, {"closed": true})
  equal(run.failures, [])
})

module ChargedAttack = {
  let initial = () => dict{}
  let charges = Observation.latest(source.casts([("A001", "positive"), ("A002", "negative")]))
  let markers = Observation.latestMarker([("003E", "stack"), ("0060", "spread")])
  let charge = Observation.Observed(charges)
  let mark = Observation.Observed(markers)
  let attack = source.casts([("A003", "pair")])
  let rules = [
    attack->Observation.at(AfterStart(1500.0), "charged-hit", ~capture=charge, ~read=mark, (
      {attack},
      charge,
      marker,
    ) => announce(attack, ~options={values: dict{"charge": charge, "mark": marker}})),
  ]
}

Vitest.verify("one paired observation can be captured and sampled without starting a timer", () => {
  let evidence = Observation.pair(ChargedAttack.charges, ChargedAttack.markers)
  let rule = ChargedAttack.attack->Observation.at(
    AfterStart(100.0),
    "paired",
    ~capture=Observed(evidence),
    ~read=Observed(evidence),
    (_, (initial, first), (current, last)) =>
      announce(
        "pair",
        ~options={
          values: dict{
            "initial": initial,
            "first": first,
            "current": current,
            "last": last,
          },
        },
      ),
  )
  let run = start(ChargedAttack.initial, [rule])
  equal(run.session.encounter.encounterLogRules->Array.length, 3)
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))->ignore
  cast(10.0, "A001")
  cast(20.0, "A003")
  run.log(30.0, marker("003E", "10000001"))->ignore
  cast(40.0, "A003")
  cast(50.0, "A002")
  run.log(60.0, marker("0060", "10000001"))->ignore
  equal(run.alerts, [])
  let missing = run.tick(120.0)
  equal(missing.alerts, [])
  partial(missing.ruleTrace, [{"reason": "insufficientEvidence"}])
  partial(
    run.tick(140.0).alerts,
    [
      {
        "dueMs": 140.0,
        "values": {
          "initial": "positive",
          "first": "stack",
          "current": "negative",
          "last": "spread",
        },
      },
    ],
  )
  equal(run.tick(500.0).alerts, [])
  equal(run.failures, [])
})

Vitest.verify(
  "overlapping attacks lock charge independently and read the marker at each deadline",
  () => {
    let run = start(ChargedAttack.initial, ChargedAttack.rules)
    let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))->ignore
    let mark = (time, id) => run.log(time, marker(id, "10000001"))->ignore
    cast(10.0, "A001")
    cast(100.0, "A003")
    cast(200.0, "A002")
    cast(300.0, "A003")
    cast(400.0, "A001")
    mark(1599.0, "003E")
    equal(run.tick(1599.0).alerts, [])
    partial(
      run.tick(1600.0).alerts,
      [{"dueMs": 1600.0, "values": {"charge": "positive", "mark": "stack"}}],
    )
    mark(1799.0, "0060")
    partial(
      run.tick(1800.0).alerts,
      [{"dueMs": 1800.0, "values": {"charge": "negative", "mark": "spread"}}],
    )
    equal(run.failures, [])
  },
)

Vitest.verify("a later charge cannot repair missing evidence at cast start", () => {
  let run = start(ChargedAttack.initial, ChargedAttack.rules)
  run.log(100.0, Input.cast("A003", boss, None, None))->ignore
  run.log(200.0, Input.cast("A002", boss, None, None))->ignore
  run.log(300.0, marker("003E", "10000001"))->ignore
  let result = run.tick(1600.0)
  equal(result.alerts, [])
  partial(result.ruleTrace, [{"reason": "insufficientEvidence"}])
  equal(run.failures, [])
})

Vitest.verify("the same charge can be sampled twice without spending the replacement", () => {
  let rule =
    ChargedAttack.attack->Observation.at(
      AfterStart(100.0),
      "compare-charge",
      ~capture=ChargedAttack.charge,
      ~read=ChargedAttack.charge,
      ({attack: message}, before, after) =>
        announce(message, ~options={values: dict{"before": before, "after": after}}),
    )
  let run = start(ChargedAttack.initial, [rule])
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))->ignore
  cast(10.0, "A001")
  cast(20.0, "A003")
  cast(30.0, "A002")
  partial(run.tick(120.0).alerts, [{"values": {"before": "positive", "after": "negative"}}])
  cast(130.0, "A003")
  partial(run.tick(230.0).alerts, [{"values": {"before": "negative", "after": "negative"}}])
  equal(run.failures, [])
})

Vitest.verify("a missing marker leaves the charge available for the next attack", () => {
  let run = start(ChargedAttack.initial, ChargedAttack.rules)
  run.log(10.0, Input.cast("A001", boss, None, None))->ignore
  run.log(100.0, Input.cast("A003", boss, None, None))->ignore
  let missing = run.tick(1600.0)
  equal(missing.alerts, [])
  partial(missing.ruleTrace, [{"reason": "insufficientEvidence"}])
  run.log(1700.0, Input.cast("A003", boss, None, None))->ignore
  run.log(1800.0, marker("0060", "10000001"))->ignore
  partial(run.tick(3200.0).alerts, [{"values": {"charge": "positive", "mark": "spread"}}])
  equal(run.failures, [])
})

type launchState = {launches: int}
let launchCount = Observation.State((state: launchState) => state.launches)

Vitest.verify("a cast captures its own state update and reads a later marker", () => {
  let rule =
    ChargedAttack.attack->Observation.at(
      AfterStart(100.0),
      "numbered-hit",
      ~updateState=({state}) => {launches: state.launches + 1},
      ~capture=launchCount,
      ~read=ChargedAttack.mark,
      ({attack: message}, launch, mark) =>
        announce(message, ~options={values: dict{"launch": Int.toString(launch), "mark": mark}}),
    )
  let run = start(() => {launches: 0}, [rule])
  run.log(10.0, Input.cast("A003", boss, None, None))->ignore
  run.log(20.0, Input.cast("A003", boss, None, None))->ignore
  run.log(109.0, marker("003E", "10000001"))->ignore
  partial(run.tick(110.0).alerts, [{"values": {"launch": "1", "mark": "stack"}}])
  partial(run.tick(120.0).alerts, [{"values": {"launch": "2", "mark": "stack"}}])
  equal(run.failures, [])
})

Vitest.verify("a captured observation survives later changes to both inputs", () => {
  let rule =
    ChargedAttack.attack->Observation.at(
      AfterStart(100.0),
      "charged-count",
      ~capture=ChargedAttack.charge,
      ~read=launchCount,
      ({attack: message}, charge, count) =>
        announce(message, ~options={values: dict{"charge": charge, "count": Int.toString(count)}}),
    )
  let count = source.casts([("A004", 1)]).on(
    "count",
    Collect((state, n) => {launches: state.launches + n}),
  )
  let run = start(() => {launches: 0}, [count, rule])
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))->ignore
  cast(10.0, "A001")
  cast(20.0, "A003")
  cast(30.0, "A002")
  cast(119.0, "A004")
  partial(run.tick(120.0).alerts, [{"values": {"charge": "positive", "count": "1"}}])
  equal(run.failures, [])
})

type sealState = {sealed: bool}

Vitest.verify("a sealed attack skips the marker check when its captured charge is invalid", () => {
  let rule =
    ChargedAttack.attack->Observation.at(
      AfterStart(100.0),
      "sealed-attack",
      ~capture=ChargedAttack.charge,
      ~guard=(charge, state: sealState) => !state.sealed || charge == "positive",
      ~read=ChargedAttack.mark,
      ({attack: message}, _, _) => announce(message),
    )
  let run = start(() => {sealed: true}, [rule])
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))->ignore
  cast(10.0, "A002")
  cast(20.0, "A003")
  cast(30.0, "A001")
  cast(40.0, "A003")
  let blocked = run.tick(120.0)
  equal(blocked.alerts, [])
  equal(blocked.ruleTrace->Array.some(trace => trace.reason == "insufficientEvidence"), false)
  partial(run.tick(140.0).ruleTrace, [{"reason": "insufficientEvidence"}])
  equal(run.failures, [])
})

Vitest.verify("cast end reads a late marker with no position and accepts an instant cast", () => {
  let rule = ChargedAttack.attack->Observation.at(
    CastEnd,
    "charged-end",
    ~capture=ChargedAttack.charge,
    ~read=ChargedAttack.mark,
    ({attack, position}, charge, mark) =>
      switch position {
      | None => announce(attack, ~options={values: dict{"charge": charge, "mark": mark}})
      | Some(_) => {diagnostic: InsufficientEvidence}
      },
  )
  let run = start(ChargedAttack.initial, [rule])
  run.log(10.0, Input.cast("A001", boss, None, None))->ignore
  let hit = seconds =>
    Input.cast("A003", boss, None, Some({castTimeSeconds: seconds}))->String.replace(
      ":0:0:0:0",
      "::::",
    )
  run.log(100.0, hit(0.75))->ignore
  run.log(200.0, Input.cast("A002", boss, None, None))->ignore
  run.log(849.0, marker("003E", "10000001"))->ignore
  equal(run.tick(849.0).alerts, [])
  partial(
    run.tick(850.0).alerts,
    [{"dueMs": 850.0, "values": {"charge": "positive", "mark": "stack"}}],
  )
  partial(
    run.log(900.0, hit(0.0)).alerts,
    [{"dueMs": 900.0, "values": {"charge": "negative", "mark": "stack"}}],
  )
  equal(run.failures, [])
})

Vitest.verify(
  "cast group suppression blocks duplicate casts and collectors until the boundary",
  () => {
    let rule =
      ChargedAttack.attack->Observation.at(
        CastEnd,
        "grouped-hit",
        ~suppressGroupMs=500.0,
        ~capture=ChargedAttack.charge,
        ~read=ChargedAttack.mark,
        ({attack}, charge, mark) =>
          announce(attack, ~options={values: dict{"charge": charge, "mark": mark}}),
      )
    let run = start(ChargedAttack.initial, [rule])
    run.log(10.0, Input.cast("A001", boss, None, None))->ignore
    run.log(20.0, marker("003E", "10000001"))->ignore
    let hit = Input.cast("A003", boss, None, Some({castTimeSeconds: 0.3}))
    run.log(100.0, hit)->ignore
    run.log(200.0, hit)->ignore
    run.log(300.0, marker("0060", "10000001"))->ignore
    partial(run.tick(400.0).alerts, [{"values": {"mark": "stack"}}])
    equal(run.tick(500.0).alerts, [])
    run.log(600.0, marker("0060", "10000001"))->ignore
    run.log(601.0, hit)->ignore
    partial(run.tick(901.0).alerts, [{"values": {"mark": "spread"}}])
    equal(run.failures, [])
  },
)

Vitest.verify("one bounded sequence can be sampled at cast start and end", () => {
  let steps = source.casts([("A001", "L"), ("A002", "R")])
  let order = Observation.Observed(steps->Observation.sequence(~limit=2))
  let rule = ChargedAttack.attack->Observation.at(CastEnd, "order", ~capture=order, ~read=order, (
    _,
    initial,
    final,
  ) =>
    announce(
      "pair",
      ~options={
        values: dict{
          "start": initial->Array.join(""),
          "end": final->Array.join(""),
        },
      },
    )
  )
  let run = start(ChargedAttack.initial, [rule])
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None))->ignore
  cast(10.0, "A001")
  cast(100.0, "A003")
  cast(200.0, "A003")
  cast(1599.0, "A002")
  partial(run.tick(1600.0).alerts, [{"dueMs": 1600.0, "values": {"start": "L", "end": "LR"}}])
  cast(1699.0, "A001")
  let overflow = run.tick(1700.0)
  equal(overflow.alerts, [])
  partial(overflow.ruleTrace, [{"reason": "insufficientEvidence"}])
  equal(run.failures, [])
})

Vitest.verify("one cast table supports batch, group and reader suppression independently", () => {
  let marks = source.casts([("A001", "L"), ("A002", "R")])
  let value = Observation.latest(marks)
  let hit = ChargedAttack.attack
  let report = (reader, side) =>
    Observation.show("pair", ~options={values: dict{"reader": reader, "side": side}})
  let run = start(
    ChargedAttack.initial,
    [
      Observation.on(Observation.pair(Observation.latest(hit), value)).consume("batch", ((
        _,
        side,
      )) => report("batch", side)),
      hit->Observation.at(
        AfterStart(100.0),
        "group",
        ~suppressGroupMs=200.0,
        ~capture=Observed(value),
        ~read=Observed(value),
        (_, locked, current) =>
          announce("pair", ~options={values: dict{"reader": "group", "side": locked ++ current}}),
      ),
      Observation.onEach(
        "reader",
        hit,
        ~latest=marks,
        ~access=Once,
        ~trigger=OnCast(AfterStart(100.0)),
        ~suppressMs=200.0,
        ((_, side)) => report("reader", side->Option.getOr("missing")),
      ),
    ],
  )
  let cast = (time, id) => run.log(time, Input.cast(id, boss, None, None)).alerts
  equal(cast(10.0, "A001"), [])
  partial(cast(20.0, "A003"), [{"values": {"reader": "batch", "side": "L"}}])
  equal(cast(30.0, "A002"), [])
  partial(cast(40.0, "A003"), [{"values": {"reader": "batch", "side": "R"}}])
  partial(
    run.tick(120.0).alerts,
    [{"values": {"reader": "group", "side": "LL"}}, {"values": {"reader": "reader", "side": "R"}}],
  )
  equal(run.tick(140.0).alerts, [])
  equal(run.failures, [])
})

Vitest.verify(
  "a partnership captured on cast keeps its partner while the live read follows a retether",
  () => {
    let partnership = Observation.partnerOf(Observation.player, [("00EC", "far")])
    let rule =
      ChargedAttack.attack->Observation.at(
        AfterStart(100.0),
        "partner-change",
        ~capture=Observed(partnership),
        ~read=Observed(partnership),
        (_, first, last) =>
          announce("pair", ~options={values: dict{"first": first.name, "last": last.name}}),
      )
    let run = start(ChargedAttack.initial, [rule])
    run.log(50.0, "Tether 23:10000002:Buddy:10000001:Player:0000:0000:00EC:0000:0000:0000")->ignore
    run.log(100.0, Input.cast("A003", boss, None, None))->ignore
    run.log(150.0, "Tether 23:10000003:Alpha:10000001:Player:0000:0000:00EC:0000:0000:0000")->ignore
    partial(
      run.tick(200.0).alerts,
      [{"messageKey": "pair", "values": {"first": "Buddy", "last": "Alpha"}}],
    )
    equal(run.failures, [])
  },
)
