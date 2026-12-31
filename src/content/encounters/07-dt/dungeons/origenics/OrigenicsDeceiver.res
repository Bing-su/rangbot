open EncounterDefinition
type state = OrigenicsState.state
type stateContext = {state: state}
type turretContext = {event: CompassGeometry.point, state: state}

let boss = enemy("Deceiver")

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

// The newest distinct observation selects the side. A repeated row must not switch it.
let collectTurret = ({event: {x, y}, state}: turretContext) => {
  let turret: OrigenicsState.turret = {side: x < -172.0 ? "west" : "east", lane: turretLane(y)}
  if x == -172.0 || x == 0.0 || state.turrets->Array.some(previous => previous == turret) {
    state
  } else {
    {...state, turrets: [turret]->Array.concat(state.turrets)}
  }
}

let laserLash = (state: state): decision<state> => {
  let fallback = () => announce("flickeringTurrets")
  switch state.turrets->Array.get(0) {
  | None => fallback()
  | Some({side}) =>
    let lanes =
      state.turrets->Array.filter(turret => turret.side == side)->Array.map(turret => turret.lane)
    if lanes->Array.length != 2 {
      fallback()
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
      announce(message, ~options={values: dict{"side": side}})
    }
  }
}

let recoverFarNorth = ({state}: stateContext): decision<state> =>
  switch state.turrets->Array.filter(turret => turret.lane == "farNorth") {
  | [{side}] =>
    let key = side == "east" ? "northLaneKnockbackLeft" : "northLaneKnockbackRight"
    announce(key, ~options={...info, durationMs: 6000.0})
  | _ => {diagnostic: InsufficientEvidence}
  }

let thrash = (state: state, safe): decision<state> =>
  state.sawDroids
    ? announce("thrashWithDroids", ~options={durationMs: 8000.0, values: dict{"safe": safe}})
    : announce("thrash." ++ safe, ~options={durationMs: 8000.0})

let rules = [
  boss.cast("electrowave", ["8E13"], aoe()),
  boss.casts([("8E10", "frontRight"), ("8E11", "frontLeft")]).on("bionic-thrash", Decide(thrash)),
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
  boss.decideExecution("laser-lash", ["8E4A"], ({state}) => laserLash(state), ~suppressMs=2000.0),
  boss.cast("surge", ["8E0F"], callout("knockbackIntoRealTurret", ~options={durationMs: 10000.0})),
  boss.decideCast(
    "surge-far-north",
    ["8E0F"],
    recoverFarNorth,
    ~cancelOn=DungeonArena.cancelOnOpening,
    ~at=AfterStart(2500.0),
  ),
  bindExecution({
    id: "surge-resolved",
    eventKind: ActionExecution,
    match: {abilityId: One("8E0F"), source: boss.name},
    updateState: ({state}: stateContext) => {
      ...state,
      turrets: [],
    },
  }),
]
