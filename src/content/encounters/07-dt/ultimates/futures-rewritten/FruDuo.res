open EncounterDefinition
open FruState

let rules =
  FruDarklit.rules
  ->Array.concat(FruCrystallize.rules)
  ->Array.concat([
    onCast("akh-morn-stacks", {abilityId: One("9D6E"), source: oracle}, callout("global.stacks")),
    onCast(
      "morn-afah-stack",
      {abilityId: One("9D70"), source: oracle},
      callout("global.stackMarker", ~options={durationMs: 6000.0}),
    ),
  ])
