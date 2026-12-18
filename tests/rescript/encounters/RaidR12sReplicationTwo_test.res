open EncounterTimelineScenario
open LindwurmReplicationModel

module Check = LogTest.Check
type operation = replicationCollection => replicationCollection
type model = {seen: Set.t<int>, mutable closed: bool}
type real = {mutable collection: replicationCollection, mutable closed: bool}
type command = {check: model => bool, run: (model, real) => unit, toString: unit => string}
type sequence
type state = {model: model, real: real}
@module("fast-check")
external shuffle: (
  array<operation>,
  {"minLength": int, "maxLength": int},
) => Check.generator<array<operation>> = "shuffledSubarray"
@module("fast-check") external constant: command => Check.generator<command> = "constant"
@module("fast-check")
external commands: (
  array<Check.generator<command>>,
  {"maxCommands": int},
) => Check.generator<sequence> = "commands"
@module("fast-check") external modelRun: (unit => state, sequence) => unit = "modelRun"

let clones: array<cloneAssignment> = CompassGeometry.directions8->Array.mapWithIndex((
  direction,
  index,
) => {
  direction,
  cloneId: `clone-${Int.toString(index)}`,
  playerId: `player-${Int.toString(index)}`,
})
let abilities =
  CompassGeometry.directions8
  ->Array.mapWithIndex((direction, index): option<abilityTether> => {
    let desired: desiredAbility = desiredTether(direction, (Dn: strategy)).ability
    let observed: option<tetherAbility> = switch desired {
    | Projection => Some(Projection)
    | Defamation => Some(Defamation)
    | Stack => Some(Stack)
    | Boss => Some(Boss)
    | NoTether | AnyTether => None
    }
    observed->Option.map(ability => {
      let sourceId = ability == Boss ? "boss" : `ability-${Int.toString(index)}`
      let direction = ability == Boss ? Null.null : Null.make(direction)
      {sourceId, direction, ability}
    })
  })
  ->Array.filterMap(value => value)
let locks: array<lockedTether> = abilities->Array.map(tether => {
  let clone =
    clones
    ->Array.find(clone =>
      desiredKey(desiredTether(clone.direction, (Dn: strategy)).ability) ==
        tetherKey(tether.ability) &&
        (tether.ability == Boss || Null.make(clone.direction) == tether.direction)
    )
    ->Option.getOrThrow(~message="Missing fixture owner")
  let sourceId = tether.ability == Boss ? "boss" : `locked-${Driver.text(tether.direction)}`
  {playerId: clone.playerId, sourceId, direction: tether.direction}
})
let operations: array<operation> =
  clones
  ->Array.map(value => state => collectClone(state, value))
  ->Array.concat(abilities->Array.map(value => state => collectAbility(state, value)))
  ->Array.concat(locks->Array.map(value => state => collectLock(state, value)))
let collection = () =>
  operations->Array.reduce(emptyReplication(), (state, operation) => operation(state))

check(
  "r12s-replication-two",
  "requires a closed collection window and complete ownership before assigning the no-tether player",
  () => {
    let state = collection()
    equal(solveReplication(state, false), None)
    equal(solveReplication({...state, clones: state.clones->Array.slice(~start=1)}, true), None)
    equal(solveReplication({...state, locks: state.locks->Array.slice(~start=1)}, true), None)
    equal(
      solveReplication({...state, abilities: state.abilities->Array.slice(~start=1)}, true),
      None,
    )
    let plan = solveReplication(state, true)->Option.getOrThrow
    equal(plan.detectedStrategy, (Dn: detected))
    partial(plan.players->Array.find(player => player.cloneDirection == "S"), {"ability": "none"})
    equal(
      plan.order->Array.map(player => player.cloneDirection),
      ["N", "S", "NE", "SW", "E", "W", "SE", "NW"],
    )
  },
)

check(
  "r12s-replication-two",
  "separates selected strategy from observed abilities without consuming the replay plan",
  () => {
    let plan =
      solveReplication(collection(), true)->Option.getOrThrow(~message="Missing complete plan")
    equal(
      plan.players->Array.map(player => initialPosition(player, NoneSelected)),
      Array.fromInitializer(~length=8, _ => None),
    )
    equal(
      plan.players->Array.map(player => initialPosition(player, (Dn: strategy))),
      ["N", "N", "NNE", "ESE", "S", "WSW", "NNW", "N"]->Array.map(item => Some(item)),
    )
    let before = Driver.json(plan)
    plan.order->Array.forEach(player => initialPosition(player, (Dn: strategy))->ignore)
    equal(Driver.json(plan), before)
  },
)

check(
  "r12s-replication-two",
  "rejects conflicting owners, reused sources and unknown ability sources",
  () => {
    let state = collection()
    equal(
      solveReplication(
        collectClone(state, {cloneId: "new", playerId: "player-0", direction: "N"}),
        true,
      ),
      None,
    )
    equal(
      solveReplication(
        collectLock(state, {sourceId: "new", playerId: "player-0", direction: Null.make("NW")}),
        true,
      ),
      None,
    )
    let unknown: lockedTether = {sourceId: "unknown", playerId: "player-0", direction: Null.null}
    equal(
      solveReplication(
        {...state, locks: [unknown]->Array.concat(state.locks->Array.slice(~start=1))},
        true,
      ),
      None,
    )
  },
)

check(
  "r12s-replication-two",
  "collects permutations and duplicates without making the result depend on arrival order",
  () => {
    let size = operations->Array.length
    let ordered = shuffle(operations, {"minLength": size, "maxLength": size})
    Check.twoArguments(ordered, Check.integer({"min": 0.0, "max": 4.0}), (ordered, repeats) => {
      let result = ordered->Array.reduce(
        emptyReplication(),
        (state, operation) => {
          let current = ref(operation(state))
          for _ in 1 to Int.fromFloat(repeats) {
            current := operation(current.contents)
          }
          current.contents
        },
      )
      equal(
        solveReplication(result, true)->Option.map(plan => plan.order),
        solveReplication(collection(), true)->Option.map(plan => plan.order),
      )
    })->Check.verify(Dict.make())
  },
)

check(
  "r12s-replication-two",
  "matches a set-based collection model across observation, deadline, cancellation and restart commands",
  () => {
    let verify = (model: model, real: real) =>
      equal(
        solveReplication(real.collection, real.closed)->Option.isSome,
        model.closed && model.seen->Set.size == operations->Array.length,
      )
    let observe: array<command> = operations->Array.mapWithIndex((operation, index) => {
      check: model => !model.closed,
      run: (model, real) => {
        model.seen->Set.add(index)
        real.collection = operation(real.collection)
        verify(model, real)
      },
      toString: () => `observe(${Int.toString(index)})`,
    })
    let close = {
      check: _ => true,
      run: (model, real) => {
        model.closed = true
        real.closed = true
        verify(model, real)
      },
      toString: () => "deadline",
    }
    let restart = {
      check: _ => true,
      run: (model, real) => {
        model.seen->Set.clear
        model.closed = false
        real.collection = emptyReplication()
        real.closed = false
        verify(model, real)
      },
      toString: () => "cancel-and-restart",
    }
    let sequences = commands(
      [Check.constants(observe), constant(close), constant(restart)],
      {"maxCommands": 80},
    )
    Check.property(sequences, sequence =>
      modelRun(
        () => {
          model: {seen: Set.make(), closed: false},
          real: {collection: emptyReplication(), closed: false},
        },
        sequence,
      )
    )->Check.verify(Dict.make())
  },
)
