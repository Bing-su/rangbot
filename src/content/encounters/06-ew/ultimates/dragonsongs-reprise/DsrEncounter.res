open EncounterDefinition
open! DsrState
module Rules = DsrRules

type vowValues = {messageKey: string, values: dict<string>}
type vowResolver = {resolve: (Input.world, option<state>) => vowValues}
@val @scope("Object")
external withResolver: (dict<unit>, authoredAlert, vowResolver) => authoredAlert = "assign"
let resolveVow = (world: Input.world, state: option<state>): vowValues => {
  let (variant, player) = switch state->Option.flatMap(state => state.vow->Null.toOption) {
  | None => ("vowSoon", "")
  | Some(holder) => (world.player.matches(holder.id) ? "vowOnYou" : "vowOn", holder.name)
  }
  {messageKey: "mortalVow", values: dict{"variant": variant, "player": player}}
}
let mortalVow = bindTimelineCue({
  id: "mortal-vow",
  eventId: Many([
    "dragons/main/mortal-vow-35430",
    "dragons/main/mortal-vow-35770",
    "dragons/main/mortal-vow-36111",
    "dragons/main/mortal-vow-36451",
    "dragons/main/mortal-vow-36791",
  ]),
  beforeMs: 3700.0,
  alert: withResolver(
    Dict.make(),
    authoredAlert("mortalVow", ~options={...info, durationMs: 3700.0}),
    {resolve: resolveVow},
  ),
})

let rules =
  DsrPhases.rules
  ->Array.concat([
    bindMarkerObserver({
      id: "marker-offset",
      eventKind: HeadMarker,
      condition: ({state}: context) => state.markerOffset->Null.toOption->Option.isNone,
      updateState: ({state, event}: context) => {
        let startingMarker = state.phase == Door ? slashMarker : tripleLeapMarker
        {
          ...state,
          markerOffset: Null.make(Float.parseInt(event.markerId, ~radix=16) -. startingMarker),
        }
      },
    }),
    bindTimelineCue({
      id: "eyes-resentment",
      eventId: One("eyes/main/resentment-15102"),
      beforeMs: 5000.0,
      alert: authoredAlert("global.bleedAoe", ~options=info),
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
