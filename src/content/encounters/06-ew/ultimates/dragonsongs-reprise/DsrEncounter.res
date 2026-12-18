open EncounterDefinition
open! DsrState
module Rules = DsrRules

let changePhase = (state: state, phase) =>
  if phase == state.phase {
    state
  } else {
    {
      ...initialState(),
      phase,
      markerOffset: state.markerOffset,
      knights: state.knights,
      dragon: state.dragon,
    }
  }

let castPhases = matchAbility([
  ("62D4", Door),
  ("63C8", Thordan),
  ("6708", Nidhogg),
  ("6B86", ThordanReturn),
])
let effectPhases = matchAbility([("6708", Nidhogg), ("6667", Dragons), ("71E4", DragonKing)])

let progression = [
  bindAbilitySources({
    id: "cast-phase",
    eventKind: StartsUsing,
    match: {abilityId: Many(castPhases.keys), sources: Many([adelphel, thordan, nidhogg])},
    updateState: ({state, event}: context) =>
      switch castPhases.get(event.abilityId) {
      | None => state
      | Some(Door) if state.phase != Door => state
      | Some(phase) => {...changePhase(state, phase), brightwing: 1}
      },
  }),
  Rules.executionSources({
    id: "effect-phase",
    eventKind: ActionExecution,
    match: {abilityId: Many(effectPhases.keys), sources: Many([thordan, nidhogg])},
    updateState: ({state, event}: context) =>
      effectPhases.get(event.abilityId)->Option.mapOr(state, phase => changePhase(state, phase)),
  }),
  bindExecution({
    id: "planar-prison",
    eventKind: ActionExecution,
    match: {abilityId: One("62E1"), source: grinnaux},
    updateState: ({state}: context) =>
      state.phase == Nidhogg ? changePhase(state, Rescue) : {...state, brightwing: 1},
  }),
  bindAbility({
    id: "second-prison-spear",
    eventKind: StartsUsing,
    match: {abilityId: One("62E2"), source: "Ser Zephirin"},
    condition: ({state}: context) => state.phase == Nidhogg,
    updateState: ({state}: context) => changePhase(state, Rescue),
  }),
  bindMarkerObserver({
    id: "marker-offset",
    eventKind: HeadMarker,
    condition: ({state}: context) => state.markerOffset->Null.toOption->Option.isNone,
    updateState: ({state, event}: context) => {
      let startingMarker = state.phase == Door ? slashMarker : tripleLeapMarker
      {...state, markerOffset: Null.make(Input.parseInt(event.markerId, 16) -. startingMarker)}
    },
  }),
]

type vowValues = {messageKey: string, values: dict<string>}
type vowResolver = {resolve: (Input.world, option<state>) => vowValues}
@val @scope("Object")
external withResolver: (dict<unit>, authoredAlert, vowResolver) => authoredAlert = "assign"
let resolveVow = (world: Input.world, state: option<state>) => {
  let (variant, player) = switch state->Option.flatMap(state => state.vow->Null.toOption) {
  | None => ("vowSoon", "")
  | Some(holder) => (world.player.matches(holder.id) ? "vowOnYou" : "vowOn", holder.name)
  }
  {messageKey: "mortalVow", values: dict{"variant": variant, "player": player}}
}
let mortalVow = bindTimelineCue({
  id: "mortal-vow",
  on: {
    kind: TimelineCue,
    eventId: Many([
      "dragons/main/mortal-vow-35430",
      "dragons/main/mortal-vow-35770",
      "dragons/main/mortal-vow-36111",
      "dragons/main/mortal-vow-36451",
      "dragons/main/mortal-vow-36791",
    ]),
    beforeMs: 3700.0,
  },
  alert: withResolver(
    Dict.make(),
    authoredAlert("mortalVow", ~options={...Rules.info, durationMs: 3700.0}),
    {resolve: resolveVow},
  ),
})

let rules =
  progression
  ->Array.concat([
    bindTimelineCue({
      id: "eyes-resentment",
      on: {kind: TimelineCue, eventId: One("eyes/main/resentment-15102"), beforeMs: 5000.0},
      alert: authoredAlert("global.bleedAoe", ~options={severity: Info}),
    }),
    mortalVow,
  ])
  ->Array.concat(DsrOpening.rules)
  ->Array.concat(DsrThordan.rules)
  ->Array.concat(DsrDive.rules)
  ->Array.concat(DsrInterludes.rules)
  ->Array.concat(DsrDragons.rules)
  ->Array.concat(DsrDragonKing.rules)

let encounter = define({
  id: "ew-ultimate-dragonsongs-reprise",
  zoneId: Zone("3C8"),
  initialState,
  triggers: rules,
})
