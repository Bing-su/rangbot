open EncounterDefinition
type state = OrigenicsState.state
type stateContext = {state: state}
type ability = {abilityId: string}
type castContext = {event: ability, state: state}
type turretContext = {event: CompassGeometry.point, state: state}

let boss = "Deceiver"
let cast = castFrom(boss)

let turretLane = y => {
  let row = Math.round(y)
  if row < -155.0 {
    "farNorth"
  } else if row < -145.0 {
    "middleNorth"
  } else if row < -135.0 {
    "middleSouth"
  } else {
    "farSouth"
  }
}

let laserLash = (state: state) =>
  switch state.turretSide->Null.toOption {
  | None => authoredAlert("flickeringTurrets")
  | Some(side) =>
    let lanes = side == "east" ? state.flickering.east : state.flickering.west
    if lanes->Array.length != 2 {
      authoredAlert("flickeringTurrets")
    } else {
      let message = switch (
        lanes->Array.includes("middleNorth"),
        lanes->Array.includes("middleSouth"),
      ) {
      | (true, true) => "middleLanes"
      | (true, false) => "middleNorthLane"
      | (false, true) => "middleSouthLane"
      | (false, false) => "farLanes"
      }
      authoredAlert(message, ~options={values: dict{"side": side}})
    }
  }

let collectTurret = ({event, state}: turretContext) =>
  if event.x == -172.0 || event.x == 0.0 {
    state
  } else {
    let west = event.x < -172.0
    let lane = turretLane(event.y)
    let lanes = west ? state.flickering.west : state.flickering.east
    if lanes->Array.includes(lane) {
      state
    } else {
      let lanes = lanes->Array.concat([lane])
      let flickering = west
        ? {...state.flickering, west: lanes}
        : {...state.flickering, east: lanes}
      {...state, turretSide: Null.make(west ? "west" : "east"), flickering}
    }
  }

let recoverFarNorth = ({state}: stateContext): decision<state> => {
  let eastFlickers = state.flickering.east->Array.includes("farNorth")
  let westFlickers = state.flickering.west->Array.includes("farNorth")
  if eastFlickers == westFlickers {
    {diagnostic: InsufficientEvidence}
  } else {
    let key = eastFlickers ? "northLaneKnockbackLeft" : "northLaneKnockbackRight"
    {alerts: [authoredAlert(key, ~options={severity: Info, durationMs: 6000.0})]}
  }
}

let rules = [
  cast("electrowave", One("8E13"), aoe()),
  bindAbility({
    id: "bionic-thrash",
    eventKind: StartsUsing,
    match: {abilityId: Many(["8E10", "8E11"]), source: boss},
    postRun: ({event, state}: castContext) => {
      let safe = event.abilityId == "8E10" ? "frontRight" : "frontLeft"
      let alert = state.sawDroids
        ? authoredAlert(
            "thrashWithDroids",
            ~options={durationMs: 8000.0, values: dict{"safe": safe}},
          )
        : authoredAlert("thrash." ++ safe, ~options={durationMs: 8000.0})
      {alerts: [alert]}
    },
  }),
  bindAbility({
    id: "initial-synchroshot",
    eventKind: StartsUsing,
    match: {abilityId: One("8E15"), source: "Origenics Sentry G9"},
    condition: ({state}: stateContext) => !state.sawDroids,
    updateState: ({state}: stateContext) => {...state, sawDroids: true},
    suppressMs: Fixed(2000.0),
    alert: authoredAlert("flickeringDroid", ~options=info),
  }),
  bindCastExtra({
    id: "flickering-turret",
    eventKind: StartsUsingExtra,
    match: {id: One("8E4A")},
    updateState: collectTurret,
  }),
  bindExecution({
    id: "laser-lash",
    eventKind: ActionExecution,
    match: {abilityId: One("8E4A"), source: boss},
    suppressMs: Fixed(2000.0),
    postRun: ({state}: stateContext) => {alerts: [laserLash(state)]},
  }),
  cast("surge", One("8E0F"), callout("knockbackIntoRealTurret", ~options={durationMs: 10000.0})),
  bindAbility({
    id: "surge-far-north",
    eventKind: StartsUsing,
    match: {abilityId: One("8E0F"), source: boss},
    task: {cancelOn: DungeonArena.cancelOnOpening},
    delayMs: Fixed(2500.0),
    postRun: recoverFarNorth,
  }),
  bindExecution({
    id: "surge-resolved",
    eventKind: ActionExecution,
    match: {abilityId: One("8E0F"), source: boss},
    updateState: ({state}: stateContext) => {
      ...state,
      turretSide: Null.null,
      flickering: OrigenicsState.emptyTurrets(),
    },
  }),
]
