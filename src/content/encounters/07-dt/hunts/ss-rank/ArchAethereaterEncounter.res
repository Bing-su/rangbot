open EncounterDefinition

let cast = castFrom("Arch Aethereater")
let iceOrFire = (id, abilityId, key) =>
  cast(id, One(abilityId), callout(key, ~options={durationMs: 7500.0}))

// Reapplied effects retain the first accepted duration's suppression deadline.
let temperature = (id, effectId, ~alert=?, ~response=?, ()) =>
  bindEffect({
    id,
    eventKind: GainsEffect,
    match: {effectId: One(effectId)},
    condition: HuntForcedMarch.isYou,
    delayMs: Computed(HuntForcedMarch.beforeExpiry(3000.0)),
    suppressMs: Computed(({event}: HuntForcedMarch.context) => event.durationMs),
    ?alert,
    ?response,
  })

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-arch-aethereater",
  ~zones=Zones(["4A3", "4A4", "4A5", "4A6", "4A7", "4A8"]),
  [
    cast("raidwide", Many(["9A57", "9A58", "9B9F", "9BA0"]), aoe()),
    cast("obliterate", One("9A5B"), stack()),
    cast("meltdown", One("9A5C"), callout("awayFromFront")),
    temperature("heat", "102D", ~response=stopMoving(), ()),
    temperature("cold", "102E", ~alert=authoredAlert("frozen", ~options={severity: Info}), ()),
    cast("blizzard", One("9B96"), callout("global.getUnder")),
    cast("fire", One("9B9D"), callout("global.getOut")),
    iceOrFire("ice-left", "9A53", "rightUnder"),
    iceOrFire("ice-right", "9A56", "leftUnder"),
    iceOrFire("fire-right", "9A54", "leftOut"),
    iceOrFire("fire-left", "9A55", "rightOut"),
  ],
)
