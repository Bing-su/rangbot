open EncounterDefinition
module Spheres = ValigarmandaSpheres
type phase = | @as("start") Start | @as("storm") Storm | @as("ice") Ice
type state = {phase: phase, iceTalonOnYou: bool, occupiedLanes: Spheres.lanes<Spheres.lane>}
type stateContext = {state: state}
type talon = {state: state, event: targetEvent, world: targetWorld}
type ability = {abilityId: string}
type skyruinContext = {state: state, event: ability}
type sphere = {y: CompassGeometry.logCoordinate}
type sphereContext = {state: state, event: sphere}
type map = {flags: string}
type mapContext = {event: map}
type player = {isRole: string => bool}
type world = {player: player}
type towerContext = {world: world}

type skyruinMatch = {abilityId: abilities}
type skyruinHandler = {match: skyruinMatch, updateState: skyruinContext => state}
type skyruinEvents = {
  @as("StartsUsing") start: skyruinHandler,
  @as("ActionEffect") effect: skyruinHandler,
}
type skyruin = {id: string, eventGroup: string, match: sourceCastMatch, events: skyruinEvents}
external bindSkyruin: skyruin => trigger = "%identity"

let boss = "Valigarmanda"
let cast = castFrom(boss)
let sphere = "Arcane Sphere"
let initialState = () => {phase: Start, iceTalonOnYou: false, occupiedLanes: []}

let observeSkyruin = ({event, state}: skyruinContext) => {
  let phase = event.abilityId == "95C2" || event.abilityId == "8D43" ? Storm : Ice
  phase == state.phase ? state : {...state, phase, occupiedLanes: []}
}

let safeSphere = ({state}: stateContext): decision<state> =>
  if state.phase != Storm {
    {}
  } else {
    let key =
      Spheres.safeSphereLane(state.occupiedLanes)->Option.mapOr("dodgeSpheres", Spheres.laneKey)
    {state: {...state, occupiedLanes: []}, alerts: [authoredAlert(key)]}
  }

let tulidisaster = [5000.0, 13500.0, 21500.0]->Array.mapWithIndex((delayMs, index) =>
  bindAbility({
    id: "tulidisaster-" ++ Int.toString(index + 1),
    eventKind: StartsUsing,
    match: {abilityId: One("8D65"), source: boss},
    delayMs: Fixed(delayMs),
    response: bigAoe(),
  })
)

let encounter = define({
  id: "dt-trial-valigarmanda",
  zoneId: Zone("4AB"),
  initialState,
  triggers: [
    bindSkyruin({
      id: "skyruin-phase",
      eventGroup: "skyruin",
      match: {source: boss},
      events: {
        start: {match: {abilityId: Many(["95C2", "8D41"])}, updateState: observeSkyruin},
        effect: {match: {abilityId: Many(["8D43", "8D42"])}, updateState: observeSkyruin},
      },
    }),
    cast("strangling-coil", One("8D3F"), callout("donut", ~options={durationMs: 6500.0})),
    cast("slithering-strike", One("8D3D"), callout("outOfMelee", ~options={durationMs: 6500.0})),
    cast("susurrant-breath", One("8D3B"), callout("frontCorner", ~options={durationMs: 6500.0})),
    bindMarker({
      id: "ice-talon-marker",
      eventKind: HeadMarker,
      match: {markerId: One("0158")},
      condition: ({event, world}: talon) => isTarget({event, world}),
      updateState: ({state}: talon) => {...state, iceTalonOnYou: true},
    }),
    bindAbility({
      id: "ice-talon",
      eventKind: StartsUsing,
      match: {abilityId: One("8D58"), source: boss},
      delayMs: Fixed(200.0),
      postRun: ({state}: stateContext) => {
        let alert = state.iceTalonOnYou
          ? authoredAlert("global.tankBusterOnYou")
          : authoredAlert("tankBusters", ~options={severity: Info})
        {state: {...state, iceTalonOnYou: false}, alerts: [alert]}
      },
    }),
    bindAbility({
      id: "skyruin-warning",
      eventKind: StartsUsing,
      match: {abilityId: Many(["8D41", "95C2"]), source: boss},
      delayMs: Fixed(5000.0),
      response: aoe(),
    }),
    cast("disaster-zone", Many(["8D44", "8D46"]), aoe()),
    bindAbility({
      id: "ruinfall-tower",
      eventKind: StartsUsing,
      match: {abilityId: One("8D5B"), source: boss},
      postRun: ({world}: towerContext) => {
        let key = world.player.isRole("tank") ? "soakTower" : "avoidTower"
        {alerts: [authoredAlert(key, ~options={severity: Info})]}
      },
    }),
    bindAbility({
      id: "ruinfall-knockback",
      eventKind: StartsUsing,
      match: {abilityId: One("8D5D"), source: boss},
      delayMs: Fixed(3000.0),
      response: knockback(),
    }),
    cast("thunderous-breath", One("8D4F"), callout("elevatedTile", ~options={severity: Info})),
    cast(
      "blighted-bolt",
      One("8D4C"),
      callout("groundTile", ~options={severity: Info, durationMs: 7000.0}),
    ),
    bindCombatantName({
      id: "storm-sphere-collect",
      eventKind: AddedCombatant,
      match: {name: sphere},
      condition: ({state}: sphereContext) => state.phase == Storm,
      updateState: ({state, event}: sphereContext) => {
        let occupiedLanes = Spheres.collectSphereLane(state.occupiedLanes, event.y)
        occupiedLanes === state.occupiedLanes ? state : {...state, occupiedLanes}
      },
    }),
    bindCombatantName({
      id: "storm-sphere-safe",
      eventKind: AddedCombatant,
      match: {name: sphere},
      condition: ({state}: stateContext) => state.phase == Storm,
      delayMs: Fixed(1000.0),
      suppressMs: Fixed(2000.0),
      postRun: safeSphere,
    }),
    bindMapEffect({
      id: "northern-cross",
      eventKind: MapEffect,
      match: {flags: Many(["00020001", "00200010"]), location: One("02")},
      postRun: ({event}: mapContext) => {
        let key = event.flags == "00020001" ? "frontRight" : "backLeft"
        {alerts: [authoredAlert(key, ~options={durationMs: 8000.0})]}
      },
    }),
    bindMarker({
      id: "freezing-dust",
      eventKind: HeadMarker,
      match: {markerId: One("00E1")},
      condition: isTarget,
      alert: authoredAlert("moveAround", ~options={durationMs: 8000.0}),
    }),
    bindCombatantName({
      id: "chilling-cataclysm",
      eventKind: AddedCombatant,
      match: {name: sphere},
      condition: ({state}: stateContext) => state.phase == Ice,
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("dodgeStarLines"),
    }),
    cast("ruin-foretold", One("9691"), aoe()),
    onActionEffect(
      "calamitous-cry-stack",
      {abilityId: Many(["87A2", "6854"]), source: boss},
      stack(~options={severity: Info}, ()),
    ),
    ...tulidisaster,
    cast(
      "eruption",
      One("8D5E"),
      callout("eruption", ~options={severity: Info, durationMs: 12000.0}),
    ),
  ],
})
