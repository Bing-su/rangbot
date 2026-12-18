module Geometry = LindwurmGeometry
type direction = Geometry.direction

type tetherAbility =
  | @as("projection") Projection
  | @as("defamation") Defamation
  | @as("stack") Stack
  | @as("boss") Boss

type assignmentAbility =
  | @as("projection") Projection
  | @as("defamation") Defamation
  | @as("stack") Stack
  | @as("boss") Boss
  | @as("none") NoTether

type desiredAbility =
  | @as("projection") Projection
  | @as("defamation") Defamation
  | @as("stack") Stack
  | @as("boss") Boss
  | @as("none") NoTether
  | @as("any") AnyTether

external tetherKey: tetherAbility => string = "%identity"
external assignmentKey: assignmentAbility => string = "%identity"
external desiredKey: desiredAbility => string = "%identity"
external assignAbility: tetherAbility => assignmentAbility = "%identity"

type strategy =
  | @as("none") NoneSelected
  | @as("dn") Dn
  | @as("banana") Banana
  | @as("nukemaru") Nukemaru
type detected =
  | @as("unknown") Unknown
  | @as("dn") Dn
  | @as("banana") Banana
  | @as("nukemaru") Nukemaru
external detectedKey: detected => string = "%identity"

type cloneAssignment = {cloneId: string, playerId: string, direction: direction}
type abilityTether = {sourceId: string, direction: Null.t<direction>, ability: tetherAbility}
type lockedTether = {sourceId: string, playerId: string, direction: Null.t<direction>}
type replicationCollection = {
  clones: Geometry.ordered<cloneAssignment>,
  abilities: Geometry.ordered<abilityTether>,
  locks: Geometry.ordered<lockedTether>,
  conflicting: bool,
}
type playerAssignment = {
  playerId: string,
  cloneDirection: direction,
  ability: assignmentAbility,
  tetherDirection: Null.t<direction>,
}
type replicationPlan = {
  players: Geometry.ordered<playerAssignment>,
  order: Geometry.ordered<playerAssignment>,
  detectedStrategy: detected,
}

let playerClone = (collection, playerId) =>
  playerId->Option.flatMap(id => collection.clones->Array.find(clone => clone.playerId == id))

let abilityFor = (collection, lock: lockedTether) =>
  collection.abilities->Array.find(tether =>
    tether.ability == Boss ? tether.sourceId == lock.sourceId : tether.direction == lock.direction
  )

let playerTether = (collection, playerId) =>
  if collection.conflicting {
    None
  } else {
    playerId
    ->Option.flatMap(id => collection.locks->Array.find(lock => lock.playerId == id))
    ->Option.flatMap(abilityFor(collection, _))
  }

let playerAssignment = (plan: Null.t<replicationPlan>, playerId) =>
  switch (plan->Null.toOption, playerId) {
  | (Some(plan), Some(id)) => plan.players->Array.find(player => player.playerId == id)
  | _ => None
  }

let emptyReplication = () => {clones: [], abilities: [], locks: [], conflicting: false}

// Exact duplicate observations are idempotent. Contradictions invalidate this occurrence.
let collectClone = (state, clone: cloneAssignment) =>
  switch state.clones->Array.find(previous =>
    previous.cloneId == clone.cloneId ||
    previous.playerId == clone.playerId ||
    previous.direction == clone.direction
  ) {
  | Some(previous)
    if previous.cloneId == clone.cloneId &&
    previous.playerId == clone.playerId &&
    previous.direction == clone.direction => state
  | Some(_) => {...state, conflicting: true}
  | None => {...state, clones: state.clones->Array.concat([clone])}
  }

let collectAbility = (state, tether: abilityTether) =>
  switch state.abilities->Array.find(previous =>
    previous.sourceId == tether.sourceId ||
      (Option.isSome(previous.direction->Null.toOption) && previous.direction == tether.direction)
  ) {
  | Some(previous)
    if previous.sourceId == tether.sourceId &&
    previous.direction == tether.direction &&
    previous.ability == tether.ability => state
  | Some(_) => {...state, conflicting: true}
  | None => {...state, abilities: state.abilities->Array.concat([tether])}
  }

let collectLock = (state, tether: lockedTether) =>
  switch state.locks->Array.find(previous =>
    previous.sourceId == tether.sourceId ||
    previous.playerId == tether.playerId ||
    (Option.isSome(previous.direction->Null.toOption) && previous.direction == tether.direction)
  ) {
  | Some(previous)
    if previous.sourceId == tether.sourceId &&
    previous.playerId == tether.playerId &&
    previous.direction == tether.direction => state
  | Some(_) => {...state, conflicting: true}
  | None => {...state, locks: state.locks->Array.concat([tether])}
  }

let spawnOrder = ["N", "S", "NE", "SW", "E", "W", "SE", "NW"]
type rotation = | @as("cw") Cw | @as("ccw") Ccw
type instruction = {ability: desiredAbility, rotation: Null.t<rotation>}
let pin = (ability, rotation): instruction => {ability, rotation: rotation->Null.fromOption}

let dn = dict{
  "N": pin(Boss, None),
  "NE": pin(Projection, Some(Cw)),
  "E": pin(Stack, Some(Cw)),
  "SE": pin(Defamation, Some(Cw)),
  "S": pin(NoTether, None),
  "SW": pin(Defamation, Some(Ccw)),
  "W": pin(Stack, Some(Ccw)),
  "NW": pin(Projection, Some(Ccw)),
}
let banana = dict{
  "N": pin(Projection, Some(Cw)),
  "NE": pin(Defamation, Some(Cw)),
  "E": pin(NoTether, None),
  "SE": pin(Defamation, Some(Ccw)),
  "S": pin(Projection, Some(Ccw)),
  "SW": pin(Stack, Some(Ccw)),
  "W": pin(Boss, None),
  "NW": pin(Stack, Some(Cw)),
}
let nukemaru = dict{
  "N": pin(Projection, Some(Ccw)),
  "NE": pin(Stack, Some(Ccw)),
  "E": pin(Boss, None),
  "SE": pin(Stack, Some(Cw)),
  "S": pin(Projection, Some(Cw)),
  "SW": pin(Defamation, Some(Cw)),
  "W": pin(NoTether, None),
  "NW": pin(Defamation, Some(Ccw)),
}

let noStrategy = pin(AnyTether, None)
let desiredTether = (direction: direction, strategy: strategy) =>
  switch strategy {
  | NoneSelected => noStrategy
  | Dn => dn->Dict.get(direction)->Option.getOr(noStrategy)
  | Banana => banana->Dict.get(direction)->Option.getOr(noStrategy)
  | Nukemaru => nukemaru->Dict.get(direction)->Option.getOr(noStrategy)
  }

let completeCollection = state => {
  let count = ability =>
    state.abilities->Array.filter(tether => tether.ability == ability)->Array.length
  !state.conflicting &&
  state.clones->Array.length == 8 &&
  state.locks->Array.length == 7 &&
  state.abilities->Array.length == 7 &&
  count(Boss) == 1 &&
  count(Projection) == 2 &&
  count(Defamation) == 2 &&
  count(Stack) == 2 &&
  Geometry.directions8->Array.every(direction =>
    state.clones->Array.some(clone => clone.direction == direction)
  )
}

let assignPlayers = state => {
  let used = Set.make()
  let players = state.clones->Array.filterMap(clone => {
    let lock = state.locks->Array.find(lock => lock.playerId == clone.playerId)
    let tether = lock->Option.flatMap(abilityFor(state, _))
    switch (lock, tether) {
    | (Some(_), None) => None
    | (_, Some(tether)) if used->Set.has(tether.sourceId) => None
    | (_, _) =>
      tether->Option.forEach(tether => used->Set.add(tether.sourceId))
      Some({
        playerId: clone.playerId,
        cloneDirection: clone.direction,
        ability: tether->Option.mapOr((NoTether: assignmentAbility), tether =>
          assignAbility(tether.ability)
        ),
        tetherDirection: tether->Option.mapOr(Null.null, tether => tether.direction),
      })
    }
  })
  players->Array.length == 8 &&
  players->Array.filter(player => player.ability == NoTether)->Array.length == 1 &&
  state.locks->Array.every(lock => players->Array.some(player => player.playerId == lock.playerId))
    ? Some(players)
    : None
}

let detectStrategy = (players): detected => {
  let matches = candidate =>
    players->Array.every(player =>
      desiredTether(player.cloneDirection, candidate).ability->desiredKey ==
        player.ability->assignmentKey
    )
  let candidates: array<strategy> = [Dn, Banana, Nukemaru]
  switch candidates->Array.find(matches) {
  | Some(Dn) => Dn
  | Some(Banana) => Banana
  | Some(Nukemaru) => Nukemaru
  | _ => Unknown
  }
}

// A closed window, eight owners and seven unique tethers establish the remaining owner.
let solveReplication = (state, windowClosed): option<replicationPlan> =>
  if !windowClosed || !completeCollection(state) {
    None
  } else {
    assignPlayers(state)->Option.map(players => {
      let order =
        spawnOrder->Array.filterMap(direction =>
          players->Array.find(player => player.cloneDirection == direction)
        )
      {players, order, detectedStrategy: detectStrategy(players)}
    })
  }

let sidePosition = (assignment: playerAssignment, east) => {
  let side = east ? "E" : "W"
  switch (assignment.ability, assignment.cloneDirection, east) {
  | (Boss | Stack, _, _) => Some(side)
  | (NoTether, _, _) => Some(east ? "W" : "E")
  | (Defamation, "NW", true) => Some("NNW")
  | (Defamation, "SW", true) => Some("SSW")
  | (Defamation, "NE", false) => Some("NNE")
  | (Defamation, "SE", false) => Some("SSE")
  | (Defamation, _, _) => None
  | (Projection, "N", true) => Some("ENE")
  | (Projection, "S", true) => Some("ESE")
  | (Projection, "N", false) => Some("WSW")
  | (Projection, "S", false) => Some("WNW")
  | (Projection, _, _) => Some(side)
  }
}

let initialPosition = (assignment: playerAssignment, strategy: strategy): option<
  Geometry.direction16,
> =>
  switch (strategy, assignment.ability, assignment.cloneDirection) {
  | (NoneSelected, _, _) => None
  | (Banana, _, _) => sidePosition(assignment, false)
  | (Nukemaru, _, _) => sidePosition(assignment, true)
  | (Dn, Stack, "E") => Some("NNE")
  | (Dn, Stack, "W") => Some("NNW")
  | (Dn, Defamation, "SW") => Some("WSW")
  | (Dn, Defamation, "SE") => Some("ESE")
  | (Dn, Defamation, _) => None
  | (Dn, NoTether, _) => Some("S")
  | (Dn, _, _) => Some("N")
  }

type replay = {messageKey: string, values?: dict<string>}
let baitsProteans = (ability: assignmentAbility) => ability == Projection || ability == Stack

let firstCloneReplay = (plan, playerId, isNear): option<replay> => {
  let distance = isNear ? "Near" : "Far"
  switch (plan.detectedStrategy, playerAssignment(Null.make(plan), playerId)) {
  | (Banana | Nukemaru, Some(player)) =>
    let side = baitsProteans(player.ability) ? "Bait" : "Hitbox"
    Some({
      messageKey: "replicationReplay" ++ detectedKey(plan.detectedStrategy) ++ side ++ distance,
    })
  | (Dn, Some(player)) =>
    let group = baitsProteans(player.ability) ? "Proteans" : "Stacks"
    Some({messageKey: "replicationReplay" ++ distance ++ group})
  | _ =>
    switch (
      plan.order->Array.get(0),
      plan.order->Array.get(1),
      plan.order->Array.get(2),
      plan.order->Array.get(3),
    ) {
    | (Some(first), Some(second), Some(third), Some(fourth)) =>
      let values = dict{
        "first": assignmentKey(first.ability),
        "second": assignmentKey(second.ability),
        "third": assignmentKey(third.ability),
        "fourth": assignmentKey(fourth.ability),
      }
      Some({messageKey: "replicationReplay" ++ distance ++ "Order", values})
    | _ => None
    }
  }
}

type replayStep = | @as("second") Second | @as("third") Third | @as("fourth") Fourth
external stepKey: replayStep => string = "%identity"
type replaySeverity = | @as("info") Info | @as("alert") Alert
type followup = {messageKey: string, severity: replaySeverity}

let cloneFollowup = (plan, playerId, step: replayStep): option<followup> =>
  switch plan.detectedStrategy {
  | Banana | Nukemaru =>
    let group = switch playerAssignment(Null.make(plan), playerId) {
    | Some(player) => baitsProteans(player.ability) ? "Protean" : "Stack"
    | None => "Unknown"
    }
    let personal = step == Third ? group == "Protean" : group == "Stack"
    let strategy = detectedKey(plan.detectedStrategy)
    Some({
      messageKey: "replicationFollowup" ++ strategy ++ stepKey(step) ++ group,
      severity: personal ? Alert : Info,
    })
  | _ => None
  }
