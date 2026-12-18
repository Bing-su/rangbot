open EncounterDefinition
module Cut = KokytosSavageLimitCut
type state = Cut.state
type context = Cut.context
type combination = {facing: Cut.facing, message: string}
let boss = Cut.boss
let initialState = Cut.initialState

let partnersCasts = ["8154", "8184"]
let combinationCasts = matchAbility([
  ("8167", {facing: Cut.Front, message: "outThenBack"}),
  ("8168", {facing: Cut.Front, message: "inThenBack"}),
  ("8169", {facing: Cut.Rear, message: "outThenFront"}),
  ("816A", {facing: Cut.Rear, message: "inThenFront"}),
])
let info = {severity: Info}

let unknownOffset = ({state}: context) => state.offset->Null.toOption->Option.isNone
let rememberOffset = ({state, event}: context) => {
  ...state,
  offset: Null.make(Cut.parseInt(event.markerId, 16) -. Cut.firstMarker),
}

let dualityMarker = (context: context) =>
  Cut.personal(context) &&
  Cut.markerNumber(context.state, context.event.markerId) == Cut.firstMarker
let rememberBuster = ({state}: context) => {...state, busterOnYou: true}

let warnDuality = ({state, world}: context): decision<state> => {
  let player = world.player
  let alert = if !state.busterOnYou {
    authoredAlert("tankBusters", ~options=info)
  } else if player.isRole("tank") || player.isJob("BLU") {
    authoredAlert("global.tankSwap")
  } else {
    authoredAlert("global.tankBusterOnYou", ~options={severity: Alarm})
  }
  {state: {...state, busterOnYou: false}, alerts: [alert]}
}

let warnDualspell = ({state, event}: context): decision<state> => {
  let partners = partnersCasts->Array.includes(event.abilityId)
  let dualspell = partners ? Cut.Partners : Cut.Protean
  let key = partners ? "partnersDonut" : "proteanDonut"
  {
    state: {...state, dualspell: Null.make(dualspell)},
    alerts: [authoredAlert(key, ~options={severity: Info, durationMs: 5000.0})],
  }
}

let warnSymbol = ({state, event}: context): decision<state> => {
  let ice = event.abilityId == "8123"
  let key = switch state.dualspell->Null.toOption {
  | Some(Cut.Partners) if event.abilityId != "815C" => ice ? "inPartners" : "outPartners"
  | Some(Cut.Protean) if event.abilityId != "8122" => ice ? "inProtean" : "outProtean"
  | _ => ice ? "global.getIn" : "global.getOut"
  }
  {state: {...state, dualspell: Null.null}, alerts: [authoredAlert(key)]}
}

let warnCombination = ({state, event}: context): decision<state> =>
  switch combinationCasts.get(event.abilityId) {
  | Some(move) => {
      state: {...state, combination: Null.make(move.facing)},
      alerts: [authoredAlert(move.message)],
    }
  | None => {}
  }

let warnRoundhouse = ({state, event}: context): decision<state> => {
  let out = event.abilityId == "8239"
  let key = switch state.combination->Null.toOption {
  | Some(Cut.Front) => out ? "outAndBack" : "inAndBack"
  | Some(Cut.Rear) => out ? "outAndFront" : "inAndFront"
  | None => out ? "global.getOut" : "global.getIn"
  }
  {state: {...state, combination: Null.null}, alerts: [authoredAlert(key)]}
}

let rules = [
  bindMarkerObserver({
    id: "marker-offset",
    eventKind: HeadMarker,
    condition: unknownOffset,
    updateState: rememberOffset,
  }),
  bindMarkerObserver({
    id: "duality-marker",
    eventKind: HeadMarker,
    condition: dualityMarker,
    updateState: rememberBuster,
  }),
  bindAbility({
    id: "duality-of-death",
    eventKind: StartsUsing,
    match: {abilityId: One("8151"), source: boss},
    postRun: warnDuality,
  }),
  onCast("raidwide", {abilityId: Many(["814C", "8186"]), source: boss}, aoe()),
  bindAbility({
    id: "soul-surge",
    eventKind: ActionEffect,
    match: {abilityId: Many(["8118", "8119", "817B", "811A"]), source: boss},
    response: aoe(),
  }),
  bindAbility({
    id: "dualspell",
    eventKind: StartsUsing,
    match: {abilityId: Many(partnersCasts->Array.concat(["8155", "8185"])), source: boss},
    postRun: warnDualspell,
  }),
  bindExecution({
    id: "dualspell-symbol",
    eventKind: ActionExecution,
    match: {abilityId: Many(["8122", "8123", "815C"]), source: boss},
    postRun: warnSymbol,
  }),
  onCast(
    "ascendant-fist",
    {abilityId: One("816F"), source: boss},
    tankBusterSwap(~options={swapWithoutTarget: true}, ()),
  ),
  onCast(
    "rockbreaker",
    {abilityId: One("815F"), source: boss},
    callout("knockbackIntoWall", ~options={severity: Info}),
  ),
  onCast("demolish", {abilityId: One("816D"), source: boss}, callout("global.healerGroups")),
  onCast("charybdis", {abilityId: One("8170"), source: boss}, callout("getMiddle")),
  bindAbility({
    id: "combination",
    eventKind: StartsUsing,
    match: {abilityId: Many(combinationCasts.keys), source: boss},
    postRun: warnCombination,
  }),
  bindAbility({
    id: "roundhouse",
    eventKind: ActionEffect,
    match: {abilityId: Many(["8238", "8239"]), source: boss},
    suppressMs: Fixed(15000.0),
    postRun: warnRoundhouse,
  }),
  onCast("front-firestrikes", {abilityId: One("878E"), source: boss}, callout("chargeStay")),
  onCast("rear-firestrikes", {abilityId: One("878F"), source: boss}, callout("chargeRunThrough")),
]->Array.concat(Cut.rules)

let encounter = define({
  id: "ew-raid-p9s",
  zoneId: Zone("47C"),
  initialState,
  triggers: rules,
})
