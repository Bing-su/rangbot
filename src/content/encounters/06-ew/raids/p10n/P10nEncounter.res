open EncounterDefinition

type state = {silkspitOnSelf: bool, pendingMeltdown: Null.t<string>}
type meltdownContext = {state: state, event: ActionExecutions.fields}
type stateContext = {state: state}
type markerContext = {...targetContext, state: state}
type ray = {abilityId: string}
type rayContext = {event: ray}
type player = {role: unit => option<string>}
type world = {player: player}
type roleContext = {world: world}

let source = "Pandæmonium"
let cast = castFrom(source)
let initialState = () => {silkspitOnSelf: false, pendingMeltdown: Null.null}

let announceStep = ({world: {player}}: roleContext): decision<state> => {
  let alert = switch player.role() {
  | Some("tank") => authoredAlert("soakTower")
  | Some(_) => authoredAlert("avoidTowers", ~options=info)
  | None => authoredAlert("watchTowers", ~options=info)
  }
  {alerts: [alert]}
}

let meltdown: executionMatch = {abilityId: One("87A2"), source}

let silkspit: markerMatch = {markerId: One("01CE")}

let encounter = define({
  id: "ew-raid-p10n",
  zoneId: Zone("47D"),
  initialState,
  triggers: [
    bindMarker({
      id: "silkspit-collect",
      eventKind: HeadMarker,
      match: silkspit,
      condition: (context: markerContext) => isTarget((context :> targetContext)),
      updateState: ({state}: markerContext) => {...state, silkspitOnSelf: true},
    }),
    bindMarker({
      id: "silkspit",
      eventKind: HeadMarker,
      match: silkspit,
      delayMs: Fixed(500.0),
      suppressMs: Fixed(500.0),
      postRun: ({state}: stateContext) => {
        let alert = state.silkspitOnSelf
          ? authoredAlert("silkspitSpread")
          : authoredAlert("avoidMarkedPlayers", ~options=info)
        {state: {...state, silkspitOnSelf: false}, alerts: [alert]}
      },
    }),
    cast(
      "pandaemoniac-pillars",
      One("825D"),
      callout("global.getTowers", ~options={...info, durationMs: 5000.0}),
    ),
    onCast(
      "imprisonment",
      {abilityId: One("8262"), source},
      callout("avoidJails", ~options=info),
      ~suppressMs=1000.0,
    ),
    onCast(
      "cannonspawn",
      {abilityId: One("8264"), source},
      callout("underJails", ~options=info),
      ~suppressMs=1000.0,
    ),
    cast("ultima", One("827B"), callout("global.bleedAoe", ~options=info)),
    bindExecution({
      id: "meltdown-assignment",
      eventKind: ActionExecution,
      match: meltdown,
      updateState: ({state, event}: meltdownContext) => {
        ...state,
        pendingMeltdown: Null.make(ActionExecutions.actionExecutionKey(event)),
      },
    }),
    bindAbility({
      id: "pandaemoniac-meltdown",
      eventKind: ActionEffect,
      match: {...asCastMatch(meltdown), targetIndex: 0},
      condition: ({state, event}: meltdownContext) =>
        state.pendingMeltdown->Null.toOption == Some(ActionExecutions.actionExecutionKey(event)),
      updateState: ({state}: meltdownContext) => {...state, pendingMeltdown: Null.null},
      response: stack(),
    }),
    cast("soul-grasp", One("8278"), sharedTankBuster()),
    bindAbility({
      id: "pandaemoniac-ray",
      eventKind: StartsUsing,
      match: {abilityId: Many(["8265", "8267"]), source},
      postRun: ({event}: rayContext) => {
        let key = event.abilityId == "8265" ? "getRightAndEast" : "getLeftAndWest"
        {alerts: [authoredAlert(key, ~options=info)]}
      },
    }),
    cast("touchdown", One("8268"), callout("sidePlatforms")),
    cast("harrowing-hell", One("826A"), bigAoe()),
    cast("harrowing-knockback", One("826F"), knockback()),
    bindAbility({
      id: "wicked-step",
      eventKind: StartsUsing,
      match: {abilityId: One("8272"), source},
      postRun: announceStep,
    }),
  ],
})
