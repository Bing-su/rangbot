open EncounterDefinition

type state = {silkspitOnSelf: bool}
type stateContext = {state: state}
type ray = {abilityId: string}
type rayContext = {event: ray}
type player = {role: unit => option<string>}
type world = {player: player}
type roleContext = {world: world}

let source = "Pandæmonium"
let cast = castFrom(source)
let initialState = () => {silkspitOnSelf: false}
let info = {severity: Info}

let announceStep = ({world: {player}}: roleContext): decision<state> => {
  let alert = switch player.role() {
  | Some("tank") => authoredAlert("soakTower")
  | Some(_) => authoredAlert("avoidTowers", ~options=info)
  | None => authoredAlert("watchTowers", ~options=info)
  }
  {alerts: [alert]}
}

let encounter = define({
  id: "ew-raid-p10n",
  zoneId: Zone("47D"),
  initialState,
  triggers: [
    bindMarker({
      id: "silkspit-collect",
      eventKind: HeadMarker,
      match: {markerId: One("01CE")},
      condition: isTarget,
      updateState: _ => {silkspitOnSelf: true},
    }),
    bindMarker({
      id: "silkspit",
      eventKind: HeadMarker,
      match: {markerId: One("01CE")},
      delayMs: Fixed(500.0),
      suppressMs: Fixed(500.0),
      postRun: ({state}: stateContext) => {
        let alert = state.silkspitOnSelf
          ? authoredAlert("silkspitSpread")
          : authoredAlert("avoidMarkedPlayers", ~options=info)
        {state: initialState(), alerts: [alert]}
      },
    }),
    cast(
      "pandaemoniac-pillars",
      One("825D"),
      callout("global.getTowers", ~options={...info, durationMs: 5000.0}),
    ),
    bindAbility({
      id: "imprisonment",
      eventKind: StartsUsing,
      match: {abilityId: One("8262"), source},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("avoidJails", ~options=info),
    }),
    bindAbility({
      id: "cannonspawn",
      eventKind: StartsUsing,
      match: {abilityId: One("8264"), source},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("underJails", ~options=info),
    }),
    cast("ultima", One("827B"), callout("global.bleedAoe", ~options=info)),
    bindAbility({
      id: "pandaemoniac-meltdown",
      eventKind: ActionEffect,
      match: {abilityId: One("87A2"), source, targetIndex: 0},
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
