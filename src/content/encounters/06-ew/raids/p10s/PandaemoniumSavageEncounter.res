open EncounterDefinition
module Bonds = PandaemoniumSavageBonds
module Evidence = PositionEvidence
module Compass = CompassGeometry

type state = Bonds.state
type context = Bonds.context
type wingCapture = {actor: Null.t<Evidence.reference>}
type wingContext = {...Bonds.context, capture: wingCapture, query?: PositionQueryFields.outcome}
external evidenceWorld: Bonds.world => Evidence.world = "%identity"
@val @scope("Number") external parseInt: (string, int) => float = "parseInt"

let boss = Bonds.boss
let initialState = Bonds.initialState
let firstHeadmarker = Int.toFloat(0x01d3)
let webStackMarker = Int.toFloat(0x01ac)
let entanglingWebMarker = Int.toFloat(0x01ae)
let meltdownSpreadMarker = Int.toFloat(0x0017)
let wingEvidence: Evidence.options = {maxAgeMs: 1000.0}
let wingBudget: Evidence.timing = {maxAgeMs: 500.0, timeoutMs: 500.0}
let info = {severity: Info}
let alarm = {severity: Alarm}

let markerId = (state: state, raw) =>
  parseInt(raw, 16) -. state.markerOffset->Null.toOption->Option.getOr(0.0)

let unknownOffset = ({state}: context) => state.markerOffset->Null.toOption->Option.isNone
let rememberOffset = ({state, event}: context) => {
  ...state,
  markerOffset: Null.make(parseInt(event.markerId, 16) -. firstHeadmarker),
}
let soulGrasp = ({state, event}: context) => markerId(state, event.markerId) == firstHeadmarker
let personal = ({event, world}: context) => world.player.matches(event.targetId)
let personalWing = ({event, world}: wingContext) => world.player.matches(event.targetId)

let warnWickedStep = ({world}: context): decision<state> => {
  let alert = world.player.isRole("tank")
    ? authoredAlert("soakTower")
    : authoredAlert("avoidTowers", ~options=info)
  {alerts: [alert]}
}

let resetWings = ({state}: context) => {...state, wingAssignment: Null.null}
let rememberWing = ({state}: wingContext) => {...state, wingAssignment: Null.make(Bonds.Tethered)}
let captureActor = ({event, world}: wingContext): wingCapture => {
  actor: world.actor(Some(event.sourceId)).reference,
}
let requestActor = ({world, capture}: wingContext) =>
  Evidence.missingPositionRequest(evidenceWorld(world), [capture.actor], wingEvidence, wingBudget)

let warnWing = (context: wingContext): decision<state> => {
  let {world, capture} = context
  let key = switch Evidence.sample(
    evidenceWorld(world),
    capture.actor,
    wingEvidence,
    context.query,
  ) {
  | Some(position) if position.x < 100.0 => "pointTetherWest"
  | Some(position) if position.x > 100.0 => "pointTetherEast"
  | _ => "pointTetherAway"
  }
  {alerts: [authoredAlert(key, ~options=alarm)]}
}

let hasTether = ({state}: context) => state.wingAssignment->Null.toOption == Some(Bonds.Tethered)
let warnWeb = ({state, event}: context): decision<state> => {
  let marker = markerId(state, event.markerId)
  if marker == webStackMarker {
    {
      state: {...state, wingAssignment: Null.make(Bonds.Stack)},
      alerts: [authoredAlert("global.stackOnYou")],
    }
  } else if marker == entanglingWebMarker {
    {
      state: {...state, wingAssignment: Null.make(Bonds.Web)},
      alerts: [authoredAlert("overlapWebs")],
    }
  } else if marker == meltdownSpreadMarker {
    {
      state: {...state, meltdownSpread: true},
      alerts: [authoredAlert("global.spread", ~options=alarm)],
    }
  } else {
    {}
  }
}

let stackMarker = ({state, event}: context) => markerId(state, event.markerId) == webStackMarker
let warnStacks = ({state}: context): decision<state> => {
  let alerts =
    state.wingAssignment->Null.toOption->Option.isNone
      ? [authoredAlert("stack", ~options=info)]
      : []
  {alerts: alerts}
}

let warnMeltdown = ({state}: context): decision<state> => {
  let alerts = state.meltdownSpread ? [] : [authoredAlert("lineStack")]
  {state: {...state, meltdownSpread: false}, alerts}
}
let clearMeltdown = ({state}: context) => {...state, meltdownSpread: false}
let warnRay = ({event}: context): decision<state> => {
  alerts: [
    authoredAlert(event.abilityId == "8289" ? "getRightAndEast" : "getLeftAndWest", ~options=info),
  ],
}

let measuredJade = ({event}: context) => Compass.measured(event.y)->Option.isSome
let warnJade = ({event}: context): decision<state> =>
  switch Compass.measured(event.y) {
  | None => {}
  | Some(y) =>
    let onLines = Float.mod(Math.floor(y /. 2.0), 2.0) == 1.0
    {alerts: [authoredAlert(onLines ? "jadeLines" : "jadeBoxes", ~options=info)]}
  }

let rules =
  [
    bindMarkerObserver({
      id: "marker-offset",
      eventKind: HeadMarker,
      condition: unknownOffset,
      updateState: rememberOffset,
    }),
    bindMarkerObserver({
      id: "soul-grasp",
      eventKind: HeadMarker,
      condition: soulGrasp,
      response: sharedTankBuster(),
    }),
    onCast(
      "ultima",
      {abilityId: One("82A5"), source: boss},
      callout("global.bleedAoe", ~options={severity: Info}),
    ),
    onCast("pandaemons-holy", {abilityId: One("82A6"), source: boss}, callout("global.getOut")),
    onCast("circles", {abilityId: One("82A7"), source: boss}, callout("global.getIn")),
    bindAbility({
      id: "wicked-step",
      eventKind: StartsUsing,
      match: {abilityId: One("8299"), source: boss},
      postRun: warnWickedStep,
    }),
    bindAbility({
      id: "dividing-wings",
      eventKind: StartsUsing,
      match: {abilityId: One("8297"), source: boss},
      updateState: resetWings,
    }),
    bindPositionTether({
      id: "point-wing-tether",
      eventKind: Tether,
      match: {id: One("00F2"), source: boss},
      condition: personalWing,
      updateState: rememberWing,
      capture: captureActor,
      task: {policy: ReplacePending, cancelOn: {triggerId: One("dividing-wings")}},
      request: requestActor,
      postRun: warnWing,
    }),
    bindAbility({
      id: "break-wing-tether",
      eventKind: ActionEffect,
      match: {abilityId: One("827F"), source: boss},
      condition: hasTether,
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("breakTethers"),
    }),
    bindMarkerObserver({
      id: "personal-web",
      eventKind: HeadMarker,
      condition: personal,
      postRun: warnWeb,
    }),
    bindMarkerObserver({
      id: "wing-stacks",
      eventKind: HeadMarker,
      condition: stackMarker,
      delayMs: Fixed(500.0),
      suppressMs: Fixed(5000.0),
      task: {cancelOn: {triggerId: One("dividing-wings")}},
      postRun: warnStacks,
    }),
    onCast(
      "towers",
      {abilityId: Many(["8280", "87AF"]), source: boss},
      callout("global.getTowers"),
    ),
    onCast(
      "silkspit",
      {abilityId: One("827C"), source: boss},
      callout("spreadForWebs", ~options={severity: Info}),
    ),
    bindAbility({
      id: "meltdown-line-stack",
      eventKind: StartsUsing,
      match: {abilityId: One("829D"), source: boss},
      postRun: warnMeltdown,
    }),
    bindAbility({
      id: "meltdown-resolved",
      eventKind: ActionEffect,
      match: {abilityId: One("829E"), source: boss},
      updateState: clearMeltdown,
    }),
  ]
  ->Array.concat(Bonds.rules)
  ->Array.concat([
    bindAbility({
      id: "pandaemoniac-ray",
      eventKind: StartsUsing,
      match: {abilityId: Many(["8289", "828B"]), source: boss},
      postRun: warnRay,
    }),
    bindCombatant({
      id: "jade-passage",
      eventKind: AddedCombatant,
      match: {npcNameId: One("12356")},
      condition: measuredJade,
      suppressMs: Fixed(5000.0),
      postRun: warnJade,
    }),
  ])

let encounter = define({
  id: "ew-raid-p10s",
  zoneId: Zone("47E"),
  initialState,
  triggers: rules,
})
