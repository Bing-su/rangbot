open EncounterDefinition
module Fight = TyrantSavageState
type state = Fight.state
type context = Fight.context
let settings = TyrantSavageSettings.settings
let initialState = Fight.initialState
let weaponTriggers = TyrantSavageWeapons.rules
let arenaSplitTriggers = TyrantSavageArena.rules
let info = {severity: Info}

let phaseOrder: array<Fight.phase> = [One, ArenaSplit, Avalanche, Ecliptic]
let phaseActions: Map.t<string, Fight.phase> = Map.fromArray([
  ("B43F", Fight.ArenaSplit),
  ("B448", Fight.Avalanche),
  ("B452", Fight.Ecliptic),
])
let observePhase = ({event, state}: context) =>
  switch phaseActions->Map.get(event.abilityId) {
  | Some(phase) if phaseOrder->Array.indexOf(phase) > phaseOrder->Array.indexOf(state.phase) => {
      ...state,
      phase,
      tethers: [],
      heartbreakerKnown: state.heartbreakerKnown ||
      (phase == Ecliptic && state.heartbreakerCount == 0),
    }
  | _ => state
  }
let phaseTracker_rule = CastActionGroup.bind({
  id: "phase-tracker",
  eventGroup: "phaseTransition",
  match: {abilityId: Many(["B43F", "B448", "B452"]), source: "The Tyrant"},
  events: {cast: {updateState: observePhase}, effect: {updateState: observePhase}},
})

let rememberStardust = (mechanic: Fight.stardust) =>
  ({state}: context) =>
    switch state.voidStardust->Null.toOption {
    | None => {...state, voidStardust: Null.make(mechanic)}
    | Some(_) => state
    }
let cometSpreadCollect_updateState = rememberStardust(Fight.Spread)
let crushingCometCollect_updateState = rememberStardust(Fight.Stack)
let localTarget = ({event, world}: context) => world.player.matches(event.targetId)
let cometSpread_condition = localTarget

let assaultEvolvedCount_condition = ({state}: context) =>
  Option.isSome(state.voidStardust->Null.toOption)
let assaultEvolvedCount_updateState = ({state}: context) => {
  ...state,
  assaultEvolvedCount: state.assaultEvolvedCount + 1,
}
let voidStardustEnd_condition = ({state}: context) => state.assaultEvolvedCount == 3
let voidStardustEnd_delayMs = ({event}: context) => event.castTimeMs
let voidStardustEnd_postRun = ({state}: context): decision<state> => {
  let key =
    state.voidStardust->Null.toOption == Some(Fight.Spread)
      ? "puddlesThenStack"
      : "puddlesThenSpread"
  {alerts: [authoredAlert(key, ~options=info)]}
}

let dominationDanger = (vertical, x, y) => {
  if vertical {
    x < 95.0 ? Some("W") : x > 105.0 ? Some("E") : None
  } else if y < 95.0 {
    Some("N")
  } else if y > 105.0 {
    Some("S")
  } else {
    None
  }
}
let danceSafeSpots_postRun = ({event, state}: context): decision<state> => {
  let heading = Fight.direction8(CompassGeometry.headingBearingRadians(event.heading))
  if heading->String.length != 1 || state.domination.safe->Array.length == 0 {
    {}
  } else {
    let vertical = heading == "N" || heading == "S"
    let danger = dominationDanger(vertical, event.x, event.y)
    let safe = state.domination.safe->Array.filter(direction => Some(direction) != danger)
    let domination: Fight.domination = {
      vertical: state.domination.vertical + (vertical ? 1 : 0),
      horizontal: state.domination.horizontal + (vertical ? 0 : 1),
      safe,
    }
    switch safe {
    | [direction] =>
      let next = {...state, domination: {...domination, safe: []}}
      let key = if domination.vertical == 1 {
        Some("danceNorthSouth")
      } else if domination.horizontal == 1 {
        Some("danceEastWest")
      } else {
        None
      }
      switch key {
      | None => {state: next, diagnostic: InsufficientEvidence}
      | Some(key) => {
          state: next,
          alerts: [authoredAlert(key, ~options={...info, values: dict{"direction": direction}})],
        }
      }
    | _ => {state: {...state, domination}}
    }
  }
}

let maelstromCount_updateState = ({state}: context) => {
  ...state,
  maelstromCount: state.maelstromCount + 1,
}
let maelstromCount_postRun = ({state}: context): decision<state> =>
  state.maelstromCount == 4 ? {alerts: [authoredAlert("baitGust", ~options=info)]} : {}
let meteor_condition = (context: context) => context.state.phase == One && localTarget(context)
let meteor_updateState = ({state}: context) => {...state, hasMeteor: true}
let meteorCleanup_updateState = ({state}: context) => {...state, hasMeteor: false}

let fireballCount_updateState = ({state}: context) => {
  ...state,
  fireballCount: state.fireballCount + 1,
}
let fearsomeFireball_condition = ({state}: context) => !state.hasMeteor
let fearsomeFireball_postRun = ({state, world}: context): decision<state> => {
  let job = world.player.job()
  if job.kind != "available" || Option.isNone(job.definition) {
    {diagnostic: InsufficientEvidence}
  } else {
    let tank = world.player.isRole("tank")
    let key = if state.fireballCount == 1 {
      tank ? "wildChargeFront" : "wildChargeBehindTank"
    } else if tank {
      "tetherBusters"
    } else {
      "wildChargeBehindMeteor"
    }
    {state: {...state, hasMeteor: false}, alerts: [authoredAlert(key)]}
  }
}

let avalancheDelay = ReactionTiming.beforeCastEnds(6000.0)
let avalancheNorth_delayMs = avalancheDelay
let avalancheSouth_delayMs = avalancheDelay

let atomicImpact_condition = localTarget
let atomicImpact_updateState = ({state}: context) => {...state, hasAtomic: true}
let mammothMeteor_postRun = ({event, state}: context): decision<state> => {
  if !state.hasAtomic {
    {alerts: [authoredAlert("mammothMiddle", ~options=info)]}
  } else if event.x == 100.0 || event.y == 100.0 {
    {diagnostic: InsufficientEvidence}
  } else {
    let opposite = event.x > 100.0 != (event.y > 100.0)
    let key = opposite ? "mammothNorthwestSoutheast" : "mammothNortheastSouthwest"
    {alerts: [authoredAlert(key, ~options=info)]}
  }
}
let cosmicKissTowers_condition = ({state}: context) => !state.hasAtomic

let fireballPosition = ({state, world}: context) => {
  if state.phase != Ecliptic || Option.isNone(world.player.id) {
    ""
  } else if Fight.hasTether(state, world.player) {
    "Behind"
  } // Four recorded targets establish that the local player has no tether.
  else if state.tethers->Array.length == 4 {
    "Front"
  } else {
    ""
  }
}
let twoWayFireball_postRun = (context: context): decision<state> => {
  let axis = context.context.options.twoWayFireballBaitDir
  {
    alerts: [
      authoredAlert("twoWay" ++ fireballPosition(context), ~options={values: dict{"axis": axis}}),
    ],
  }
}
let fourWayFireball_postRun = (context: context): decision<state> => {
  alerts: [authoredAlert("fourWay" ++ fireballPosition(context))],
}

let heartbreaker_updateState = ({state, world}: context) => {
  ...state,
  heartbreakerCount: state.heartbreakerCount + 1,
  heartbreakerKnown: state.heartbreakerKnown ||
  (state.heartbreakerCount == 0 && Option.isSome(world.combatStart())),
}
let heartbreaker_postRun = ({state}: context): decision<state> => {
  if !state.heartbreakerKnown {
    {alerts: [authoredAlert("heartbreakerUnknown", ~options=info)]}
  } else if state.heartbreakerCount > 3 {
    {}
  } else {
    let values = dict{"count": Numeric(Int.toFloat(state.heartbreakerCount + 4))}
    {alerts: [authoredAlert("heartbreaker", ~options=info)->withValues(values)]}
  }
}

let rules =
  [phaseTracker_rule]
  ->Array.concat(weaponTriggers)
  ->Array.concat(arenaSplitTriggers)
  ->Array.concat([
    onCast("crown-of-arcadia", {abilityId: One("B406"), source: "The Tyrant"}, bigAoe()),
    bindAbility({
      id: "raw-steel-axe",
      eventKind: StartsUsing,
      match: {abilityId: One("B422")},
      alert: authoredAlert("rawSteelAxe", ~options={severity: Info}),
    }),
    bindAbility({
      id: "raw-steel-scythe",
      eventKind: StartsUsing,
      match: {abilityId: One("B423")},
      alert: authoredAlert("rawSteelScythe", ~options={severity: Info}),
    }),
    bindAbility({
      id: "void-stardust",
      eventKind: StartsUsing,
      match: {abilityId: One("B412"), source: "The Tyrant"},
      alert: authoredAlert("baitPuddles", ~options={severity: Info}),
    }),
    bindMarker({
      id: "comet-spread-collect",
      eventKind: HeadMarker,
      match: {markerId: One("008B")},
      suppressMs: Fixed(1000.0),
      updateState: cometSpreadCollect_updateState,
    }),
    bindMarker({
      id: "comet-spread",
      eventKind: HeadMarker,
      match: {markerId: One("008B")},
      condition: cometSpread_condition,
      response: spread(),
    }),
    bindAbility({
      id: "crushing-comet-collect",
      eventKind: StartsUsing,
      match: {abilityId: One("B415"), source: "The Tyrant"},
      updateState: crushingCometCollect_updateState,
    }),
    onCast("crushing-comet", {abilityId: One("B415"), source: "The Tyrant"}, stack()),
    bindAbility({
      id: "assault-evolved-count",
      eventKind: StartsUsing,
      match: {abilityId: Many(["B418", "B419", "B41A"]), source: "The Tyrant"},
      condition: assaultEvolvedCount_condition,
      updateState: assaultEvolvedCount_updateState,
    }),
    bindAbility({
      id: "void-stardust-end",
      eventKind: StartsUsing,
      match: {abilityId: Many(["B418", "B419", "B41A"]), source: "The Tyrant"},
      condition: voidStardustEnd_condition,
      delayMs: Computed(voidStardustEnd_delayMs),
      suppressMs: Fixed(1000.0),
      postRun: voidStardustEnd_postRun,
    }),
    bindAbility({
      id: "dance-of-domination",
      eventKind: StartsUsing,
      match: {abilityId: One("B7BB"), source: "The Tyrant"},
      delayMs: Fixed(3700.0),
      alert: authoredAlert("danceAoe", ~options={severity: Info, durationMs: 5000.0}),
    }),
    bindCastExtra({
      id: "dance-safe-spots",
      eventKind: StartsUsingExtra,
      match: {id: One("B7BC")},
      postRun: danceSafeSpots_postRun,
    }),
    bindAbility({
      id: "charybdistopia",
      eventKind: StartsUsing,
      match: {abilityId: One("B425"), source: "The Tyrant"},
      alert: authoredAlert("hpTo1", ~options={severity: Info}),
    }),
    bindCombatantName({
      id: "maelstrom-count",
      eventKind: AddedCombatant,
      match: {name: "Maelstrom"},
      updateState: maelstromCount_updateState,
      postRun: maelstromCount_postRun,
    }),
    onCast(
      "one-and-only",
      {abilityId: One("B429"), source: "The Tyrant"},
      bigAoe(~options={durationMs: 6000.0}, ()),
    ),
    bindAbility({
      id: "great-wall-of-fire",
      eventKind: StartsUsing,
      match: {abilityId: One("B42B"), source: "The Tyrant"},
      alert: authoredAlert("sharedTankbuster", ~options={severity: Info}),
    }),
    bindAbility({
      id: "fire-and-fury",
      eventKind: StartsUsing,
      match: {abilityId: One("B42F"), source: "The Tyrant"},
      alert: authoredAlert("goSides"),
    }),
    bindMarker({
      id: "meteor",
      eventKind: HeadMarker,
      match: {markerId: One("00F4")},
      condition: meteor_condition,
      updateState: meteor_updateState,
      alert: authoredAlert("meteorOnYou", ~options={severity: Alarm}),
    }),
    bindMarker({
      id: "fireball-count",
      eventKind: HeadMarker,
      match: {markerId: One("020D")},
      updateState: fireballCount_updateState,
    }),
    bindMarker({
      id: "fearsome-fireball",
      eventKind: HeadMarker,
      match: {markerId: One("020D")},
      condition: fearsomeFireball_condition,
      delayMs: Fixed(100.0),
      postRun: fearsomeFireball_postRun,
    }),
    bindAbility({
      id: "meteor-cleanup",
      eventKind: ActionEffect,
      match: {abilityId: One("B435"), source: "Comet"},
      condition: localTarget,
      updateState: meteorCleanup_updateState,
    }),
    bindAbility({
      id: "triple-tyrannhilation",
      eventKind: StartsUsing,
      match: {abilityId: One("B43C"), source: "The Tyrant"},
      alert: authoredAlert("losMeteors"),
    }),
    bindAbility({
      id: "flatliner",
      eventKind: StartsUsing,
      match: {abilityId: One("B43F"), source: "The Tyrant"},
      alert: authoredAlert("flatliner", ~options={severity: Info}),
    }),
    bindMarker({
      id: "massive-meteor",
      eventKind: HeadMarker,
      match: {markerId: One("0131")},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("stackFive"),
    }),
    bindAbility({
      id: "avalanche-west",
      eventKind: StartsUsing,
      match: {abilityId: Many(["B44E", "B450"]), source: "The Tyrant"},
      alert: authoredAlert("towerWest", ~options={severity: Info}),
    }),
    bindAbility({
      id: "avalanche-east",
      eventKind: StartsUsing,
      match: {abilityId: Many(["B44A", "B44C"]), source: "The Tyrant"},
      alert: authoredAlert("towerEast", ~options={severity: Info}),
    }),
    bindAbility({
      id: "avalanche-north",
      eventKind: StartsUsing,
      match: {abilityId: Many(["B44B", "B451"]), source: "The Tyrant"},
      delayMs: Computed(avalancheNorth_delayMs),
      alert: authoredAlert("global.dirN", ~options={severity: Info}),
    }),
    bindAbility({
      id: "avalanche-south",
      eventKind: StartsUsing,
      match: {abilityId: Many(["B44D", "B44F"]), source: "The Tyrant"},
      delayMs: Computed(avalancheSouth_delayMs),
      alert: authoredAlert("global.dirS", ~options={severity: Info}),
    }),
    bindMarker({
      id: "atomic-impact",
      eventKind: HeadMarker,
      match: {markerId: One("001E")},
      condition: atomicImpact_condition,
      updateState: atomicImpact_updateState,
    }),
    bindCastExtra({
      id: "mammoth-meteor",
      eventKind: StartsUsingExtra,
      match: {id: One("B453")},
      delayMs: Fixed(100.0),
      suppressMs: Fixed(1000.0),
      postRun: mammothMeteor_postRun,
    }),
    bindAbility({
      id: "cosmic-kiss-towers",
      eventKind: StartsUsing,
      match: {abilityId: One("B456"), source: "The Tyrant"},
      condition: cosmicKissTowers_condition,
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("global.getTowers", ~options={severity: Info}),
    }),
    bindAbility({
      id: "two-way-fireball",
      eventKind: StartsUsing,
      match: {abilityId: One("B7BD"), source: "The Tyrant"},
      postRun: twoWayFireball_postRun,
    }),
    bindAbility({
      id: "four-way-fireball",
      eventKind: StartsUsing,
      match: {abilityId: One("B45A"), source: "The Tyrant"},
      postRun: fourWayFireball_postRun,
    }),
    bindAbility({
      id: "heartbreaker",
      eventKind: StartsUsing,
      match: {abilityId: One("B45D"), source: "The Tyrant"},
      updateState: heartbreaker_updateState,
      postRun: heartbreaker_postRun,
    }),
  ])

let encounter = define({
  id: "dt-raid-r11s",
  zoneId: Zone("52D"),
  settings,
  resetOn: [actorControlReset(One("4000000F"))],
  initialState,
  triggers: rules,
})
