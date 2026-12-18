open EncounterDefinition
module Fight = R2sState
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
  spreadTargets: TargetWindow.closed,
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

let warnTankLaser = ({state, world}: context): decision<state> => {
  let next = {...state, tankTargets: TargetWindow.closed}
  switch TargetWindow.marked(state.tankTargets, world.player.id) {
  | None => {state: next, diagnostic: InsufficientEvidence}
  | Some(onYou) => {
      state: next,
      alerts: [authoredAlert(onYou ? "global.tankCleaveOnYou" : "avoidCleave")],
    }
  }
}

let warnSpread = ({state, world}: context): decision<state> => {
  let next = {...state, spreadTargets: TargetWindow.closed, oneHeartStart: false}
  switch TargetWindow.marked(state.spreadTargets, world.player.id) {
  | None => {state: next, diagnostic: InsufficientEvidence}
  | Some(true) => {state: next, alerts: [authoredAlert("avoidTowers")]}
  | Some(false) if state.oneHeartStart => {state: next, alerts: [authoredAlert("global.getTowers")]}
  | Some(false) => {state: next}
  }
}

let rules = [
  bindAbility({
    id: "beat-tracker",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9C24", "9C25", "9C26"])},
    condition: advancesBeat,
    updateState: observeBeat,
  }),
  bindExecution({
    id: "beat-recovery",
    eventKind: ActionExecution,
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
  onHeadMarker("shared-buster", One("0103"), sharedTankBuster()),
  bindMarker({
    id: "tank-laser",
    eventKind: HeadMarker,
    match: {markerId: One("01D7")},
    updateState: ({state}: context) => {...state, tankTargets: TargetWindow.start()},
    delayMs: Fixed(100.0),
    suppressMs: Fixed(5000.0),
    postRun: warnTankLaser,
  }),
  bindMarker({
    id: "tank-laser-collect",
    eventKind: HeadMarker,
    match: {markerId: One("01D7")},
    updateState: ({state, event}: context) => {
      ...state,
      tankTargets: TargetWindow.collect(state.tankTargets, event.targetId),
    },
  }),
  bindMarker({
    id: "spread-towers",
    eventKind: HeadMarker,
    match: {markerId: One("0203")},
    updateState: ({state}: context) => {...state, spreadTargets: TargetWindow.start()},
    delayMs: Fixed(100.0),
    suppressMs: Fixed(1000.0),
    task: {cancelOn: {triggerId: Many(["beat-tracker", "beat-recovery"])}},
    postRun: warnSpread,
  }),
  bindMarker({
    id: "spread-collect",
    eventKind: HeadMarker,
    match: {markerId: One("0203")},
    updateState: ({state, event}: context) => {
      ...state,
      spreadTargets: TargetWindow.collect(state.spreadTargets, event.targetId),
    },
  }),
  onHeadMarker("puddle", One("00EA"), callout("puddle"), ~condition=Fight.personal),
  onHeadMarker(
    "party-stacks",
    One("0205"),
    callout("stacks", ~options={severity: Info}),
    ~suppressMs=1000.0,
  ),
]
