open EncounterDefinition
module Input = CombatInputFixture
module Driver = EncounterDriver
let equal = LogTest.equal
let partial = EncounterScenario.partial
let boss: Input.actor = {id: "40000001", name: "Boss"}
let source = enemy(boss.name)
let marker = (id, target) => `TargetIcon 1B:${target}:Target:0000:0000:${id}:0000:0000:0000`
let catalog = "[messages]\npair=\"Pair\"\nstack=\"Stack\"\ntether=\"Tether on you\"\nlightning=\"Lightning\"\nleft=\"Left\"\nright=\"Right\"\nclear=\"Clear\""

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
    let guidance: Mechanic.guidance = switch links {
    | [first, second] =>
      Mechanic.show("pair", ~options={values: dict{"first": first, "second": second}})
    | _ => MissingEvidence
    }
    Mechanic.outcome(guidance, ~state=next)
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
  let classify = (marks, player): Mechanic.guidance => {
    let entries = Dict.toArray(marks)
    let stacks = entries->Array.filter(((_, id)) => id == "003E")
    switch (player, stacks) {
    | (Some(me), [(target, _)]) if entries->Array.length == 5 =>
      marks->Dict.has(me)
        ? Silent
        : Mechanic.show("stack", ~options={values: dict{"target": target}})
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
      Mechanic.outcome(guidance, ~state={marks, closed})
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
  let charges = Mechanic.latest(source.casts([("A001", "positive"), ("A002", "negative")]))
  let markers = Mechanic.latestMarker([("003E", "stack"), ("0060", "spread")])
  let charge = Mechanic.Observed(charges)
  let mark = Mechanic.Observed(markers)
  let attack = source.casts([("A003", "pair")])
  let rules = [
    attack->Mechanic.at(AfterStart(1500.0), "charged-hit", ~capture=charge, ~read=mark, (
      {attack},
      charge,
      marker,
    ) => announce(attack, ~options={values: dict{"charge": charge, "mark": marker}})),
  ]
}

Vitest.verify("one paired observation can be captured and sampled without starting a timer", () => {
  let evidence = Mechanic.pair(ChargedAttack.charges, ChargedAttack.markers)
  let rule = ChargedAttack.attack->Mechanic.at(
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
    ChargedAttack.attack->Mechanic.at(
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
let launchCount = Mechanic.State((state: launchState) => state.launches)

Vitest.verify("a cast captures its own state update and reads a later marker", () => {
  let rule =
    ChargedAttack.attack->Mechanic.at(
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
    ChargedAttack.attack->Mechanic.at(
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
    ChargedAttack.attack->Mechanic.at(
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
  let rule = ChargedAttack.attack->Mechanic.at(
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
      ChargedAttack.attack->Mechanic.at(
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
  let order = Mechanic.Observed(steps->Mechanic.sequence(~limit=2))
  let rule = ChargedAttack.attack->Mechanic.at(CastEnd, "order", ~capture=order, ~read=order, (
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
  let value = Mechanic.latest(marks)
  let hit = ChargedAttack.attack
  let report = (reader, side) =>
    Mechanic.show("pair", ~options={values: dict{"reader": reader, "side": side}})
  let run = start(
    ChargedAttack.initial,
    [
      Mechanic.on(Mechanic.pair(Mechanic.latest(hit), value)).consume("batch", ((_, side)) =>
        report("batch", side)
      ),
      hit->Mechanic.at(
        AfterStart(100.0),
        "group",
        ~suppressGroupMs=200.0,
        ~capture=Observed(value),
        ~read=Observed(value),
        (_, locked, current) =>
          announce("pair", ~options={values: dict{"reader": "group", "side": locked ++ current}}),
      ),
      Mechanic.onEach(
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
    let partnership = Mechanic.partnerOf(Mechanic.player, [("00EC", "far")])
    let rule =
      ChargedAttack.attack->Mechanic.at(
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

// Reserved guide-order cases. Keep their declarations independent of the test inputs.
let guideCast = (name, id) => Input.cast(id, {id: "40000001", name}, None, None)
let guideTether = (name, targetId, target) =>
  `Tether 23:40000001:${name}:${targetId}:${target}:0000:0000:0011:0000:0000:0000`

Vitest.verify("E1S Eden's Gravity warns the party only for Eden Prime", () => {
  let eden = enemy("Eden Prime")
  let gravity = eden.cast("gravity", ["3D70"], aoe())
  let run = start(() => Dict.make(), [gravity])
  equal(run.log(10.0, guideCast("Other", "3D70")).alerts, [])
  equal(run.log(11.0, guideCast("Eden Prime", "3D71")).alerts, [])
  partial(run.log(12.0, guideCast("Eden Prime", "3D70")).alerts, [{"messageKey": "global.aoe"}])
  equal(run.failures, [])
})

module Betwixt = {
  type state = {active: bool}
  type context = {state: state, event: targetEvent, world: WorldState.queries}
  let initial = (): state => {active: false}
  let idol = enemy("The Idol Of Darkness")
  let rules = [
    bindAbility({
      id: "betwixt",
      eventKind: StartsUsing,
      match: {source: idol.name, abilityId: One("4CFD")},
      updateState: _ => {active: true},
    }),
    onTether(
      "personal-link",
      One("0011"),
      callout("tether", ~options=info),
      ~source=idol.name,
      ~condition=({state, event, world}: context) =>
        state.active && world.player.matches(Some(event.targetId)),
    ),
    bindAbility({
      id: "midnight",
      eventKind: StartsUsing,
      match: {source: idol.name, abilityId: One("4C99")},
      updateState: _ => initial(),
    }),
    bindCombatantName({
      id: "adds",
      eventKind: AddedCombatant,
      match: {name: "Blasphemy"},
      suppressMs: Fixed(1000.0),
      updateState: _ => initial(),
    }),
  ]
}

Vitest.verify("E7S Betwixt Worlds calls my tether until either phase exit", () => {
  let idol = "The Idol Of Darkness"
  let mine = guideTether(idol, "10000001", "Player")
  let run = start(Betwixt.initial, Betwixt.rules)
  equal(run.log(10.0, mine).alerts, [])
  run.log(20.0, guideCast(idol, "4CFD"))->ignore
  equal(run.log(25.0, guideTether(idol, "10000002", "Other")).alerts, [])
  equal(run.log(26.0, guideTether("Other", "10000001", "Player")).alerts, [])
  partial(run.log(30.0, mine).alerts, [{"messageKey": "tether"}])
  run.log(40.0, guideCast(idol, "4C99"))->ignore
  equal(run.log(50.0, mine).alerts, [])
  run.log(60.0, guideCast(idol, "4CFD"))->ignore
  partial(run.log(70.0, mine).alerts, [{"messageKey": "tether"}])
  run.log(
    80.0,
    "AddCombatant 03:400000ab:Blasphemy:1a:46:000000cd:28:Jenova:123:19200:1:1:0:0:0:0:100:100:0:0",
  )->ignore
  equal(run.log(90.0, mine).alerts, [])
  equal(run.failures, [])
})

module BoundOfFaith = {
  type link = {targetId: string, target: string}
  type state = {links: array<link>}
  let empty = (): state => {links: []}
  let rule = Mechanic.make(
    ~id="bound-of-faith",
    ~initial=empty,
    [
      Mechanic.tether({
        match: {id: One("0011")},
        preRun: ({localState, event}: Mechanic.context<state, link>) => {
          let links = localState.links
          if links->Array.some(old => old.targetId == event.targetId) {
            localState
          } else {
            {links: [...links, {targetId: event.targetId, target: event.target}]}
          }
        },
        // Each tether independently expires the whole set, including later arrivals.
        delayMs: Fixed(20000.0),
        postRun: _ => {localState: empty()},
      }),
      Mechanic.cast({
        match: {source: "Fatebreaker", abilityId: One("5658")},
        postRun: ({localState, world}: Mechanic.context<state, _>) => {
          let player = if (
            localState.links->Array.some(link => world.player.matches(Some(link.targetId)))
          ) {
            "you"
          } else {
            localState.links->Array.get(0)->Option.mapOr("unknown", link => link.target)
          }
          {alerts: [authoredAlert("stack", ~options={values: dict{"player": player}})]}
        },
      }),
      Mechanic.cast({
        match: {source: "Fatebreaker", abilityId: One("565B")},
        postRun: ({localState, world}: Mechanic.context<state, _>) => {
          let options = if (
            localState.links->Array.some(link => world.player.matches(Some(link.targetId)))
          ) {
            {...alarm, values: dict{"player": "you"}}
          } else {
            let target = switch localState.links {
            | [only] => only.target
            | _ => "unknown"
            }
            {...info, values: dict{"player": target}}
          }
          {alerts: [authoredAlert("lightning", ~options)]}
        },
      }),
    ],
  )
}

Vitest.verify("E11S each tether clears the full set at its own deadline", () => {
  let run = start(() => Dict.make(), [BoundOfFaith.rule])
  let fire = (ms, player) =>
    partial(
      run.log(ms, guideCast("Fatebreaker", "5658")).alerts,
      [{"messageKey": "stack", "values": {"player": player}}],
    )
  let other = guideTether("Fatebreaker", "10000002", "Other")
  fire(5.0, "unknown")
  run.log(10.0, other)->ignore
  fire(11.0, "Other")
  run.log(100.0, guideTether("Fatebreaker", "10000001", "Player"))->ignore
  equal(run.log(105.0, guideCast("Other", "5658")).alerts, [])
  fire(20009.0, "you")
  equal(run.tick(20010.0).alerts, [])
  fire(20011.0, "unknown")
  run.log(20012.0, other)->ignore
  fire(20099.0, "Other")
  equal(run.tick(20100.0).alerts, [])
  fire(20101.0, "unknown")
  equal(run.failures, [])
})

Vitest.verify("E11S fire and lightning read the same tethers without spending them", () => {
  let run = start(() => Dict.make(), [BoundOfFaith.rule])
  let lightning = (ms, player, severity) =>
    partial(
      run.log(ms, guideCast("Fatebreaker", "565B")).alerts,
      [{"messageKey": "lightning", "severity": severity, "values": {"player": player}}],
    )
  let other = guideTether("Fatebreaker", "10000002", "Other")
  run.log(10.0, other)->ignore
  run.log(11.0, other)->ignore
  lightning(12.0, "Other", "info")
  run.log(13.0, guideTether("Fatebreaker", "10000003", "Third"))->ignore
  lightning(14.0, "unknown", "info")
  partial(
    run.log(15.0, guideCast("Fatebreaker", "5658")).alerts,
    [{"messageKey": "stack", "values": {"player": "Other"}}],
  )
  run.log(16.0, guideTether("Fatebreaker", "10000001", "Player"))->ignore
  lightning(17.0, "you", "alarm")
  equal(run.failures, [])
})

let guideStep = (run: Driver.driver) => (ms, id) => run.log(ms, Input.cast(id, boss, None, None))

module Opposite = {
  type side = LeftSide | RightSide
  let release = tells =>
    Mechanic.onEach("release", source.casts([("A100", ())]), ~latest=tells, ~access=Once, ((
      _,
      side,
    )) =>
      switch side {
      | Some(LeftSide) => Mechanic.show("right")
      | Some(RightSide) => Mechanic.show("left")
      | None => MissingEvidence
      }
    )
  let tells = source.casts([("A101", LeftSide), ("A102", RightSide)])
}

Vitest.verify("answer first: release reads only the last unspent tell", () => {
  let run = start(() => Dict.make(), [Opposite.release(Opposite.tells)])
  let cast = guideStep(run)
  partial(cast(10.0, "A100").ruleTrace, [{"reason": "insufficientEvidence"}])
  cast(20.0, "A101")->ignore
  cast(30.0, "A102")->ignore
  partial(cast(40.0, "A100").alerts, [{"messageKey": "left"}])
  partial(cast(50.0, "A100").ruleTrace, [{"reason": "insufficientEvidence"}])
  cast(60.0, "A101")->ignore
  partial(cast(70.0, "A100").alerts, [{"messageKey": "right"}])
  equal(run.failures, [])
})

module Formation = {
  type formation = Pair | Stack
  type probe = Danger(formation) | Safe
  let formations = source.casts([("A201", Pair), ("A202", Stack)])
  let probes = source.casts([("A203", Danger(Pair)), ("A204", Danger(Stack)), ("A205", Safe)])
  let rule = Mechanic.onEach("probe", probes, ~latest=formations, ~access=Once, input =>
    switch input {
    | (_, None) => MissingEvidence
    | (Danger(expected), Some(actual)) if expected != actual => MissingEvidence
    | (Danger(Pair), _) => Mechanic.show("pair")
    | (Danger(Stack), _) => Mechanic.show("stack")
    | (Safe, _) => Silent
    }
  )
}

Vitest.verify(
  "branch: a mismatch retries but both danger and silent success spend the formation",
  () => {
    let run = start(() => Dict.make(), [Formation.rule])
    let cast = guideStep(run)
    cast(10.0, "A201")->ignore
    partial(cast(20.0, "A204").ruleTrace, [{"reason": "insufficientEvidence"}])
    partial(cast(30.0, "A203").alerts, [{"messageKey": "pair"}])
    partial(cast(40.0, "A203").ruleTrace, [{"reason": "insufficientEvidence"}])
    cast(50.0, "A202")->ignore
    let safe = cast(60.0, "A205")
    equal(safe.alerts, [])
    partial(safe.ruleTrace, [{"reason": "committed"}])
    partial(cast(70.0, "A204").ruleTrace, [{"reason": "insufficientEvidence"}])
    cast(80.0, "A202")->ignore
    partial(cast(90.0, "A204").alerts, [{"messageKey": "stack"}])
    equal(run.failures, [])
  },
)

module Route = {
  type state = {preview: bool}
  let initial = (): state => {preview: false}
  let route = "route"
  let rules = [
    source.casts([("A301", ())]).on(
      "preview",
      Decide((_, _) => announce("left", ~options={id: route}, ~state={preview: true})),
    ),
    source.casts([("A302", ())]).on(
      "other",
      Decide((_, _) => announce("stack", ~options={id: "formation"})),
    ),
    source.casts([("A303", ())]).on(
      "correct",
      Decide(
        (state: state, _) =>
          state.preview
            ? {state: initial(), retract: [route], alerts: [authoredAlert("right")]}
            : {},
      ),
    ),
  ]
}

Vitest.verify("revision: withdraw only a delivered preview, exactly once per round", () => {
  let run = start(Route.initial, Route.rules)
  let cast = guideStep(run)
  equal(cast(5.0, "A303").alertChanges, [])
  let ownedId = (ms, ability, key) =>
    switch cast(ms, ability).alertChanges {
    | [SessionFrame.Upsert({id, alert})] => {
        equal(alert.messageKey, key)
        id
      }
    | _ => JsError.throwWithMessage("Expected one owned warning")
    }
  let id = ownedId(10.0, "A301", "left")
  let independent = ownedId(20.0, "A302", "stack")
  equal(id == independent, false)
  let checkCorrection = (ms, id) => {
    let result = cast(ms, "A303")
    partial(result.alerts, [{"messageKey": "right"}])
    let removed = result.alertChanges->Array.filterMap(change =>
      switch change {
      | SessionFrame.Retract({id}) => Some(id)
      | Upsert(_) => None
      }
    )
    equal(removed, [id])
  }
  checkCorrection(30.0, id)
  equal(cast(40.0, "A303").alertChanges, [])
  checkCorrection(60.0, ownedId(50.0, "A301", "left"))
  equal(run.failures, [])
})

module Clones = {
  type event = {sourceId: string, targetId: string}
  type state = {marked: dict<bool>}
  type context = {event: event, state: state, world: WorldState.queries}
  let initial = (): state => {marked: Dict.make()}
  let cloneId = (event: event) => event.sourceId
  let rule = Instanced.ability({
    id: "clone",
    eventKind: StartsUsing,
    match: {source: "Clone", abilityId: One("A401")},
    instance: cloneId,
    updateState: ({state, event, world}: context) => {
      let marked = state.marked->Dict.copy
      let previous = marked->Dict.get(cloneId(event))->Option.getOr(false)
      marked->Dict.set(cloneId(event), previous || world.player.matches(Some(event.targetId)))
      {marked: marked}
    },
    delayMs: Fixed(100.0),
    task: {policy: KeepPending},
    postRun: ({state, event}: context) => {
      let marked = state.marked->Dict.copy
      let mine = marked->Dict.get(cloneId(event))
      marked->Dict.delete(cloneId(event))
      switch mine {
      | Some(value) => announce(value ? "tether" : "clear", ~state={marked: marked})
      | None => {diagnostic: InsufficientEvidence}
      }
    },
  })
}
Vitest.verify("overlap: identical clone casts retain separate membership and deadlines", () => {
  let run = start(Clones.initial, [Clones.rule])
  let a: Input.actor = {id: "40000002", name: "Clone"}
  let b: Input.actor = {id: "40000003", name: "Clone"}
  let me: Input.actor = {id: "10000001", name: "Player"}
  let other: Input.actor = {id: "10000002", name: "Other"}
  let row = (ms, clone, target) =>
    run.log(ms, Input.cast("A401", clone, Some(target), None))->ignore
  let round = (base, first, second) => {
    row(base, first, other)
    row(base +. 20.0, second, other)
    row(base +. 30.0, second, me)
    row(base +. 40.0, second, me)
    equal(run.tick(base +. 99.0).alerts, [])
    equal(run.failures, [])
    let result = run.tick(base +. 100.0)
    partial(result.alerts, [{"messageKey": "clear"}])
    equal(run.tick(base +. 119.0).alerts, [])
    partial(run.tick(base +. 120.0).alerts, [{"messageKey": "tether"}])
    equal(run.tick(base +. 200.0).alerts, [])
  }
  round(10.0, a, b)
  round(1010.0, b, a)
  equal(run.failures, [])
})
