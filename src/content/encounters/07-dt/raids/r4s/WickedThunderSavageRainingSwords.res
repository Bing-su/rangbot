open EncounterDefinition
module Fight = WickedThunderSavageState
type state = Fight.state
type context = Fight.context
type sequence = {sequence: int}
type discovery = Fight.captured<sequence>

@val @scope("Number") external parseInt: (string, int) => float = "parseInt"

let boss = Fight.boss

// Each triplet points to the preceding triplet. The initial triplet points to the boss.
let connectedTriplets = (tethers: array<Fight.tether>, bossId) => {
  let rec verify = offset =>
    if offset >= tethers->Array.length {
      true
    } else {
      let group = tethers->Array.slice(~start=offset, ~end=offset + 3)
      let targets =
        offset == 0
          ? [bossId]
          : tethers
            ->Array.slice(~start=offset - 3, ~end=offset)
            ->Array.map(tether => tether.sourceId)
      let id = offset == 0 ? "0117" : "0118"
      let sources = group->Array.map(tether => tether.sourceId)->Set.fromArray
      let paired = group->Array.map(tether => tether.targetId)->Set.fromArray
      group->Array.every(tether => tether.id == id && targets->Array.includes(tether.targetId)) &&
      sources->Set.size == 3 &&
      (offset == 0 || paired->Set.size == 3) &&
      verify(offset + 3)
    }
  verify(0)
}

let safePair = (tethers: array<Fight.tether>, firstId) => {
  // Actor IDs are consecutive, left then right, south to north on each side.
  let indices = tethers->Array.map(tether => parseInt(tether.sourceId, 16) -. firstId)
  if (
    indices->Set.fromArray->Set.size != 6 ||
      indices->Array.some(index => index < 0.0 || index > 7.0)
  ) {
    None
  } else {
    let first = indices->Array.slice(~end=3)
    let second = indices->Array.slice(~start=3)
    let left = index => index < 4.0
    let right = index => index >= 4.0
    let across =
      (first->Array.every(left) && second->Array.every(right)) ||
        (first->Array.every(right) && second->Array.every(left))
    if !across {
      None
    } else {
      let missing = candidates => candidates->Array.find(index => !(indices->Array.includes(index)))
      switch (missing([0.0, 1.0, 2.0, 3.0]), missing([4.0, 5.0, 6.0, 7.0])) {
      | (Some(left), Some(right)) => Some((4 - Float.toInt(left), 8 - Float.toInt(right)))
      | _ => None
      }
    }
  }
}

let safeSpots = (swords: Fight.swords, count) =>
  switch (swords.firstId->Null.toOption, swords.side->Null.toOption) {
  | (Some(firstId), Some(side)) if swords.tethers->Array.length >= count =>
    let tethers = swords.tethers->Array.slice(~end=count)
    if !connectedTriplets(tethers, swords.bossId) {
      None
    } else {
      let rec collect = (offset, left, right) =>
        if offset == count {
          let spots = side == "left" ? left : right
          if count == 18 {
            [1, 2, 3, 4]
            ->Array.find(spot => !(spots->Array.includes(spot)))
            ->Option.map(last => spots->Array.concat([last]))
          } else {
            Some(spots)
          }
        } else {
          switch safePair(tethers->Array.slice(~start=offset, ~end=offset + 6), firstId) {
          | Some((nextLeft, nextRight))
            if !(left->Array.includes(nextLeft)) && !(right->Array.includes(nextRight)) =>
            collect(offset + 6, left->Array.concat([nextLeft]), right->Array.concat([nextRight]))
          | _ => None
          }
        }
      collect(0, [], [])
    }
  | _ => None
  }

let announce = (state: state): decision<state> => {
  let swords = state.swords
  let route = swords.routeAtMs->Null.toOption->Option.isSome
  let at = route ? swords.routeAtMs : swords.startAtMs
  switch at->Null.toOption {
  | Some(atMs) if !swords.announced && (route || !swords.startAnnounced) =>
    let spots = safeSpots(swords, route ? 18 : 6)
    switch (spots, swords.side->Null.toOption) {
    | (Some(spots), Some(side)) =>
      switch spots->Array.get(0) {
      | Some(first) =>
        let expiresAtMs = atMs +. (route ? 24000.0 : 8000.0)
        let order = spots->Array.map(spot => Int.toString(spot))->Array.join(" => ")
        let alert =
          authoredAlert(
            route ? "swordsRoute" : "swordsStart",
            ~options={severity: route ? Info : Alert, expiresAtMs},
          )->withValues(
            dict{"side": Text(side), "order": Text(order), "first": Numeric(Int.toFloat(first))},
          )
        {
          state: {...state, swords: {...swords, startAnnounced: true, announced: route}},
          alerts: [alert],
        }
      | _ => {state, diagnostic: InsufficientEvidence}
      }
    | _ => {state, diagnostic: InsufficientEvidence}
    }
  | _ => {state: state}
  }
}

let startSwords = ({state, event, world}: context) => {
  ...state,
  swords: {
    sequence: state.swords.sequence + 1,
    active: true,
    firstId: Null.null,
    side: Null.null,
    bossId: world.actor(Some(event.sourceId)).id->Option.getOr(""),
    tethers: [],
    startAtMs: Null.null,
    startAnnounced: false,
    routeAtMs: Null.null,
    announced: false,
  },
}

let captureDiscovery = ({state}: discovery): sequence => {sequence: state.swords.sequence}
let requestDiscovery = (_: discovery) => Some(
  PositionQueryFields.npc({bnpcId: 17327.0, maxAgeMs: 1000.0, timeoutMs: 1000.0}),
)
let finishDiscovery = (context: discovery): decision<state> => {
  let {state, capture} = context
  if !state.swords.active || state.swords.sequence != capture.sequence {
    {}
  } else {
    let ids =
      PositionQueryFields.positions(context.query)->Option.mapOr([], positions =>
        positions->Array.map(position => parseInt(position.actorId, 16))
      )
    let first = Math.minMany(ids)
    if ids->Array.length != 8 || ids->Array.some(id => id < first || id > first +. 7.0) {
      {diagnostic: InsufficientEvidence}
    } else {
      announce({...state, swords: {...state.swords, firstId: Null.make(first)}})
    }
  }
}

let personalSword = (context: context) => context.state.swords.active && Fight.personal(context)
let rememberSide = ({state, event}: context): decision<state> =>
  switch CompassGeometry.measured(event.sourceSnapshot.x) {
  | Some(x) if x != 100.0 =>
    announce({...state, swords: {...state.swords, side: Null.make(x < 100.0 ? "left" : "right")}})
  | _ => {diagnostic: InsufficientEvidence}
  }

let collectingTethers = ({state}: context) =>
  state.swords.active && state.swords.tethers->Array.length < 18
let rememberTether = ({state, event, world, nowMs}: context): decision<state> => {
  switch (world.actor(Some(event.sourceId)).id, world.actor(Some(event.targetId)).id) {
  | (Some(sourceId), Some(targetId)) =>
    let swords = state.swords
    // The same edge can recur later. The timestamp distinguishes repeat tethers.
    let duplicate =
      swords.tethers->Array.some(seen =>
        seen.sourceId == sourceId &&
        seen.targetId == targetId &&
        seen.id == event.id &&
        seen.time == event.time
      )
    if duplicate {
      {}
    } else {
      let tether: Fight.tether = {sourceId, targetId, id: event.id, time: event.time}
      let tethers = swords.tethers->Array.concat([tether])
      let length = tethers->Array.length
      let startAtMs = length == 6 ? Null.make(nowMs) : swords.startAtMs
      let routeAtMs = length == 18 ? Null.make(nowMs) : swords.routeAtMs
      announce({...state, swords: {...swords, tethers, startAtMs, routeAtMs}})
    }
  | _ => {}
  }
}
let endSwords = ({state}: context) => {...state, swords: {...state.swords, active: false}}

let rules = [
  bindAbility({
    id: "swords-start",
    eventKind: StartsUsing,
    match: {abilityId: One("9616"), source: "Wicked Thunder"},
    updateState: startSwords,
  }),
  bindPositionCast({
    id: "swords-discover",
    eventKind: StartsUsing,
    match: {abilityId: One("9616"), source: "Wicked Thunder"},
    capture: captureDiscovery,
    request: requestDiscovery,
    task: {key: _ => "swords-discovery"},
    postRun: finishDiscovery,
  }),
  bindAbility({
    id: "swords-side",
    eventKind: ActionEffect,
    match: {abilityId: One("9617")},
    condition: personalSword,
    postRun: rememberSide,
  }),
  bindTether({
    id: "swords-tethers",
    eventKind: Tether,
    match: {id: Many(["0117", "0118"])},
    condition: collectingTethers,
    postRun: rememberTether,
  }),
  bindAbility({
    id: "swords-end",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9AB9", "9622", "95F9", "95FA", "95FB"]), source: "Wicked Thunder"},
    updateState: endSwords,
  }),
]
