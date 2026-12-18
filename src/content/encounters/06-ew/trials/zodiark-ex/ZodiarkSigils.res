open EncounterDefinition
module Data = ZodiarkState
module Evidence = PositionEvidence
module Compass = CompassGeometry

type state = Data.state
type tether = {id: string, targetId: string}
type portalCapture = {revision: int, actor: Null.t<Evidence.reference>}
type portalContext = {
  state: state,
  event: tether,
  world: Evidence.world,
  capture: portalCapture,
  query: option<Evidence.outcome>,
}

type sigilCast = {
  sourceId: string,
  abilityId: string,
  x?: Compass.logCoordinate,
  y?: Compass.logCoordinate,
}
type castContext = {state: state, event: sigilCast, world: Evidence.world}
type sigilResult = Laser(Data.firstLaser) | Warning(string)
external laserKey: Data.firstLaser => string = "%identity"
external bindPortal: positionRule<
  tetherEvent,
  tetherMatch,
  portalContext,
  state,
  decision<state>,
  portalCapture,
> => trigger = "%identity"

let greenBeam = "67E4"
let redBox = "67E5"
let blueCone = "67E6"
let sigilMatch: castMatch = {abilityId: Many([greenBeam, redBox, blueCone]), source: "Arcane Sigil"}
let portalPosition: Evidence.options = {maxAgeMs: 1500.0}
let portalQuery: Evidence.timing = {maxAgeMs: 750.0, timeoutMs: 750.0}

let opposite = (side: Data.cardinal): Data.cardinal =>
  switch side {
  | N => S
  | E => W
  | S => N
  | W => E
  }

let portalSide = ({x, y}: Evidence.sample): option<Data.cardinal> => {
  if x < 100.0 {
    Some(W)
  } else if x > 100.0 {
    Some(E)
  } else if y < 100.0 {
    Some(N)
  } else if y > 100.0 {
    Some(S)
  } else {
    None
  }
}

let guidePortal = ({state, capture, event, world, query}: portalContext): decision<state> => {
  let side =
    Evidence.sample(world, capture.actor, portalPosition, query)->Option.flatMap(portalSide)
  switch side {
  | None => {diagnostic: InsufficientEvidence}
  | Some(side) if event.id == "00A4" => {
      state: {...state, lastSigilDir: Null.make(side)},
      alerts: [authoredAlert("sigilCone", ~options={values: dict{"dir": Data.cardinalKey(side)}})],
    }
  | Some(side) =>
    let safe = opposite(side)
    {
      state: {...state, lastSigilDir: Null.make(safe)},
      alerts: [authoredAlert("global.direction." ++ Data.cardinalKey(safe))],
    }
  }
}

let recordPortal = bindPortal({
  id: "portal-tether",
  eventKind: Tether,
  match: {id: Many(["00A4", "00AB"]), source: Data.zodiark},
  updateState: ({state}: portalContext) => {
    ...state,
    lastSigilDir: Null.null,
    portalRevision: state.portalRevision + 1,
  },
  capture: ({state, event, world}: portalContext): portalCapture => {
    revision: state.portalRevision,
    actor: world.actor(Some(event.targetId)).reference,
  },
  guard: ({state, capture}: portalContext) => state.portalRevision == capture.revision,
  request: ({world, capture}: portalContext) =>
    Evidence.missingPositionRequest(world, [capture.actor], portalPosition, portalQuery),
  postRun: guidePortal,
})

let isCenter = ({x}: Data.sigil) => x > 90.0 && x < 110.0

let singleSigil = (sigil: Data.sigil) =>
  switch sigil.abilityId {
  | "67E4" => Some(Laser(isCenter(sigil) ? Sides : Unresolved))
  | "67E5" => Some(Warning("global.direction.S"))
  | "67E6" => Some(Warning("global.direction.N"))
  | _ => None
  }

let threeSigils = (center: option<Data.sigil>) =>
  switch center->Option.map(sigil => sigil.abilityId) {
  | Some("67E4") => Some(Warning("frontSides"))
  | Some("67E5") => Some(Warning("backMiddle"))
  | Some("67E6") => Some(Warning("frontMiddle"))
  | _ => None
  }

let sigilBatch = (state: state) => {
  let group = state.frontSigils
  switch group->Array.get(0) {
  | None => None
  // The next green ray can begin casting before the first ray resolves.
  | Some(first) if state.firstLaser != Null.null && first.abilityId == greenBeam => None
  | Some(first) =>
    switch group->Array.length {
    | 1 => singleSigil(first)
    | 2 if group->Array.every(sigil => sigil.abilityId == greenBeam) => Some(Laser(Middle))
    | 3 => group->Array.find(isCenter)->threeSigils
    | _ => None
    }
  }
}

let collect = ({state, event, world}: castContext) => {
  let actor = world.actor(Some(event.sourceId)).id
  switch (actor, Compass.measured(event.x), Compass.measured(event.y)) {
  | (Some(actorId), Some(x), Some(y))
    if y < 100.0 && !(state.frontSigils->Array.some(sigil => sigil.actorId == actorId)) => {
      ...state,
      frontSigils: state.frontSigils->Array.concat([{actorId, x, abilityId: event.abilityId}]),
    }
  | _ => state
  }
}

let resolveSigils = ({state}: Data.context): decision<state> => {
  let message = sigilBatch(state)
  let firstLaser = switch message {
  | Some(Laser(laser)) => Null.make(laser)
  | _ => state.firstLaser
  }
  let key = switch message {
  | Some(Warning(key)) => Some(key)
  | Some(Laser(laser)) if laser != Unresolved => Some(laserKey(laser))
  | _ => None
  }
  {
    state: {...state, frontSigils: [], firstLaser},
    alerts: key->Option.mapOr([], key => [authoredAlert(key, ~options={durationMs: 4000.0})]),
  }
}

let secondLaser = ({state}: Data.context): decision<state> => {
  let alerts = switch state.firstLaser->Null.toOption {
  | Some(Sides) => [authoredAlert("laserMiddle")]
  | Some(Middle) => [authoredAlert("laserSides")]
  | _ => []
  }
  {state: {...state, firstLaser: Null.null}, alerts}
}

let rules = [
  recordPortal,
  bindAbility({
    id: "front-sigil-collect",
    eventKind: StartsUsing,
    match: sigilMatch,
    updateState: collect,
  }),
  bindAbility({
    id: "front-sigil-resolve",
    eventKind: StartsUsing,
    match: sigilMatch,
    delayMs: Fixed(200.0),
    suppressMs: Fixed(500.0),
    postRun: resolveSigils,
  }),
  bindAbility({
    id: "green-laser-second",
    eventKind: ActionEffect,
    match: {abilityId: One(greenBeam), source: "Arcane Sigil"},
    condition: ({state}: Data.context) => state.firstLaser != Null.null,
    suppressMs: Fixed(1000.0),
    postRun: secondLaser,
  }),
]
