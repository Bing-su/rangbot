open EncounterDefinition
module Data = HesperosSavageState

type state = Data.state
type wellCapture = {followedByShift: bool}
type wellContext = {...Data.context, capture: wellCapture}

let source = Data.source
let info = Data.info
let capes = matchAbility([
  ("69FD", "northCape"),
  ("69FF", "eastCape"),
  ("69FE", "southCape"),
  ("6A00", "westCape"),
])
let acting = Map.fromArray([("B6D", "dps"), ("B6E", "healer"), ("B6F", "tank")])
let wells = Many(["69D7", "69D6"])
let cleaves =
  [
    ("6A02", "northCleave"),
    ("6A04", "eastCleave"),
    ("6A03", "southCleave"),
    ("6A05", "westCleave"),
  ]->Array.map(((abilityId, key)) => onCast(key, {abilityId: One(abilityId), source}, callout(key)))
let tiles = [
  ("69F5", "acidTile"),
  ("69F6", "lavaTile"),
  ("69F7", "wellTile"),
  ("69F8", "thunderTile"),
]->Array.map(((abilityId, pinax)) =>
  bindAbility({
    id: pinax,
    eventKind: StartsUsing,
    match: {abilityId: One(abilityId), source},
    postRun: _ => {alerts: [authoredAlert("priSafe", ~options={values: dict{"pinax": pinax}})]},
  })
)

let group = (role): option<Data.role> =>
  switch role {
  | Some("tank" | "healer") => Some(Supports)
  | Some("dps") => Some(Dps)
  | _ => None
  }

let other = (role: Data.role) => role == Dps ? Data.Supports : Data.Dps
let roles = (key, role, ~severity=Info) =>
  authoredAlert(
    key,
    ~options={severity, values: dict{"role": role->Option.mapOr("unknownRole", Data.roleKey)}},
  )

let captureWell = ({state}: wellContext): wellCapture => {
  followedByShift: mod(state.pinaxCount, 2) == 0,
}
let wellDelay = ({event, capture}: wellContext) =>
  ReactionTiming.remaining(event.castTimeMs, capture.followedByShift ? 2400.0 : 5000.0)
let warnKnockback = ({capture}: wellContext): decision<state> => {
  let cue = capture.followedByShift
    ? authoredAlert("global.knockback", ~options={durationMs: 2400.0})
    : authoredAlert("middleKnockback", ~options={...info, durationMs: 5000.0})
  {alerts: [cue]}
}

let startBloodrake = ({state, event, nowMs}: Data.context) => {
  let bloodrakes = state.bloodrakes + 1
  let deadline =
    bloodrakes == 2 ? Null.make(nowMs +. event.castTimeMs) : state.secondBloodrakeEndsAt
  {...state, bloodrakes, secondBloodrakeEndsAt: deadline}
}

let checkingBloodrake = ({state}: Data.context) => state.bloodrakes == 1 || state.bloodrakes == 2

let bloodrakeRole = ({state, event, world, nowMs}: Data.context): decision<state> => {
  let execution = event->Data.executionFields->ActionExecutions.actionExecutionKey
  let tethers = state.bloodrakeActions->Dict.get("tethers")
  let debuffs = state.bloodrakeActions->Dict.get("debuffs")
  // The first impact can arrive during the second cast, before that cast can deal damage.
  let earlier = switch debuffs {
  | Some(debuffs) => debuffs.execution != execution
  | None => state.secondBloodrakeEndsAt->Null.mapOr(false, deadline => nowMs < deadline)
  }
  let sameTethers = tethers->Option.mapOr(false, tethers => tethers.execution == execution)
  let tetherRound = state.bloodrakes == 1 || sameTethers || (Option.isNone(tethers) && earlier)
  let round = tetherRound ? "tethers" : "debuffs"
  let previous = state.bloodrakeActions->Dict.get(round)
  if (
    previous->Option.mapOr(false, previous => previous.execution != execution || previous.resolved)
  ) {
    {}
  } else {
    let marked = world.player.matches(event.targetId)
      ? world.player.role()
      : world.actor(Some(event.targetId)).role()
    let role = group(marked)
    // Later rows can supply role evidence after the next cast starts.
    let actions = Dict.copy(state.bloodrakeActions)
    actions->Dict.set(round, {Data.execution, resolved: Option.isSome(role)})
    let next = {...state, bloodrakeActions: actions}
    switch role {
    | None => {state: next, diagnostic: InsufficientEvidence}
    | Some(role) =>
      let assigned = other(role)
      let assignedNull = Null.make(assigned)
      if tetherRound {
        let key = state.debuffRole == assignedNull ? "roleEverything" : "roleTethers"
        {state: {...next, tetherRole: assignedNull}, alerts: [roles(key, Some(assigned))]}
      } else {
        let key = state.tetherRole == assignedNull ? "roleEverything" : "roleDebuffs"
        {state: {...next, debuffRole: assignedNull}, alerts: [roles(key, Some(assigned))]}
      }
    }
  }
}

let warnCoils = ({state, event, world}: Data.context): decision<state> => {
  let tower = event.abilityId == "69DE" ? Data.Dps : Data.Supports
  let assignment = other(tower)
  let mine = group(world.player.role()) == Some(assignment)
  let assigned = Null.make(assignment)
  let unassigned = roles("roleTowers", Some(tower), ~severity=Alert)
  if !state.beloneCoilsTwo {
    {
      state: {
        ...state,
        beloneCoilsTwo: true,
        tetherRole: assigned,
        debuffRole: Null.null,
        hasRoleCall: false,
        ignoreChlamys: true,
      },
      alerts: [mine ? roles("roleTethers", Some(assignment), ~severity=Alert) : unassigned],
    }
  } else {
    let key = state.tetherRole == assigned ? "roleEverything" : "roleDebuffs"
    {
      state: {...state, debuffRole: assigned, ignoreChlamys: false},
      alerts: [mine ? roles(key, Some(assignment)) : unassigned],
    }
  }
}

let correctRole = (state: state, world: Data.world) =>
  state.debuffRole != Null.null && group(world.player.role())->Null.fromOption == state.debuffRole
let roleCall = ({state, event, world}: Data.context): decision<state> => {
  let granted = event.effectId == "AF2"
  let correct = correctRole(state, world)
  {
    state: {...state, hasRoleCall: granted && correct},
    alerts: granted && !correct ? [authoredAlert("passRoleCall", ~options=info)] : [],
  }
}
let directorsBelone = ({world, state}: Data.context): decision<state> =>
  !state.hasRoleCall && correctRole(state, world) ? {alerts: [authoredAlert("getRoleCall")]} : {}
let expectsChlamys = ({state}: Data.context) => !state.ignoreChlamys
let warnChlamys = ({state}: Data.context): decision<state> => {
  alerts: [roles("roleTethers", state.tetherRole->Null.toOption, ~severity=Alert)],
  state: state.beloneCoilsTwo ? state : {...state, tetherRole: Null.null, hasRoleCall: false},
}
let resetPinax = ({state}: Data.context) => {...state, pinaxCount: 0, wellShiftKnockback: false}
let warnWellOrLightning = ({state, event}: Data.context): decision<state> => {
  let pinaxCount = state.pinaxCount + 1
  let isWell = event.abilityId == "69D6"
  let shift = isWell && mod(pinaxCount, 2) == 0
  let cue = isWell
    ? authoredAlert(shift ? "wellShift" : "well", ~options=info)
    : authoredAlert("thunder", ~options={severity: Alarm, durationMs: 6000.0})
  {
    state: {...state, pinaxCount, wellShiftKnockback: state.wellShiftKnockback || shift},
    alerts: [cue],
  }
}
let warnCape = ({event}: Data.context): decision<state> =>
  switch capes.get(event.abilityId) {
  | Some(key) => {alerts: [authoredAlert(key, ~options=info)]}
  | None => {}
  }
let knockbackNeeded = ({state}: Data.context) => !state.wellShiftKnockback
let shiftDelay = ({event}: Data.context) => ReactionTiming.remaining(event.castTimeMs, 5000.0)
let clearKnockback = ({state}: Data.context) => {...state, wellShiftKnockback: false}
let warnActing = ({event}: Data.context): decision<state> => {
  let actingRole = acting->Map.get(event.effectId)->Option.getOr("unknownRole")
  {alerts: [authoredAlert("acting", ~options={...info, values: dict{"actingRole": actingRole}})]}
}

let rules =
  [
    onCast("decollation", {abilityId: One("6A09"), source}, aoe()),
    bindAbility({
      id: "bloodrake",
      eventKind: StartsUsing,
      match: {abilityId: One("69D8"), source},
      updateState: startBloodrake,
      response: aoe(),
    }),
    bindAbility({
      id: "bloodrake-role",
      eventKind: ActionEffect,
      match: {abilityId: One("69D8"), source},
      condition: checkingBloodrake,
      postRun: bloodrakeRole,
    }),
    bindAbility({
      id: "belone-coils",
      eventKind: StartsUsing,
      match: {abilityId: Many(["69DE", "69DF", "69E0", "69E1"]), source},
      suppressMs: Fixed(1000.0),
      postRun: warnCoils,
    }),
    bindEffect({
      id: "role-call",
      eventKind: GainsEffect,
      match: {effectId: Many(["AF2", "AF3"])},
      condition: Data.personal,
      postRun: roleCall,
    }),
    bindAbility({
      id: "directors-belone",
      eventKind: ActionEffect,
      match: {abilityId: One("69E6"), source},
      delayMs: Fixed(1400.0),
      suppressMs: Fixed(1000.0),
      postRun: directorsBelone,
    }),
    bindAbility({
      id: "inversive-chlamys",
      eventKind: StartsUsing,
      match: {abilityId: One("69ED"), source},
      condition: expectsChlamys,
      postRun: warnChlamys,
    }),
    onCast(
      "elegant-evisceration",
      {abilityId: One("6A08"), source},
      tankBusterSwap(~options={swapWithoutTarget: true}, ()),
    ),
    bindAbility({
      id: "pinax-start",
      eventKind: StartsUsing,
      match: {abilityId: One("69CF"), source},
      updateState: resetPinax,
    }),
    bindAbility({
      id: "pinax-well-levinstrike",
      eventKind: StartsUsing,
      match: {abilityId: Many(["69D7", "69D6"]), source},
      postRun: warnWellOrLightning,
    }),
    bindPositionCast({
      id: "well-pinax-knockback",
      eventKind: StartsUsing,
      match: {abilityId: One("69D6"), source},
      capture: captureWell,
      delayMs: Computed(wellDelay),
      postRun: warnKnockback,
    }),
    onCast("acid-pinax", {abilityId: One("69D4"), source}, spread(~options={severity: Alert}, ())),
    onCast(
      "lava-pinax",
      {abilityId: One("69D5"), source},
      callout("global.healerGroups", ~options={severity: Info}),
    ),
  ]
  ->Array.concat(cleaves)
  ->Array.concat([
    bindAbility({
      id: "directional-shift-cape",
      eventKind: StartsUsing,
      match: {abilityId: Many(capes.keys), source},
      postRun: warnCape,
    }),
    bindAbility({
      id: "directional-shift-knockback",
      eventKind: StartsUsing,
      match: {abilityId: Many(capes.keys), source},
      condition: knockbackNeeded,
      delayMs: Computed(shiftDelay),
      response: knockback(),
    }),
    bindAbility({
      id: "clear-shift-knockback",
      eventKind: StartsUsing,
      match: {abilityId: Many(capes.keys), source},
      updateState: clearKnockback,
    }),
    bindEffect({
      id: "acting-role",
      eventKind: GainsEffect,
      match: {effectId: Many(["B6D", "B6E", "B6F"])},
      condition: Data.personal,
      postRun: warnActing,
    }),
    onCast(
      "belone-bursts",
      {abilityId: One("69D9"), source},
      callout("beloneBursts", ~options={severity: Info}),
    ),
  ])
  ->Array.concat(tiles)
