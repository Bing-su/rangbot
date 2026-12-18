open EncounterDefinition
open FruState

let rules =
  FruDarklit.rules
  ->Array.concat(FruCrystallize.rules)
  ->Array.concat([
    bindAbility({
      id: "akh-morn-stacks",
      eventKind: StartsUsing,
      match: {abilityId: One("9D6E"), source: oracle},
      alert: authoredAlert("global.stacks"),
    }),
    bindAbility({
      id: "morn-afah-stack",
      eventKind: StartsUsing,
      match: {abilityId: One("9D70"), source: oracle},
      alert: authoredAlert("global.stackMarker", ~options={durationMs: 6000.0}),
    }),
  ])
