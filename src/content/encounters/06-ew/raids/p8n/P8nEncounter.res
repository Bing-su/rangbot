open EncounterDefinition
module Query = PositionQueryFields

type actorReference = {id: string, generation: Null.t<float>}
type actor = {reference: Null.t<actorReference>, matchesReference: actorReference => bool}
type world = {actor: string => actor}
type state = {
  vents: array<actorReference>,
  torches: array<actorReference>,
  torchWaveStartedAt: Null.t<float>,
}
type capturedVents = {vents: array<actorReference>}
type torchCast = {sourceId: string}
type added = {id: string}
type actorContext = {state: state, event: added, world: world}
type torchContext = {state: state, event: torchCast, world: world, nowMs: float}
type timeContext = {state: state, nowMs: float}
type ventQueryContext = {
  state: state,
  world: world,
  nowMs: float,
  capture: capturedVents,
  query: option<Query.outcome>,
}
type torchQueryContext = {state: state, world: world, query: option<Query.outcome>}

let source = "Hephaistos"
let cast = castFrom(source)
let timeoutMs = 500.0
let initialState = () => {vents: [], torches: [], torchWaveStartedAt: Null.null}

let currentVents = (state: state, world) =>
  state.vents->Array.filter(vent => world.actor(vent.id).matchesReference(vent))

let collectVent = ({state, event, world}: actorContext) =>
  switch world.actor(event.id).reference->Null.toOption {
  | None => state
  | Some(vent) =>
    let vents = currentVents(state, world)
    if vents->Array.some(existing => existing.id == vent.id) {
      state
    } else {
      {...state, vents: vents->Array.concat([vent])}
    }
  }

let collectTorch = ({state, event, world, nowMs}: torchContext) =>
  switch world.actor(event.sourceId).reference->Null.toOption {
  | Some(torch) if !(state.torches->Array.some(existing => existing.id == torch.id)) => {
      ...state,
      torches: state.torches->Array.concat([torch]),
      torchWaveStartedAt: Null.make(state.torchWaveStartedAt->Null.getOr(nowMs)),
    }
  | _ => state
  }

let sameVentWave = ({state, world, capture}: ventQueryContext) => {
  let vents = currentVents(state, world)
  capture.vents->Array.length == vents->Array.length &&
    capture.vents->Array.everyWithIndex((vent, index) =>
      vents
      ->Array.get(index)
      ->Option.mapOr(false, current =>
        current.id == vent.id && Null.equal(current.generation, vent.generation, (a, b) => a == b)
      )
    )
}

let positionCallout = (query, announce): decision<state> =>
  switch Query.positions(query)->Option.flatMap(announce) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(alert) => {alerts: [alert]}
  }

let cthonicVent = bindPositionCast({
  id: "cthonic-vent",
  eventKind: StartsUsing,
  match: {abilityId: One("78F5"), source: "Suneater"},
  suppressMs: Fixed(1000.0),
  capture: ({state, world}: ventQueryContext) => {vents: currentVents(state, world)},
  guard: sameVentWave,
  request: ({capture, nowMs}: ventQueryContext) =>
    if capture.vents->Array.length != 2 {
      None
    } else {
      Some(
        Query.actors({
          actorIds: capture.vents->Array.map(vent => vent.id),
          notBeforeMs: nowMs,
          maxAgeMs: 500.0,
          timeoutMs,
        }),
      )
    },
  postRun: ({query}: ventQueryContext) => positionCallout(query, P8nPositions.ventCallout),
  task: {cancelOn: {triggerId: One("finish-vent-wave")}},
})

let torchFlame = bindPositionCast({
  id: "torch-flame",
  eventKind: StartsUsing,
  match: {abilityId: One("78F8"), source},
  delayMs: Fixed(500.0),
  suppressMs: Fixed(1000.0),
  guard: ({state, world}: torchQueryContext) =>
    Option.isSome(state.torchWaveStartedAt->Null.toOption) &&
    state.torches->Array.length > 0 &&
    state.torches->Array.every(torch => world.actor(torch.id).matchesReference(torch)),
  request: ({state}: torchQueryContext) =>
    switch state.torchWaveStartedAt->Null.toOption {
    | Some(start) if state.torches->Array.length > 0 =>
      Some(
        Query.actors({
          actorIds: state.torches->Array.map(torch => torch.id),
          notBeforeMs: start,
          maxAgeMs: 500.0,
          timeoutMs,
        }),
      )
    | _ => None
    },
  watch: {
    intervalMs: 100.0,
    timeoutMs,
    // The engine validates the requested IDs. A growing batch needs a new request.
    until: ({query, state}: torchQueryContext) =>
      Query.positions(query)->Option.mapOr(false, positions =>
        positions->Array.length == state.torches->Array.length
      ),
    onExpire: _ => {diagnostic: InsufficientEvidence},
  },
  postRun: ({query}: torchQueryContext) => positionCallout(query, P8nPositions.torchCallout),
  task: {cancelOn: {triggerId: One("clear-torches")}},
})

let encounter = define({
  id: "ew-raid-p8n",
  zoneId: Zone("43F"),
  initialState,
  triggers: [
    cast("raidwide", Many(["7905", "78FE", "79AB"]), aoe()),
    cast("scorching-fang", One("78EE"), callout("global.sides")),
    bindAbility({
      id: "suns-pinion",
      eventKind: StartsUsing,
      match: {abilityId: One("78EF"), source},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("goMiddle"),
    }),
    cast("flameviper", One("7908"), tankCleave()),
    bindAbility({
      id: "petrifaction",
      eventKind: StartsUsing,
      match: {abilityId: One("78FC"), source: "Gorgon"},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("global.lookAway", ~options={severity: Info}),
    }),
    onActionEffect(
      "gorgon-add",
      {abilityId: One("78FC"), source: "Gorgon"},
      callout("global.killAdds", ~options={severity: Info}),
      ~suppressMs=1000.0,
    ),
    bindAbility({
      id: "abyssal-fires",
      eventKind: StartsUsing,
      match: {abilityId: One("78F1"), source},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("goMiddle"),
    }),
    bindCombatant({
      id: "collect-vents",
      eventKind: AddedCombatant,
      match: {npcNameId: One("11404")},
      updateState: collectVent,
    }),
    cthonicVent,
    bindAbility({
      id: "finish-vent-wave",
      eventKind: ActionEffect,
      match: {abilityId: One("78F6"), source: "Suneater"},
    }),
    bindAbility({
      id: "clear-torches",
      eventKind: StartsUsing,
      match: {abilityId: Many(["78F7", "71DE"]), source},
      updateState: ({state, nowMs}: timeContext) => {
        ...state,
        torches: [],
        torchWaveStartedAt: Null.make(nowMs),
      },
    }),
    bindAbility({
      id: "collect-torch",
      eventKind: StartsUsing,
      match: {abilityId: One("78F8"), source},
      updateState: collectTorch,
    }),
    torchFlame,
    onCast(
      "hemitheos-flare",
      {abilityId: One("7907"), source},
      spread(),
      ~options={condition: isTarget},
    ),
  ],
})
