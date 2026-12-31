open EncounterDefinition
module Fight = R11sState
type state = Fight.state
type context = Fight.context
let settings = R11sSettings.settings
let initialState = Fight.initialState
let weaponTriggers = R11sWeapons.rules
let arenaSplitTriggers = R11sArena.rules

let phaseOrder: array<Fight.phase> = [One, ArenaSplit, Avalanche, Ecliptic]
let phaseActions = matchAbility([
  ("B43F", Fight.ArenaSplit),
  ("B448", Fight.Avalanche),
  ("B452", Fight.Ecliptic),
])
let observePhase = ({event, state}: context) =>
  switch phaseActions.get(event.abilityId) {
  | Some(phase) if phaseOrder->Array.indexOf(phase) > phaseOrder->Array.indexOf(state.phase) => {
      ...state,
      phase,
      tethers: [],
    }
  | _ => state
  }
let phaseTracker = observeCastAndExecution({
  id: "phase-tracker",
  source: "The Tyrant",
  castAbilityId: Many(phaseActions.keys),
  updateState: observePhase,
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
type domination = {vertical: int, horizontal: int, safe: array<string>}
type explosion = {x: float, y: float, heading: float}

let danceSafeSpots = (
  {event, localState}: Mechanic.context<domination, explosion>,
): Mechanic.decision<domination> => {
  let heading = Fight.direction8(CompassGeometry.headingBearingRadians(event.heading))
  if heading->String.length != 1 || localState.safe->Array.length == 0 {
    {}
  } else {
    let vertical = heading == "N" || heading == "S"
    let danger = dominationDanger(vertical, event.x, event.y)
    let safe = localState.safe->Array.filter(direction => Some(direction) != danger)
    let domination: domination = {
      vertical: localState.vertical + (vertical ? 1 : 0),
      horizontal: localState.horizontal + (vertical ? 0 : 1),
      safe,
    }
    switch safe {
    | [direction] =>
      let next = {...domination, safe: []}
      let key = if domination.vertical == 1 {
        Some("danceNorthSouth")
      } else if domination.horizontal == 1 {
        Some("danceEastWest")
      } else {
        None
      }
      switch key {
      | None => {localState: next, diagnostic: InsufficientEvidence}
      | Some(key) => {
          localState: next,
          alerts: [authoredAlert(key, ~options={...info, values: dict{"direction": direction}})],
        }
      }
    | _ => {localState: domination}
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

let heartbreaker = ({state, world}: context): decision<state> => {
  let stack = (count): decision<state> => {
    let values = dict{"count": Numeric(Int.toFloat(count))}
    {
      state: {...state, heartbreaker: Fight.Stack(count)},
      alerts: [authoredAlert("heartbreaker", ~options=info)->withValues(values)],
    }
  }
  // A late Ecliptic signal cannot recover the number of towers already missed.
  switch state.heartbreaker {
  | Unseen if state.phase == Ecliptic || Option.isSome(world.combatStart()) => stack(5)
  | Unseen | Unknown =>
    announce("heartbreakerUnknown", ~options=info, ~state={...state, heartbreaker: Unknown})
  | Stack(count) if count < 7 => stack(count + 1)
  | Stack(_) => {}
  }
}

let rules =
  [phaseTracker]
  ->Array.concat(weaponTriggers)
  ->Array.concat(arenaSplitTriggers)
  ->Array.concat([
    onCast("crown-of-arcadia", {abilityId: One("B406"), source: "The Tyrant"}, bigAoe()),
    onCast("raw-steel-axe", {abilityId: One("B422")}, callout("rawSteelAxe", ~options=info)),
    onCast("raw-steel-scythe", {abilityId: One("B423")}, callout("rawSteelScythe", ~options=info)),
    onCast(
      "void-stardust",
      {abilityId: One("B412"), source: "The Tyrant"},
      callout("baitPuddles", ~options=info),
    ),
    bindMarker({
      id: "comet-spread-collect",
      eventKind: HeadMarker,
      match: {markerId: One("008B")},
      suppressMs: Fixed(1000.0),
      updateState: cometSpreadCollect_updateState,
    }),
    onHeadMarker("comet-spread", One("008B"), spread(), ~condition=cometSpread_condition),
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
    onCast(
      "dance-of-domination",
      {abilityId: One("B7BB"), source: "The Tyrant"},
      callout("danceAoe", ~options={severity: Info, durationMs: 5000.0}),
      ~delayMs=Fixed(3700.0),
    ),
    Mechanic.make(
      ~id="dance-safe-spots",
      ~initial=() => {vertical: 0, horizontal: 0, safe: ["N", "E", "S", "W"]},
      [Mechanic.castExtra({match: {id: One("B7BC")}, postRun: danceSafeSpots})],
    ),
    onCast(
      "charybdistopia",
      {abilityId: One("B425"), source: "The Tyrant"},
      callout("hpTo1", ~options=info),
    ),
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
    onCast(
      "great-wall-of-fire",
      {abilityId: One("B42B"), source: "The Tyrant"},
      callout("sharedTankbuster", ~options=info),
    ),
    onCast("fire-and-fury", {abilityId: One("B42F"), source: "The Tyrant"}, callout("goSides")),
    bindMarker({
      id: "meteor",
      eventKind: HeadMarker,
      match: {markerId: One("00F4")},
      condition: meteor_condition,
      updateState: meteor_updateState,
      alert: authoredAlert("meteorOnYou", ~options=alarm),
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
    onCast(
      "triple-tyrannhilation",
      {abilityId: One("B43C"), source: "The Tyrant"},
      callout("losMeteors"),
    ),
    onCast(
      "flatliner",
      {abilityId: One("B43F"), source: "The Tyrant"},
      callout("flatliner", ~options=info),
    ),
    onHeadMarker("massive-meteor", One("0131"), callout("stackFive"), ~suppressMs=1000.0),
    onCast(
      "avalanche-west",
      {abilityId: Many(["B44E", "B450"]), source: "The Tyrant"},
      callout("towerWest", ~options=info),
    ),
    onCast(
      "avalanche-east",
      {abilityId: Many(["B44A", "B44C"]), source: "The Tyrant"},
      callout("towerEast", ~options=info),
    ),
    onCast(
      "avalanche-north",
      {abilityId: Many(["B44B", "B451"]), source: "The Tyrant"},
      callout("global.dirN", ~options=info),
      ~delayMs=beforeCastEnds(6000.0),
    ),
    onCast(
      "avalanche-south",
      {abilityId: Many(["B44D", "B44F"]), source: "The Tyrant"},
      callout("global.dirS", ~options=info),
      ~delayMs=beforeCastEnds(6000.0),
    ),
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
    onCast(
      "cosmic-kiss-towers",
      {abilityId: One("B456"), source: "The Tyrant"},
      callout("global.getTowers", ~options=info),
      ~condition=cosmicKissTowers_condition,
      ~suppressMs=1000.0,
    ),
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
      postRun: heartbreaker,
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
