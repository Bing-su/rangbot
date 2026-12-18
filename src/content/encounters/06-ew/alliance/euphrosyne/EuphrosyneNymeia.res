open EncounterDefinition
module Data = EuphrosyneState
module Evidence = PositionEvidence

type state = Data.state
type tether = {sourceId: string}
type acceleratedSpinner = {state: state, event: tether, world: targetWorld}
type hydroEvent = {sourceId: string, abilityId: string}
type hydroContext = {
  state: state,
  event: hydroEvent,
  world: Evidence.world,
  query: option<Evidence.outcome>,
  nowMs: float,
}
type spinner = {preview: string, instruction: string}

let nymeia = "Nymeia"
let spinnerEffects = matchEffects([
  ("D39", {preview: "awaySoon", instruction: "lookAwayNymeia"}),
  ("D3A", {preview: "towardsSoon", instruction: "lookTowardsNymeia"}),
  ("D3B", {preview: "stopSoon", instruction: "global.stopEverything"}),
  ("D3C", {preview: "moveSoon", instruction: "moveAround"}),
])
let hydroCasts = Many(["7A3B", "7A3C", "7A3D"])
let hydroPosition: Evidence.options = {maxAgeMs: 2500.0}
let hydroSides = ["N", "SW", "SE"]
// The accelerated cast starts about eleven seconds after the other two.
let hydroConfirmationWindowMs = 15000.0
let info = {severity: Info}

let useSpinner = (state: state, world): decision<state> =>
  switch state.spinner->Null.toOption {
  | None => {}
  | Some(effect) =>
    let next = {...state, spinner: Null.null}
    switch spinnerEffects.get(effect.effectId) {
    | Some(spinner) if EffectReminder.hasActiveEffect(world, effect) => {
        state: next,
        alerts: [authoredAlert(spinner.instruction)],
      }
    | _ => {state: next}
    }
  }

let hydroSide = (position: Evidence.sample) => {
  if position.y < -741.0 {
    "N"
  } else if position.x < 50.0 {
    "SW"
  } else {
    "SE"
  }
}

let hydroRoute = dirs =>
  if dirs->Set.fromArray->Set.size != dirs->Array.length {
    None
  } else {
    switch dirs {
    | [first, second, third] => Some((first, second, third))
    | [first, second] =>
      hydroSides
      ->Array.find(side => !(dirs->Array.includes(side)))
      ->Option.map(accelerated => (accelerated, first, second))
    | _ => None
    }
  }

let hydroWarning = ((first, second, third), durationMs) =>
  authoredAlert(
    "hydrostasis",
    ~options={
      ...info,
      durationMs,
      values: dict{
        "first": first,
        "second": second,
        "third": third,
      },
    },
  )

let guideHydro = ({state, world, query, nowMs}: hydroContext): decision<state> => {
  let ordered =
    state.hydro->Array.toSorted((left, right) => String.compare(left.abilityId, right.abilityId))
  let next = {...state, hydro: [], pendingHydro: Null.null}
  let ids = ordered->Array.map(cast => cast.abilityId)
  switch ids {
  | ["7A3B", "7A3C"] | ["7A3B", "7A3C", "7A3D"] =>
    let dirs =
      ordered->Array.filterMap(cast =>
        Evidence.sample(world, Null.make(cast.actor), hydroPosition, query)->Option.map(hydroSide)
      )
    let route = dirs->Array.length == ordered->Array.length ? hydroRoute(dirs) : None
    switch route {
    | None => {state: next, diagnostic: InsufficientEvidence}
    | Some(route) if ordered->Array.length == 2 && !state.hydroRepeatKnown =>
      // The opening has three casts. An accelerated cast can confirm a repeat after a missed opening.
      let pending: Data.pendingHydro = {route, expiresAtMs: nowMs +. hydroConfirmationWindowMs}
      {state: {...next, pendingHydro: Null.make(pending)}}
    | Some(route) => {
        state: {...next, hydroRepeatKnown: true},
        alerts: [hydroWarning(route, 18000.0)],
      }
    }
  | _ => {state: next, diagnostic: InsufficientEvidence}
  }
}

let rules = [
  bindEffect({
    id: "spinner-preview",
    eventKind: GainsEffect,
    match: {effectId: Many(spinnerEffects.keys)},
    condition: Data.onEffectTarget,
    suppressMs: Fixed(20000.0),
    postRun: ({event}: Data.effectContext) =>
      switch spinnerEffects.get(event.effectId) {
      | Some(spinner) => {alerts: [authoredAlert(spinner.preview, ~options=info)]}
      | None => {}
      },
  }),
  bindEffect({
    id: "spinner",
    eventKind: GainsEffect,
    match: {effectId: Many(spinnerEffects.keys)},
    condition: EffectReminder.isTarget,
    suppressMs: Fixed(5000.0),
    updateState: ({state, event}: EffectReminder.context<state>) => {
      ...state,
      spinner: Null.make(EffectReminder.identity(event)),
    },
    delayMs: EffectReminder.beforeExpiry(2000.0),
    task: {policy: ReplacePending},
    postRun: ({state, world}) => useSpinner(state, world),
  }),
  bindTether({
    id: "accelerated-spinner",
    eventKind: Tether,
    match: {id: One("00DF"), target: "Althyk"},
    condition: ({world, event}: acceleratedSpinner) => world.player.matches(Some(event.sourceId)),
    delayMs: Fixed(11500.0),
    task: {policy: ReplacePending, cancelOn: {triggerId: One("spinner")}},
    postRun: ({state, world}: acceleratedSpinner) => useSpinner(state, world),
  }),
  bindAbility({
    id: "start-hydrostasis",
    eventKind: ActionEffect,
    match: {abilityId: One("7A3A"), source: nymeia},
    updateState: ({state}: Data.stateContext) => {...state, hydro: [], pendingHydro: Null.null},
  }),
  bindAbility({
    id: "collect-hydrostasis",
    eventKind: StartsUsing,
    match: {abilityId: hydroCasts, source: nymeia},
    updateState: ({state, event, world}: hydroContext) =>
      switch world.actor(Some(event.sourceId)).reference->Null.toOption {
      | Some(actor) if !(state.hydro->Array.some(known => actor.id == known.actor.id)) => {
          ...state,
          hydro: state.hydro->Array.concat([{Data.actor, abilityId: event.abilityId}]),
        }
      | _ => state
      },
  }),
  bindPositionCast({
    id: "hydrostasis",
    eventKind: StartsUsing,
    match: {abilityId: hydroCasts, source: nymeia},
    delayMs: Fixed(1500.0),
    suppressMs: Fixed(20000.0),
    request: ({state, world}: hydroContext) =>
      Evidence.missingPositionRequest(
        world,
        state.hydro->Array.map(cast => Null.make(cast.actor)),
        hydroPosition,
        {maxAgeMs: 500.0, timeoutMs: 700.0},
      ),
    postRun: guideHydro,
  }),
  bindAbility({
    id: "accelerated-hydrostasis",
    eventKind: StartsUsing,
    match: {abilityId: One("7A3E"), source: nymeia},
    postRun: ({state, nowMs}: Data.stateTime) => {
      let next = {...state, hydroRepeatKnown: true, pendingHydro: Null.null}
      switch state.pendingHydro->Null.toOption {
      | Some(pending)
        if nowMs <
        pending.expiresAtMs => // Do not let guidance for the remaining knockbacks outlast the repeat.
        {state: next, alerts: [hydroWarning(pending.route, 8000.0)]}
      | _ => {state: next}
      }
    },
  }),
  bindAbility({
    id: "hydrostasis-opening-impact",
    eventKind: ActionEffect,
    match: {abilityId: One("7A3D"), source: nymeia},
    updateState: ({state}: Data.stateContext) => {
      ...state,
      hydroRepeatKnown: true,
      pendingHydro: Null.null,
    },
  }),
]
