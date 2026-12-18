open EncounterDefinition

type crystal = | @as("spread") Spread | @as("groups") Groups | @as("stack") Stack
type state = {crystal: Null.t<crystal>, parhelion: bool, brightSpectrumOnYou: bool}
type context = {state: state}
type cast = {abilityId: string}
type castContext = {event: cast, state: state}
type effect = {count: string}
type holyContext = {event: effect, state: state}
type snapshot = {y: CompassGeometry.logCoordinate}
type lightCast = {sourceSnapshot: snapshot}
type player = {matches: string => bool, isRole: string => bool}
type world = {player: player}
type lightContext = {event: lightCast, world: world}
type personalContext = {event: targetEvent, world: targetWorld, state: state}
type spectrum = {event: targetEvent, world: world, state: state}

external crystalKey: crystal => string = "%identity"

let source = "Hydaelyn"
let cast = castFrom(source)
let crystals = matchAbility([
  ("659A", Groups),
  ("6ED5", Groups),
  ("659C", Spread),
  ("659D", Spread),
  ("659B", Stack),
  ("659E", Stack),
])
let equinoxRows = Many([
  "opening/pull/first-mantle/highest-holy/equinox-2258",
  "opening/third-crystallize/equinox-3256",
  "final/exodus/second-mantle/parhelion/equinox-17838",
  "final/exodus/second-mantle/parhelic-circle/equinox-20749",
  "final/lightwaves/equinox-23595",
])

let resolveCrystal = (
  state: state,
  move,
  ~plainDuration=3000.0,
  ~comboDuration=plainDuration,
  (),
): decision<state> => {
  let cue = switch state.crystal->Null.toOption {
  | None => authoredAlert("move." ++ move, ~options={durationMs: plainDuration})
  | Some(crystal) =>
    authoredAlert(
      "combo",
      ~options={
        durationMs: comboDuration,
        speechKey: "comboSpeech",
        values: dict{"move": move, "crystal": crystalKey(crystal)},
      },
    )
  }
  {state: {...state, crystal: Null.null}, alerts: [cue]}
}

// A timeline preview leaves the crystal available for the observed effect to consume.
let equinoxCues = [None, Some(Spread), Some(Groups), Some(Stack)]->Array.map(crystal => {
  let alert = switch crystal {
  | None => authoredAlert("move.intercards", ~options={durationMs: 3500.0})
  | Some(crystal) =>
    let key = crystalKey(crystal)
    authoredAlert(
      "equinox." ++ key,
      ~options={durationMs: 6500.0, speechKey: "equinoxSpeech." ++ key},
    )
  }
  let id = "equinox-" ++ crystal->Option.mapOr("plain", crystalKey)
  bindTimelineCue({
    id,
    on: {kind: TimelineCue, eventId: equinoxRows, beforeMs: 3500.0},
    condition: ({state}: timelineContext<state>) =>
      state->Option.mapOr(false, current => current.crystal == Null.fromOption(crystal)),
    alert,
  })
})

let observeCrystal = ({state, event}: castContext): decision<state> =>
  switch crystals.get(event.abilityId) {
  | None => {}
  | Some(crystal) => {
      state: {...state, crystal: Null.make(crystal)},
      alerts: [
        authoredAlert(
          "crystallize",
          ~options={
            severity: Info,
            values: dict{"crystal": crystalKey(crystal)},
          },
        ),
      ],
    }
  }

let lightPosition = (event: lightCast) => CompassGeometry.measured(Some(event.sourceSnapshot.y))

let crystalOfLight = ({event, world}: lightContext): decision<state> =>
  switch lightPosition(event) {
  | None => {}
  | Some(y) =>
    let tank = world.player.isRole("tank")
    let key = tank ? "moveEchoes" : "crystalsFirst"
    let side = tank == (y > 100.0) ? "N" : "S"
    {alerts: [authoredAlert(key, ~options={severity: Info, values: dict{"side": side}})]}
  }

let spectrum = ({state, event, world}: spectrum): decision<state> => {
  let stack =
    !state.brightSpectrumOnYou &&
    (world.player.matches(event.targetId) || world.player.isRole("tank"))
  {
    state: {...state, brightSpectrumOnYou: false},
    alerts: stack ? [authoredAlert("global.sharedTankBuster", ~options={severity: Info})] : [],
  }
}

let encounter = define({
  id: "ew-trial-hydaelyn-ex",
  zoneId: Zone("3E4"),
  initialState: () => {crystal: Null.null, parhelion: false, brightSpectrumOnYou: false},
  triggers: equinoxCues->Array.concat([
    cast("raidwide", Many(["65C1", "65C2", "65A5", "6B54"]), aoe()),
    bindAbility({
      id: "shining-saber",
      eventKind: StartsUsing,
      match: {abilityId: One("68C8"), source},
      postRun: ({state}: context) =>
        resolveCrystal(state, "stack", ~plainDuration=4000.0, ~comboDuration=7000.0, ()),
    }),
    bindAbility({
      id: "parhelion",
      eventKind: StartsUsing,
      match: {abilityId: One("65B0"), source},
      updateState: ({state}: context) => {...state, parhelion: true},
    }),
    bindExecution({
      id: "crystallize",
      eventKind: ActionExecution,
      match: {abilityId: Many(crystals.keys), source},
      postRun: observeCrystal,
    }),
    bindExecution({
      id: "parhelion-water",
      eventKind: ActionExecution,
      match: {abilityId: Many(["659A", "6ED5"]), source},
      condition: ({state}: context) => state.parhelion,
      delayMs: Fixed(5000.0),
      task: {policy: KeepPending},
      postRun: ({state}: context) => {
        state: {
          ...state,
          crystal: state.crystal == Null.make(Groups) ? Null.null : state.crystal,
          parhelion: false,
        },
        alerts: [authoredAlert("global.healerGroups")],
      },
    }),
    bindCountedEffect({
      id: "holy-marker",
      eventKind: GainsEffect,
      match: {effectId: One("8E1"), source, count: Many(["1B4", "1B5"])},
      delayMs: Fixed(2500.0),
      task: {policy: ReplacePending},
      postRun: ({state, event}: holyContext) =>
        resolveCrystal(
          state,
          event.count == "1B5" ? "getIn" : "getOut",
          ~plainDuration=3500.0,
          ~comboDuration=6500.0,
          (),
        ),
    }),
    bindAbility({
      id: "aureole",
      eventKind: StartsUsing,
      match: {abilityId: Many(["6C91", "6F11", "65C5", "6F13"]), source},
      postRun: ({state, event}: castContext) =>
        resolveCrystal(
          state,
          event.abilityId == "6C91" || event.abilityId == "6F11" ? "sides" : "frontBack",
          (),
        ),
    }),
    cast("mousas-scorn", One("65C0"), sharedTankBuster()),
    bindAbility({
      id: "crystal-of-light",
      eventKind: ActionEffect,
      match: {abilityId: One("65BE"), source: "Crystal of Light"},
      condition: ({event}: lightContext) => lightPosition(event)->Option.isSome,
      suppressMs: Fixed(60000.0),
      postRun: crystalOfLight,
    }),
    bindAbility({
      id: "exodus",
      eventKind: ActionEffect,
      match: {abilityId: One("6B55"), source},
      delayMs: Fixed(5000.0),
      task: {policy: KeepPending},
      response: aoe(),
    }),
    cast("heros-sundering", One("65BF"), tankCleave(~options={severity: Alert}, ())),
    cast(
      "infralateral-arc",
      One("6669"),
      callout("global.rolePositions", ~options={severity: Info, durationMs: 4000.0}),
    ),
    cast("heros-glory", One("65A8"), getBehind()),
    bindAbility({
      id: "parhelic-circle",
      eventKind: StartsUsing,
      match: {abilityId: One("65AC"), source},
      updateState: ({state}: context) => {...state, crystal: Null.null},
      alert: authoredAlert(
        "parhelicSpread",
        ~options={durationMs: 9000.0, speechKey: "parhelicSpreadSpeech"},
      ),
    }),
    cast("echoes", One("65B5"), callout("echoes", ~options={severity: Info})),
    bindAbility({
      id: "bright-spectrum",
      eventKind: StartsUsing,
      match: {abilityId: One("65B9"), source},
      condition: ({event, world}: personalContext) => isTarget({event, world}),
      updateState: ({state}: personalContext) => {...state, brightSpectrumOnYou: true},
      response: spread(),
    }),
    bindAbility({
      id: "dichroic-spectrum",
      eventKind: StartsUsing,
      match: {abilityId: One("65B8"), source},
      postRun: spectrum,
    }),
    bindAbility({
      id: "equinox-resolution",
      eventKind: ActionEffect,
      match: {abilityId: One("65C3"), source},
      updateState: ({state}: context) => {...state, crystal: Null.null},
    }),
  ]),
})
