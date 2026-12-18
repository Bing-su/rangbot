open EncounterDefinition
module Data = SophiaUnrealState
type state = Data.state
type world = Data.world
module Compass = CompassGeometry

type coordinate = option<Compass.logCoordinate>
type spawnEvent = {id: string, x: coordinate, y: coordinate}
type spawnContext = {state: state, event: spawnEvent, world: world, nowMs: float}
type castEvent = {castTimeMs: float}
type castContext = {state: state, event: castEvent, nowMs: float}
type removalEvent = {id: string}
type removalContext = {state: state, event: removalEvent, world: world}
type removal = RemovedCombatant
type removalMatch = {name: string}
external bindRemoval: decisionRule<removal, removalMatch, 'context, 'state> => trigger = "%identity"

let clone = "Aion Teleos"
let quadrants: array<Data.cloneSpot> = [NW, NE, SW, SE]
let cloneCleanupMs = 5000.0
let clonesPerWave = 4
external quadrantKey: Data.cloneSpot => string = "%identity"

let cloneSpot = (x, y): Data.cloneSpot =>
  switch (Compass.measured(x), Compass.measured(y)) {
  | (Some(x), Some(y)) =>
    let column = Math.round(x)
    if column == 0.0 {
      Center
    } else if y > 0.0 {
      column < 0.0 ? SW : SE
    } else if column < 0.0 {
      NW
    } else {
      NE
    }
  | _ => Unknown
  }

let safeQuadrants = (wave: Data.cloneWave) => {
  let unsafe = Set.make()
  let knownTethers = ref(0)
  let allLocated =
    wave.tethers
    ->Dict.toArray
    ->Array.every(((id, spell)) =>
      switch wave.spots->Dict.get(id) {
      | None => true
      | Some(spot) =>
        knownTethers := knownTethers.contents + 1
        // Center clones only copy Thunder II.
        switch (spell, spot) {
        | (Thunder, _) | (_, Center) => true
        | (_, Unknown) => false
        | (Aero, spot) =>
          unsafe->Set.add(spot)
          true
        }
      }
    )
  allLocated && knownTethers.contents == clonesPerWave
    ? quadrants->Array.filter(spot => !(unsafe->Set.has(spot)))
    : []
}

let recordPosition = ({state, event, world, nowMs}: spawnContext) =>
  switch world.actor(event.id).id {
  | None => state
  | Some(id) =>
    let spot = cloneSpot(event.x, event.y)
    switch Data.activeClones(state.clones, nowMs) {
    | Some(wave) if wave.execute->Null.toOption->Option.isNone =>
      let spots = Dict.copy(wave.spots)
      spots->Dict.set(id, spot)
      {...state, clones: Null.make({...wave, spots})}
    | Some(wave) if wave.spots->Dict.get(id)->Option.isSome => state
    | _ =>
      // A new spawn after Execute opens the next set even when the old hit was missed.
      let spots = Dict.make()
      spots->Dict.set(id, spot)
      {
        ...state,
        clones: Null.make({
          Data.spots,
          aeroTethersAfterMs: Null.null,
          tethers: Dict.make(),
          execute: Null.null,
        }),
      }
    }
  }

let clearRemoved = ({state, event, world}: removalContext) =>
  switch (state.clones->Null.toOption, world.actor(event.id).id) {
  | (Some(wave), Some(id))
    if wave.execute->Null.toOption->Option.isNone && wave.spots->Dict.get(id)->Option.isSome =>
    // When both Execute rows are missed, the clones' disappearance supplies the boundary.
    let allRemoved =
      wave.spots
      ->Dict.keysToArray
      ->Array.every(cloneId => world.actor(cloneId).generation->Option.isNone)
    allRemoved ? {...state, clones: Null.null} : state
  | _ => state
  }

let rememberTether = ({state, event, world, nowMs}: Data.sourceContext) =>
  switch (Data.activeClones(state.clones, nowMs), world.actor(event.sourceId).id) {
  | (Some(wave), Some(id)) if wave.tethers->Dict.get(id)->Option.isNone =>
    let aero = wave.aeroTethersAfterMs->Null.mapOr(false, after => nowMs >= after)
    let tethers = Dict.copy(wave.tethers)
    tethers->Dict.set(id, aero ? Aero : Thunder)
    {...state, clones: Null.make({...wave, tethers})}
  | _ => state
  }

let resolveExecute = ({state, event, nowMs}: castContext): decision<state> =>
  switch Data.activeClones(state.clones, nowMs) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(wave) =>
    let durationMs = event.castTimeMs
    let execute: Data.execution = {
      clearAtMs: nowMs +. durationMs +. cloneCleanupMs,
      resolved: false,
    }
    let next = {...state, clones: Null.make({...wave, execute: Null.make(execute)})}
    switch safeQuadrants(wave) {
    | [first] => {
        state: next,
        alerts: [
          authoredAlert(
            "executeSingle",
            ~options={durationMs, values: dict{"first": quadrantKey(first)}},
          ),
        ],
      }
    | [first, second] =>
      let values = dict{"first": quadrantKey(first), "second": quadrantKey(second)}
      {state: next, alerts: [authoredAlert("executeEither", ~options={durationMs, values})]}
    | _ => {state: next, diagnostic: InsufficientEvidence}
    }
  }

let rules = [
  bindCombatantName({
    id: "record-clone-position",
    eventKind: AddedCombatant,
    match: {name: clone},
    updateState: recordPosition,
  }),
  bindRemoval({
    id: "clear-disappeared-clones",
    eventKind: RemovedCombatant,
    match: {name: clone},
    updateState: clearRemoved,
  }),
  bindAbility({
    id: "clone-thunder",
    eventKind: StartsUsing,
    match: {abilityId: One("7DA5"), source: clone},
    updateState: ({state, nowMs}: Data.stateTime) =>
      switch Data.activeClones(state.clones, nowMs) {
      | Some(wave)
        if wave.aeroTethersAfterMs
        ->Null.toOption
        ->Option.isNone => // The first set of tethers counts as Thunder during the one-second gap.
        {...state, clones: Null.make({...wave, aeroTethersAfterMs: Null.make(nowMs +. 1000.0)})}
      | _ => state
      },
  }),
  bindTether({
    id: "clone-tethers",
    eventKind: Tether,
    match: {id: One("002D")},
    updateState: rememberTether,
  }),
  bindAbility({
    id: "light-dew",
    eventKind: ActionEffect,
    match: {abilityId: One("7D9D"), source: Data.sophia},
    condition: ({state, nowMs}: Data.stateTime) =>
      Data.activeClones(state.clones, nowMs)->Option.isSome,
    alert: authoredAlert("avoidHeadLaser", ~options={severity: Info}),
  }),
  bindAbility({
    id: "execute",
    eventKind: StartsUsing,
    match: {abilityId: One("7DA4"), source: Data.sophia},
    postRun: resolveExecute,
  }),
  bindAbility({
    id: "execute-resolved",
    eventKind: ActionEffect,
    match: {abilityId: One("7DA4"), source: Data.sophia},
    updateState: ({state, nowMs}: Data.stateTime) =>
      switch state.clones->Null.toOption {
      | Some(wave) if !(wave.execute->Null.mapOr(false, execute => execute.resolved)) =>
        let execute: Data.execution = {clearAtMs: nowMs +. cloneCleanupMs, resolved: true}
        {...state, clones: Null.make({...wave, execute: Null.make(execute)})}
      | _ => state
      },
  }),
]
