open EncounterDefinition

type assignment = | @as("spread") Spread | @as("stack") Stack
type state = {
  hairAssignment: Null.t<assignment>,
  nextHairAssignment: Null.t<assignment>,
  breezeCount: int,
  blowAwayCount: int,
  puddleCount: int,
}
type context = {state: state}
type cast = {abilityId: string}
type castContext = {event: cast, state: state}
type player = {matches: string => bool}
type world = {player: player}
type tether = {sourceId: string}
type tetherContext = {event: tether, world: world}
type targetedCast = {abilityId: string, targetId: string}
type personalCast = {event: targetedCast, world: targetWorld, state: state}
type marker = {markerId: string, targetId: string}
type personalMarker = {event: marker, world: targetWorld}

let source = "Barbariccia"
let boldBoulderCast: castMatch = {abilityId: One("759B"), source}
let cast = castFrom(source)
let chains = matchMarkers([
  ("016F", "circle"),
  ("0170", "triangle"),
  ("0171", "square"),
  ("0172", "cross"),
])

let initialState = () => {
  hairAssignment: Null.null,
  nextHairAssignment: Null.null,
  breezeCount: 0,
  blowAwayCount: 0,
  puddleCount: 0,
}

let hairRaid = ({state, event}: castContext): decision<state> => {
  let wall = event.abilityId == "757C"
  let cue = switch (wall, state.nextHairAssignment->Null.toOption) {
  | (true, None) => authoredAlert("wall")
  | (false, None) => authoredAlert("global.getIn")
  | (true, Some(Stack)) => authoredAlert("wallThenStack", ~options={durationMs: 5000.0})
  | (true, Some(Spread)) => authoredAlert("wallThenSpread", ~options={durationMs: 5000.0})
  | (false, Some(Stack)) => authoredAlert("inThenStack", ~options={durationMs: 5000.0})
  | (false, Some(Spread)) => authoredAlert("inThenSpread", ~options={durationMs: 5000.0})
  }
  {alerts: [cue]}
}

let updateAssignment = (hairAssignment, next, cue, {state}: context): decision<state> => {
  let predicted = state.nextHairAssignment == Null.make(hairAssignment)
  {
    state: {
      ...state,
      hairAssignment: Null.make(hairAssignment),
      nextHairAssignment: predicted ? Null.null : Null.make(next),
    },
    alerts: predicted ? [] : [authoredAlert(cue, ~options=info)],
  }
}

let puddleNumber = ({state}: context): decision<state> => {
  let count = state.puddleCount + 1
  let baitMiddle = state.blowAwayCount == 2 && count == 4
  let alerts = if count <= 4 {
    let cue = baitMiddle
      ? silentAlert("puddleNumber", info)
      : authoredAlert("puddleNumber", ~options={...info, speechKey: "puddleNumber"})
    let cue = cue->withValues(dict{"count": Numeric(Int.toFloat(count))})
    baitMiddle ? [authoredAlert("baitMiddle"), cue] : [cue]
  } else {
    []
  }
  {state: {...state, puddleCount: count}, alerts}
}

let personal = ({event, world}: personalCast) =>
  isTarget({event: {targetId: event.targetId}, world})

type assignmentWindow = {personal: bool}
let unmarked = () => {personal: false}

// A personal cast can still arrive while the group warning is suppressed.
let assignmentPair = (
  ~id,
  ~personalMatch,
  ~groupId,
  ~groupMatch,
  ~suppressMs,
  personalAlert,
  groupAlert,
) =>
  Mechanic.make(
    ~id,
    ~initial=unmarked,
    [
      Mechanic.cast({
        id,
        match: personalMatch,
        condition: ({event, world}: Mechanic.context<assignmentWindow, targetedCast>) =>
          world.player.matches(Some(event.targetId)),
        postRun: ({event}) => {
          localState: {personal: true},
          alerts: [personalAlert(event.abilityId)],
        },
      }),
      Mechanic.cast({
        id: groupId,
        match: groupMatch,
        delayMs: Fixed(500.0),
        suppressMs,
        postRun: ({localState}) => {
          localState: unmarked(),
          alerts: localState.personal ? [] : [groupAlert],
        },
      }),
    ],
  )

let encounter = define({
  id: "ew-trial-barbariccia-ex",
  zoneId: Zone("430"),
  initialState,
  triggers: [
    bindTimelineCue({
      id: "knuckle-drum",
      beforeMs: 5000.0,
      suppressMs: 15000.0,
      eventId: Many([
        "fight/main/knuckle-drum-2252",
        "fight/main/knuckle-drum-2933",
        "fight/main/knuckle-drum-4794",
        "fight/main/knuckle-drum-5792",
      ]),
      alert: authoredAlert("global.bigAoe", ~options=info),
    }),
    bindTimelineCue({
      id: "blow-away-bait",
      beforeMs: 10000.0,
      suppressMs: 15000.0,
      eventId: Many(["fight/main/blow-away-2348", "fight/main/blow-away-4890"]),
      alert: authoredAlert("baitTogether", ~options={...info, durationMs: 5000.0}),
    }),
    bindAbility({
      id: "curling-iron",
      eventKind: StartsUsing,
      match: {abilityId: One("75B2"), source},
      suppressMs: Fixed(5000.0),
      updateState: ({state}: context) => {
        ...state,
        hairAssignment: Null.null,
        nextHairAssignment: Null.null,
      },
    }),
    cast("void-aero-iv", One("7570"), aoe()),
    cast("barbery-donut", One("7574"), callout("global.getIn")),
    cast("barbery-line", One("757A"), callout("outAndAway")),
    bindAbility({
      id: "hair-raid",
      eventKind: StartsUsing,
      match: {abilityId: Many(["757E", "757C"]), source},
      postRun: hairRaid,
    }),
    onActionExecution(
      "hair-raid-move",
      {abilityId: Many(["757F", "757D"]), source},
      callout("spreadOut"),
      ~condition=({state}: executionCheck<state, 'world>) =>
        state.hairAssignment == Null.make(Spread),
      ~suppressMs=5000.0,
    ),
    bindAbility({
      id: "hair-spray",
      eventKind: StartsUsing,
      match: {abilityId: One("75A6"), source},
      suppressMs: Fixed(1000.0),
      postRun: updateAssignment(Spread, Stack, "global.spread", _),
    }),
    bindAbility({
      id: "deadly-twist",
      eventKind: StartsUsing,
      match: {abilityId: One("75A7"), source},
      suppressMs: Fixed(2000.0),
      postRun: updateAssignment(Stack, Spread, "global.healerGroups", _),
    }),
    cast("void-aero-iii", One("7571"), tankBusterSwap(~options={swapWithoutTarget: true}, ())),
    onActionExecution(
      "first-breeze",
      {abilityId: One("7413"), source},
      callout("proteanSpread"),
      ~suppressMs=1000.0,
    ),
    bindAbility({
      id: "later-breeze",
      eventKind: StartsUsing,
      match: {abilityId: One("7580"), source},
      postRun: ({state}: context) => {
        state: {...state, breezeCount: state.breezeCount + 1},
        alerts: state.breezeCount == 0 ? [] : [authoredAlert("global.protean")],
      },
    }),
    cast("boulder-break", One("7383"), sharedTankBuster()),
    onActionExecution(
      "brittle-boulder",
      {abilityId: One("7383"), source},
      callout("baitThenSpread", ~options={durationMs: 8000.0}),
      ~suppressMs=5000.0,
    ),
    onHeadMarker(
      "boulder",
      One("0173"),
      callout("global.outSpread", ~options=info),
      ~suppressMs=2000.0,
    ),
    onTether("brutal-rush-tether", One("0011"), callout("rushTether"), ~condition=(
      {event, world}: tetherContext,
    ) => world.player.matches(event.sourceId)),
    onActionEffect(
      "brutal-rush-move",
      {abilityId: Many(["7583", "7584"]), source},
      moveAway(),
      ~condition=(context: personalCast) =>
        (context.state.puddleCount == 0 || context.state.puddleCount == 4) && personal(context),
    ),
    assignmentPair(
      ~id="hair-flay-upbraid",
      ~personalMatch={abilityId: Many(["7413", "75A8"]), source},
      ~groupId="upbraid-untargeted",
      ~groupMatch={abilityId: One("75A8"), source},
      ~suppressMs=2000.0,
      id => authoredAlert(id == "7413" ? "global.spread" : "partnerStack"),
      authoredAlert("partnerStackUnmarked"),
    ),
    assignmentPair(
      ~id="bold-boulder",
      ~personalMatch=boldBoulderCast,
      ~groupId="trample",
      ~groupMatch=boldBoulderCast,
      ~suppressMs=1000.0,
      _ => authoredAlert("flareOnYou", ~options=info),
      authoredAlert("global.stackMarker", ~options=info),
    ),
    bindExecution({
      id: "blow-away",
      eventKind: ActionExecution,
      match: {abilityId: One("7595"), source},
      updateState: ({state}: context) => {
        ...state,
        blowAwayCount: state.blowAwayCount + 1,
        puddleCount: 0,
      },
    }),
    bindAbility({
      id: "blow-away-puddle-count",
      eventKind: StartsUsing,
      match: {abilityId: One("7596"), source},
      suppressMs: Fixed(1000.0),
      postRun: puddleNumber,
    }),
    onCast(
      "impact",
      {abilityId: One("75A0"), source},
      knockback(),
      ~delayMs=beforeCastEnds(5000.0),
    ),
    bindMarker({
      id: "hair-chains",
      eventKind: HeadMarker,
      match: {markerId: Many(chains.keys)},
      condition: ({event, world}: personalMarker) =>
        isTarget({event: {targetId: event.targetId}, world}),
      postRun: ({event}: personalMarker) =>
        switch chains.get(event.markerId) {
        | None => {}
        | Some(marker) => {alerts: [authoredAlert(marker)]}
        },
    }),
  ],
})
