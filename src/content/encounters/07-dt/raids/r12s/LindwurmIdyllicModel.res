module Geometry = LindwurmGeometry
module Replication = LindwurmReplicationModel

type ability = | @as("stack") Stack | @as("defamation") Defamation
external abilityKey: ability => string = "%identity"
type dodge = | @as("frontBack") FrontBack | @as("sides") Sides
external dodgeKey: dodge => string = "%identity"

type plannedClone = {direction: Geometry.direction, playerId: string, ability: ability}
type spawnedClone = {id: string, direction: Geometry.direction}
type actors = {ew: Null.t<string>, ns: Null.t<string>, snaking: Null.t<string>}
type visionSeven = {
  sides: Null.t<dodge>,
  platform: Null.t<Geometry.direction>,
  announced: bool,
}
type idyllicState = {
  collection: Replication.replicationCollection,
  spawned: Geometry.ordered<spawnedClone>,
  vision: Null.t<int>,
  pair: int,
  plan: Null.t<Geometry.ordered<plannedClone>>,
  actors: actors,
  cleaveOrigin: Null.t<Geometry.direction>,
  visionSeven: visionSeven,
  visionEight: Null.t<dodge>,
}

let initialIdyllic = () => {
  collection: Replication.emptyReplication(),
  spawned: [],
  vision: Null.null,
  pair: 0,
  plan: Null.null,
  actors: {ew: Null.null, ns: Null.null, snaking: Null.null},
  cleaveOrigin: Null.null,
  visionSeven: {sides: Null.null, platform: Null.null, announced: false},
  visionEight: Null.null,
}

let abilityAt = (collection: Replication.replicationCollection, direction) =>
  switch collection.abilities->Array.find(tether => tether.direction == direction) {
  | Some({ability: Stack}) => Some((Stack: ability))
  | Some({ability: Defamation}) => Some((Defamation: ability))
  | _ => None
  }

let planClone = (collection: Replication.replicationCollection, direction): option<
  plannedClone,
> => {
  let clone = collection.clones->Array.find(clone => clone.direction == direction)
  clone->Option.flatMap(clone => {
    collection.locks
    ->Array.find(lock => lock.playerId == clone.playerId)
    ->Option.flatMap(lock => abilityAt(collection, lock.direction))
    ->Option.map(ability => {direction, playerId: clone.playerId, ability})
  })
}

// Resolve from complete ownership and slot evidence. Subsequent actor removal leaves the plan intact.
let solveIdyllic = state => {
  let collection = state.collection
  switch state.spawned->Array.get(0) {
  | Some(first)
    if !collection.conflicting &&
    collection.clones->Array.length == 8 &&
    collection.locks->Array.length == 8 &&
    collection.abilities->Array.length == 8 =>
    let parity = mod(Geometry.directions8->Array.indexOf(first.direction), 2)
    let primary = Geometry.directions8->Array.filterWithIndex((_, index) => mod(index, 2) == parity)
    let secondary =
      Geometry.directions8->Array.filterWithIndex((_, index) => mod(index, 2) != parity)
    let plan = primary->Array.concat(secondary)->Array.filterMap(planClone(collection, _))
    plan->Array.length == 8 ? Some(plan) : None
  | _ => None
  }
}

let visionStacks = (state, second) =>
  state.plan
  ->Null.toOption
  ->Option.map(plan =>
    plan
    ->Array.slice(~start=second ? 4 : 0, ~end=second ? 8 : 4)
    ->Array.filterMap(clone => clone.ability == Stack ? Some(clone.direction) : None)
  )

type pairAssignment = {message: string, personal: bool}
let pairAssignment = (state, index, playerId): option<pairAssignment> =>
  switch (Geometry.directions8->Array.get(index), Geometry.directions8->Array.get(index + 4)) {
  | (Some(direction), Some(opposite)) =>
    let direction = Null.make(direction)
    let opposite = Null.make(opposite)
    switch (abilityAt(state.collection, direction), abilityAt(state.collection, opposite)) {
    | (Some(ability), Some(other)) if ability == other =>
      let owners =
        state.collection.locks->Array.filter(lock =>
          lock.direction == direction || lock.direction == opposite
        )
      if owners->Array.length == 2 {
        let personal = owners->Array.some(owner => Some(owner.playerId) == playerId)
        Some({message: abilityKey(ability) ++ (personal ? "Self" : ""), personal})
      } else {
        None
      }
    | _ => None
    }
  | _ => None
  }

type visionPair = {first: string, second: string, personal: bool}
let visionFour = (state, playerId): option<visionPair> => {
  let index = state.pair
  if index > 3 {
    Some({first: "towers", second: "towers", personal: false})
  } else if state.collection.conflicting {
    None
  } else {
    let current = pairAssignment(state, index, playerId)
    let next =
      index == 3
        ? Some("towers")
        : pairAssignment(state, index + 1, playerId)->Option.map(next => next.message)
    switch (current, next) {
    | (Some({message, personal}), Some(second)) => Some({first: message, second, personal})
    | _ => None
    }
  }
}
