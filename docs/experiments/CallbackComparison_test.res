open EncounterDefinition
module Model = R12sReplicationModel
module Input = CombatInputFixture
module Driver = EncounterDriver

// Shared boundary: bind the event once, preserving the production scheduler.
type context<'event, 'state> = {event: 'event, state: 'state, world: WorldState.queries}
type rule<'event, 'state> = {
  condition?: context<'event, 'state> => bool,
  updateState?: context<'event, 'state> => 'state,
  postRun: context<'event, 'state> => decision<'state>,
  delayMs?: context<'event, 'state> => float,
  replace?: context<'event, 'state> => string,
}
let binding = (id, eventKind, match, rule: rule<_, _>): warningBinding<_, _, _, _, _> => {
  id,
  eventKind,
  match,
  condition: ?rule.condition,
  updateState: ?rule.updateState,
  postRun: rule.postRun,
  delayMs: ?(rule.delayMs->Option.map(f => Computed(f))),
  task: ?(rule.replace->Option.map(key => {key, policy: ReplacePending})),
}
let cast = (id, abilityId, r: rule<castInput, _>) =>
  bindAbility(binding(id, StartsUsing, ({abilityId: One(abilityId)}: castMatch), r))
let hit = (id, abilityId, r: rule<hitInput, _>) =>
  bindAbility(binding(id, ActionEffect, ({abilityId: One(abilityId)}: castMatch), r))
let execution = (id, abilityId, r: rule<ActionExecutions.execution, _>) =>
  bindExecution(binding(id, ActionExecution, ({abilityId: One(abilityId)}: executionMatch), r))
let gain = (id, effectId, r: rule<gainInput, _>) =>
  bindEffect(binding(id, GainsEffect, ({effectId: One(effectId)}: effectMatch), r))
let loss = (id, effectId, r: rule<effectInput, _>) =>
  bindEffect(binding(id, LosesEffect, ({effectId: One(effectId)}: effectMatch), r))
let tether = (id, value, r: rule<tetherInput, _>) =>
  bindTether(binding(id, Tether, ({id: One(value)}: tetherMatch), r))

// Gameplay functions are shared by both variants.
type state = {remaining: float, collection: Model.replicationCollection}
let initial = () => {
  remaining: 0.0,
  collection: {clones: [], abilities: [], locks: [], conflicting: false},
}
let remember = (state, duration) => {...state, remaining: duration}
let personal = (state: state) => state.remaining == 3000.0 ? announce("personal") : {}
let refreshed = (state: state, duration, isTank) =>
  state.remaining == duration && isTank ? announce("refresh") : {}
let readClone = (event: tetherInput, world: WorldState.queries) =>
  R12sGeometry.actorDirection(world.actorPosition, event.sourceId)->Option.map(direction => {
    Model.cloneId: event.sourceId,
    playerId: event.targetId,
    direction,
  })
let addClone = (state, clone) =>
  clone->Option.mapOr(state, value => {
    ...state,
    collection: Model.collectClone(state.collection, value),
  })
let assigned = (state: state, player) =>
  switch Model.playerClone(state.collection, player) {
  | Some(clone)
    if state.collection.clones->Array.length == 8 &&
      Some(clone.direction) == R12sGeometry.directions8->Array.get(0) =>
    announce("clone")
  | _ => {}
  }

let direct = () => [
  cast("cast", "1234", {postRun: ({event}) => event.castTimeMs == 1500.0 ? announce("cast") : {}}),
  gain(
    "personal",
    "E22",
    {
      condition: ({world, event}) => world.player.matches(event.targetId),
      updateState: ({state, event}) => remember(state, event.durationMs),
      postRun: ({state}) => personal(state),
    },
  ),
  hit("hit", "1235", {postRun: ({event}) => event.targetId != "" ? announce("hit") : {}}),
  execution("execution", "1235", {postRun: _ => announce("execution")}),
  gain(
    "refresh",
    "E23",
    {
      updateState: ({state, event}) => remember(state, event.durationMs),
      delayMs: ({event}) => event.durationMs,
      replace: ({event}) => event.targetId,
      postRun: ({state, event, world}) => refreshed(state, event.durationMs, world.player.isTank),
    },
  ),
  tether(
    "clone",
    "0175",
    {
      updateState: ({state, event, world}) => addClone(state, readClone(event, world)),
      postRun: ({state, world}) => assigned(state, world.player.id),
    },
  ),
]

module Read = {
  let state = (c: context<_, _>) => c.state
  let player = (c: context<_, _>) => c.world.player.id
  let tank = (c: context<_, _>) => c.world.player.isTank
  let duration = (c: context<gainInput, _>) => c.event.durationMs
  let recipient = (c: context<gainInput, _>) => c.event.targetId
  let mine = (c: context<gainInput, _>) => c.world.player.matches(c.event.targetId)
  let castTime = (c: context<castInput, _>) => c.event.castTimeMs
  let target = (c: context<hitInput, _>) => c.event.targetId
  let clone = (c: context<tetherInput, _>) => readClone(c.event, c.world)
  let one = (read, f) => c => f(read(c))
  let three = (a, b, d, f) => c => f(a(c), b(c), d(c))
  let two = (left, right, f) => c => f(left(c), right(c))
}

let projected = () => {
  open Read
  [
    cast("cast", "1234", {postRun: one(castTime, ms => ms == 1500.0 ? announce("cast") : {})}),
    gain(
      "personal",
      "E22",
      {
        condition: mine,
        updateState: two(state, duration, remember),
        postRun: one(state, personal),
      },
    ),
    hit("hit", "1235", {postRun: one(target, id => id != "" ? announce("hit") : {})}),
    execution("execution", "1235", {postRun: _ => announce("execution")}),
    gain(
      "refresh",
      "E23",
      {
        updateState: two(state, duration, remember),
        delayMs: duration,
        replace: recipient,
        postRun: three(state, duration, tank, refreshed),
      },
    ),
    tether(
      "clone",
      "0175",
      {
        updateState: two(state, clone, addClone),
        postRun: two(state, player, assigned),
      },
    ),
  ]
}

let run = triggers => {
  let definition: definition<state> = {
    id: "probe",
    zoneId: Zone("123"),
    initialState: initial,
    triggers,
  }
  let catalog = "[messages]\ncast='Cast'\npersonal='Personal'\nhit='Hit'\nexecution='Execution'\nrefresh='Refresh'\nclone='Clone'"
  let compiled = EncounterCompiler.compileEncounter(
    compilerInput(definition),
    None,
    {en: catalog, ko: catalog},
  )
  let d = Driver.create({encounter: Replay.raw(compiled.encounter)}, "probe", None, None)
  d.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0, "zoneId": "123"}))->ignore
  let log = (time, line) => d.log(time, line)->ignore
  let boss: Input.actor = {id: "40000001", name: "Boss"}
  let me: Input.actor = {id: "10000001", name: "Player"}
  let other: Input.actor = {id: "10000002", name: "Other"}
  log(1.0, "ChangePrimaryPlayer 02:10000001:Player")
  log(2.0, Input.cast("1234", boss, None, None))
  log(3.0, Input.gain("E22", boss, other, None, Some(3.0)))
  log(4.0, Input.gain("E22", boss, me, None, Some(3.0)))
  let row = (time, target, index, sequence) =>
    log(
      time,
      Input.action(
        "1235",
        boss,
        Some({target, targetIndex: index, targetCount: 2.0, actionSequence: sequence}),
      ),
    )
  row(5.0, me, 0.0, "80000001")
  row(6.0, other, 1.0, "80000001")
  row(7.0, me, 0.0, "80000002")
  row(8.0, other, 1.0, "80000002")
  log(10.0, Input.gain("E23", boss, me, None, Some(2.0)))
  let deadlines = () => d.session.logRuleTasks->Array.map(task => task.dueMs)
  LogTest.equal(deadlines(), [2010.0])
  log(500.0, Input.gain("E23", boss, me, None, Some(4.0)))
  LogTest.equal(deadlines(), [4500.0])
  log(900.0, "AddCombatant 03:10000001:Player:13:64:0000:0::0:0:1:1:0:0:0:0:100:100:0:0")
  d.tick(2010.0)->ignore
  LogTest.equal(deadlines(), [4500.0])
  d.tick(4500.0)->ignore
  LogTest.equal(deadlines(), [])
  [
    "100:80",
    "120:80",
    "120:100",
    "120:120",
    "100:120",
    "80:120",
    "80:100",
    "80:80",
  ]->Array.forEachWithIndex((point, i) => {
    let source = "4000001" ++ Int.toString(i)
    let target = "1000000" ++ Int.toString(i + 1)
    log(
      5000.0 +. Int.toFloat(i),
      "AddCombatant 03:" ++ source ++ ":Clone:0:64:0000:0::0:0:1:1:0:0:0:0:" ++ point ++ ":0:0",
    )
    log(
      5001.0 +. Int.toFloat(i),
      "Tether 23:" ++ source ++ ":Clone:" ++ target ++ ":Player:0000:0000:0175:0000:0000:0000",
    )
  })
  log(6000.0, Input.gain("E23", boss, me, None, Some(4.0)))
  LogTest.equal(deadlines(), [10000.0])
  log(6100.0, "ChangePrimaryPlayer 02:10000002:Other")
  LogTest.equal(deadlines(), [])
  d.tick(10000.0)->ignore
  LogTest.equal(d.failures, [])
  (d.alerts->Array.map(a => (a.messageKey, a.dueMs)), d.frames->Array.flatMap(f => f.ruleTrace))
}

Vitest.verify("compare direct and projected inputs", () => {
  let actual = run(direct())
  LogTest.equal(run(projected()), actual)
  let (alerts, trace) = actual
  LogTest.equal(trace->Array.length, 18)
  LogTest.equal(
    trace->Array.filter(t => t.ruleId == "refresh")->Array.map(t => (t.stage, t.reason)),
    [("resolve", "committed"), ("cancel", "ownerClosed")],
  )
  LogTest.equal(
    alerts,
    [
      ("cast", 2.0),
      ("personal", 4.0),
      ("hit", 5.0),
      ("execution", 5.0),
      ("hit", 6.0),
      ("hit", 7.0),
      ("execution", 7.0),
      ("hit", 8.0),
      ("refresh", 4500.0),
      ("clone", 5008.0),
    ],
  )
})
