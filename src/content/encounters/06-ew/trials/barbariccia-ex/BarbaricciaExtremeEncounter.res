open EncounterDefinition

type assignment = | @as("spread") Spread | @as("stack") Stack
type state = {
  hairAssignment: Null.t<assignment>,
  nextHairAssignment: Null.t<assignment>,
  breezeCount: int,
  flayOrUpbraidOnYou: bool,
  flareOnYou: bool,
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
let cast = castFrom(source)
let info = {severity: Info}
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
  flayOrUpbraidOnYou: false,
  flareOnYou: false,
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

let encounter = define({
  id: "ew-trial-barbariccia-ex",
  zoneId: Zone("430"),
  initialState,
  triggers: [
    bindTimelineCue({
      id: "knuckle-drum",
      on: {
        kind: TimelineCue,
        beforeMs: 5000.0,
        suppressMs: 15000.0,
        eventId: Many([
          "fight/main/knuckle-drum-2252",
          "fight/main/knuckle-drum-2933",
          "fight/main/knuckle-drum-4794",
          "fight/main/knuckle-drum-5792",
        ]),
      },
      alert: authoredAlert("global.bigAoe", ~options=info),
    }),
    bindTimelineCue({
      id: "blow-away-bait",
      on: {
        kind: TimelineCue,
        beforeMs: 10000.0,
        suppressMs: 15000.0,
        eventId: Many(["fight/main/blow-away-2348", "fight/main/blow-away-4890"]),
      },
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
    bindAbility({
      id: "hair-raid-move",
      eventKind: ActionEffect,
      match: {abilityId: Many(["757F", "757D"]), source},
      condition: ({state}: context) => state.hairAssignment == Null.make(Spread),
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("spreadOut"),
    }),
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
    bindAbility({
      id: "first-breeze",
      eventKind: ActionEffect,
      match: {abilityId: One("7413"), source},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("proteanSpread"),
    }),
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
    bindAbility({
      id: "brittle-boulder",
      eventKind: ActionEffect,
      match: {abilityId: One("7383"), source},
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("baitThenSpread", ~options={durationMs: 8000.0}),
    }),
    bindMarker({
      id: "boulder",
      eventKind: HeadMarker,
      match: {markerId: One("0173")},
      suppressMs: Fixed(2000.0),
      alert: authoredAlert("global.outSpread", ~options=info),
    }),
    bindTether({
      id: "brutal-rush-tether",
      eventKind: Tether,
      match: {id: One("0011")},
      condition: ({event, world}: tetherContext) => world.player.matches(event.sourceId),
      alert: authoredAlert("rushTether"),
    }),
    bindAbility({
      id: "brutal-rush-move",
      eventKind: ActionEffect,
      match: {abilityId: Many(["7583", "7584"]), source},
      condition: (context: personalCast) =>
        (context.state.puddleCount == 0 || context.state.puddleCount == 4) && personal(context),
      response: moveAway(),
    }),
    bindAbility({
      id: "hair-flay-upbraid",
      eventKind: StartsUsing,
      match: {abilityId: Many(["7413", "75A8"]), source},
      condition: personal,
      updateState: ({state}: personalCast) => {...state, flayOrUpbraidOnYou: true},
      postRun: ({event}: personalCast) => {
        alerts: [authoredAlert(event.abilityId == "7413" ? "global.spread" : "partnerStack")],
      },
    }),
    bindAbility({
      id: "upbraid-untargeted",
      eventKind: StartsUsing,
      match: {abilityId: One("75A8"), source},
      delayMs: Fixed(500.0),
      suppressMs: Fixed(2000.0),
      postRun: ({state}: context) => {
        state: {...state, flayOrUpbraidOnYou: false},
        alerts: state.flayOrUpbraidOnYou ? [] : [authoredAlert("partnerStackUnmarked")],
      },
    }),
    bindAbility({
      id: "bold-boulder",
      eventKind: StartsUsing,
      match: {abilityId: One("759B"), source},
      condition: personal,
      updateState: ({state}: personalCast) => {...state, flareOnYou: true},
      alert: authoredAlert("flareOnYou", ~options=info),
    }),
    bindAbility({
      id: "trample",
      eventKind: StartsUsing,
      match: {abilityId: One("759B"), source},
      delayMs: Fixed(500.0),
      suppressMs: Fixed(1000.0),
      postRun: ({state}: context) => {
        state: {...state, flareOnYou: false},
        alerts: state.flareOnYou ? [] : [authoredAlert("global.stackMarker", ~options=info)],
      },
    }),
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
    bindAbility({
      id: "impact",
      eventKind: StartsUsing,
      match: {abilityId: One("75A0"), source},
      delayMs: Computed(ReactionTiming.beforeCastEnds(5000.0)),
      response: knockback(),
    }),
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
