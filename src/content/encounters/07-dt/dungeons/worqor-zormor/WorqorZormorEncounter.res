open EncounterDefinition
type state = WorqorState.state
type stateContext = {state: state}
type seal = {param1: string}
type sealContext = {state: state, event: seal}
type ability = {abilityId: string}
type abilityContext = {event: ability}
type tile = {location: string}
type tileContext = {event: tile, state: state}

let kahderyor = "Kahderyor"
let kahderyorCast = castFrom(kahderyor)
let gurfurlur = "Gurfurlur"
let gurfurlurCast = castFrom(gurfurlur)
let tileFlags = One("00020001")

let stackAfterWind = ({state}: stateContext): decision<state> => {
  let key = switch state.storm->Null.toOption {
  | None => "stackDonuts"
  | Some(true) => "stackDonutsInLines"
  | Some(false) => "stackDonutsInHole"
  }
  {alerts: [authoredAlert(key, ~options=info)]}
}

let spreadAfterEarth = ({state}: stateContext): decision<state> => {
  let key = switch state.storm->Null.toOption {
  | None => "global.spread"
  | Some(true) => "spreadAwayFromLines"
  | Some(false) => "spreadAwayFromPuddle"
  }
  {alerts: [authoredAlert(key, ~options=info)]}
}

let windKnockback = (id, delayMs, key) =>
  bindMapEffect({
    id,
    eventKind: MapEffect,
    match: {flags: tileFlags, location: One("1D")},
    delayMs: Fixed(delayMs),
    task: {cancelOn: DungeonArena.cancelOnOpening},
    alert: authoredAlert(key, ~options=info),
  })

let encounter = define({
  id: "dt-dungeon-worqor-zormor",
  zoneId: Zone("4A9"),
  initialState: WorqorState.initialState,
  triggers: [
    DungeonArena.opening(Many(["1188", "118D", "118E"]), WorqorState.initialState),
    bindSystemLog({
      id: "observe-arena-opening",
      eventKind: SystemLogMessage,
      match: {id: Many(["7DC", "7DD"]), param1: Many(["1188", "118D"])},
      updateState: ({event, state}: sealContext) =>
        event.param1 == "1188"
          ? {...state, fluffleCount: Null.make(state.fluffleCount->Null.getOr(0))}
          : {...state, storm: Null.make(state.storm->Null.getOr(false))},
    }),
    ...ColdFeat.rules,
    kahderyorCast("wind-unbound", One("8DBA"), aoe()),
    bindAbility({
      id: "crystalline-storm",
      eventKind: StartsUsing,
      match: {abilityId: One("8DBE"), source: kahderyor},
      updateState: ({state}: stateContext) => {...state, storm: Null.make(true)},
    }),
    bindAbility({
      id: "wind-shot",
      eventKind: StartsUsing,
      match: {abilityId: One("8DBC"), source: kahderyor},
      postRun: stackAfterWind,
    }),
    bindAbility({
      id: "earthen-shot",
      eventKind: StartsUsing,
      match: {abilityId: One("8DBB"), source: kahderyor},
      postRun: spreadAfterEarth,
    }),
    bindAbility({
      id: "eye-of-the-fierce",
      eventKind: StartsUsing,
      match: {abilityId: Many(["8DC5", "8DC6"]), source: kahderyor},
      postRun: ({event}: abilityContext) => {
        alerts: [authoredAlert(event.abilityId == "8DC5" ? "outAndLookAway" : "inAndLookAway")],
      },
    }),
    kahderyorCast(
      "seed-crystals",
      One("8DC3"),
      callout("spreadThenBreakCrystals", ~options={...info, durationMs: 7000.0}),
    ),
    gurfurlurCast("heaving-haymaker", One("8DAD"), aoe()),
    gurfurlurCast("enduring-glory", One("8DE0"), bigAoe()),
    gurfurlurCast(
      "sledgehammer",
      One("8DD9"),
      callout("stackThree", ~options={...info, durationMs: 6000.0}),
    ),
    bindExecution({
      id: "arcane-stomp",
      eventKind: ActionExecution,
      match: {abilityId: One("8DDF"), source: gurfurlur},
      updateState: ({state}: stateContext) => {...state, pastFirstTiles: true},
      alert: authoredAlert("absorbOrbs", ~options={...info, durationMs: 20000.0}),
    }),
    bindExecution({
      id: "first-tiles-ended",
      eventKind: ActionExecution,
      match: {abilityId: One("8DDB"), source: gurfurlur},
      updateState: ({state}: stateContext) => {...state, pastFirstTiles: true},
    }),
    bindMapEffect({
      id: "first-water",
      eventKind: MapEffect,
      match: {flags: tileFlags, location: One("1B")},
      condition: ({state}: stateContext) => !state.seenWater && !state.pastFirstTiles,
      updateState: ({state}: stateContext) => {...state, seenWater: true},
      delayMs: Fixed(2000.0),
      task: {cancelOn: DungeonArena.cancelOnOpening},
      alert: authoredAlert("knockbackFromWest", ~options={durationMs: 7000.0}),
    }),
    bindMapEffect({
      id: "first-fire",
      eventKind: MapEffect,
      match: {flags: tileFlags, location: One("1A")},
      condition: ({state}: stateContext) => !state.seenFire && !state.pastFirstTiles,
      updateState: ({state}: stateContext) => {...state, seenFire: true},
      delayMs: Fixed(2000.0),
      task: {cancelOn: DungeonArena.cancelOnOpening},
      alert: authoredAlert("towardFireThenSpread", ~options={durationMs: 9000.0}),
    }),
    bindMapEffect({
      id: "fire-water-combo",
      eventKind: MapEffect,
      match: {flags: tileFlags, location: Many(["19", "1A"])},
      condition: ({event, state}: tileContext) => event.location == "19" || state.pastFirstTiles,
      postRun: ({event, state}: tileContext) => {
        let key = event.location == "19" ? "fireKnockbackFromEast" : "fireKnockbackFromWest"
        {
          state: {...state, pastFirstTiles: true},
          alerts: [authoredAlert(key, ~options={durationMs: 9000.0})],
        }
      },
    }),
    windKnockback("first-wind-knockback", 4000.0, "knockbackAndAoe"),
    windKnockback("second-wind-knockback", 20400.0, "knockbackAndTornadoes"),
  ],
})
