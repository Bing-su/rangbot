open EncounterDefinition
module Fight = HoneyBLovelySavageState
type state = Fight.state
type context = Fight.context

let info = {severity: Info}
let beatFromAbility = abilityId =>
  switch abilityId {
  | "9C24" => 1
  | "9C25" => 2
  | _ => 3
  }
let beat = (state: state) => state.beat->Null.toOption->Option.getOr(0)

// Each numbered Beat occurs once per pull. Duplicates cannot establish a new execution.
let advancesBeat = ({event, state}: context) => beatFromAbility(event.abilityId) > beat(state)
let observeBeat = ({event, state}: context) => {
  ...state,
  beat: Null.make(beatFromAbility(event.abilityId)),
  oneHeartStart: false,
  spreadTargets: [],
}

let heartTarget = (context: context) =>
  [1, 2]->Array.includes(beat(context.state)) && Fight.personal(context)
let heartDelay = ({state}: context) => beat(state) == 1 ? 17000.0 : 0.0
let heartSuppression = ({state}: context) => beat(state) == 1 ? 120000.0 : 70000.0
let warnHeart = ({event, state}: context): decision<state> =>
  switch (beat(state), event.effectId) {
  | (1, _) => {alerts: [authoredAlert("heart.one", ~options=info)]}
  | (2, "F52") => {alerts: [authoredAlert("heart.zero", ~options=info)]}
  | (2, "F53") => {
      state: {...state, oneHeartStart: true},
      alerts: [authoredAlert("heart.oneStart", ~options=info)],
    }
  | _ => {}
  }

let collectTanks = ({event, state}: context) => {
  ...state,
  tankTargets: state.tankTargets->Array.concat([event.targetId]),
}
let warnTankLaser = ({state, world}: context): decision<state> => {
  let onYou = state.tankTargets->Array.some(id => world.player.matches(Some(id)))
  {
    state: {...state, tankTargets: []},
    alerts: [authoredAlert(onYou ? "global.tankCleaveOnYou" : "avoidCleave")],
  }
}

let collectSpread = ({event, state}: context) => {
  ...state,
  spreadTargets: state.spreadTargets->Array.concat([event.targetId]),
}
let warnSpread = ({state, world}: context): decision<state> => {
  let marked = state.spreadTargets->Array.some(id => world.player.matches(Some(id)))
  let alerts = if marked {
    [authoredAlert("avoidTowers")]
  } else if state.oneHeartStart {
    [authoredAlert("global.getTowers")]
  } else {
    []
  }
  {state: {...state, spreadTargets: [], oneHeartStart: false}, alerts}
}

let rules = [
  bindAbility({
    id: "beat-tracker",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9C24", "9C25", "9C26"])},
    condition: advancesBeat,
    updateState: observeBeat,
  }),
  bindAbility({
    id: "beat-recovery",
    eventKind: ActionEffect,
    match: {abilityId: Many(["9C24", "9C25", "9C26"])},
    condition: advancesBeat,
    updateState: observeBeat,
  }),
  bindEffect({
    id: "heart-debuff",
    eventKind: GainsEffect,
    match: {effectId: Many(["F52", "F53", "F54"])},
    condition: heartTarget,
    delayMs: Computed(heartDelay),
    suppressMs: Computed(heartSuppression),
    task: {cancelOn: {triggerId: Many(["beat-tracker", "beat-recovery"])}},
    postRun: warnHeart,
  }),
  bindMarker({
    id: "shared-buster",
    eventKind: HeadMarker,
    match: {markerId: One("0103")},
    response: sharedTankBuster(),
  }),
  bindMarker({
    id: "tank-laser-collect",
    eventKind: HeadMarker,
    match: {markerId: One("01D7")},
    updateState: collectTanks,
  }),
  bindMarker({
    id: "tank-laser",
    eventKind: HeadMarker,
    match: {markerId: One("01D7")},
    delayMs: Fixed(100.0),
    suppressMs: Fixed(5000.0),
    postRun: warnTankLaser,
  }),
  bindMarker({
    id: "spread-collect",
    eventKind: HeadMarker,
    match: {markerId: One("0203")},
    updateState: collectSpread,
  }),
  bindMarker({
    id: "spread-towers",
    eventKind: HeadMarker,
    match: {markerId: One("0203")},
    delayMs: Fixed(100.0),
    suppressMs: Fixed(1000.0),
    task: {cancelOn: {triggerId: Many(["beat-tracker", "beat-recovery"])}},
    postRun: warnSpread,
  }),
  bindMarker({
    id: "puddle",
    eventKind: HeadMarker,
    match: {markerId: One("00EA")},
    condition: Fight.personal,
    alert: authoredAlert("puddle"),
  }),
  bindMarker({
    id: "party-stacks",
    eventKind: HeadMarker,
    match: {markerId: One("0205")},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("stacks", ~options={severity: Info}),
  }),
]
