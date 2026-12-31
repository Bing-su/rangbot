open EncounterDefinition
module Fight = R2sState
type state = Fight.state
type context = Fight.context

let beats = matchAbility([("9C24", 1), ("9C25", 2), ("9C26", 3)])
let beat = (state: state) => state.beat->Null.toOption->Option.getOr(0)

// Each numbered Beat occurs once per pull. Duplicates cannot establish a new execution.
let advancesBeat = ({event, state}: context) => beats.require(event.abilityId) > beat(state)
let observeBeat = ({event, state}: context) => {
  ...state,
  beat: Null.make(beats.require(event.abilityId)),
  oneHeartStart: false,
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

let warnTankLaser = (_: state, marked): decision<state> =>
  switch marked {
  | None => {diagnostic: InsufficientEvidence}
  | Some(onYou) => announce(onYou ? "global.tankCleaveOnYou" : "avoidCleave")
  }

let warnSpread = (state: state, marked): decision<state> => {
  let next = {...state, oneHeartStart: false}
  let guidance: Observation.guidance = switch marked {
  | None => MissingEvidence
  | Some(true) => Observation.show("avoidTowers")
  | Some(false) if state.oneHeartStart => Observation.show("global.getTowers")
  | Some(false) => Silent
  }
  Observation.outcome(guidance, ~state=next)
}

let rules = [
  bindAbility({
    id: "beat-tracker",
    eventKind: StartsUsing,
    match: {abilityId: Many(beats.keys)},
    condition: advancesBeat,
    updateState: observeBeat,
  }),
  bindExecution({
    id: "beat-recovery",
    eventKind: ActionExecution,
    match: {abilityId: Many(beats.keys)},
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
  Observation.onTargets(
    "tank-laser",
    Markers({markerId: One("01D7")}),
    ~afterFirstMs=100.0,
    ~suppressMs=5000.0,
    warnTankLaser,
  ),
  Observation.onTargets(
    "spread-towers",
    Markers({markerId: One("0203")}),
    ~afterFirstMs=100.0,
    ~suppressMs=1000.0,
    ~cancelOn={triggerId: Many(["beat-tracker", "beat-recovery"])},
    warnSpread,
  ),
  onHeadMarker("puddle", One("00EA"), callout("puddle"), ~condition=Fight.personal),
  onHeadMarker("party-stacks", One("0205"), callout("stacks", ~options=info), ~suppressMs=1000.0),
]
