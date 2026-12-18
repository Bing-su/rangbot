open EncounterDefinition

let cast = castFrom("Arch Aethereater")
let iceOrFire = (id, abilityId, key) =>
  cast(id, One(abilityId), callout(key, ~options={durationMs: 7500.0}))

// Duplicate gains may report less time. The first duration sets the deadline,
// so only an observed loss or a cleared target invalidates the reminder.
let stillApplied = ({world, event}: EffectReminder.context<unit>) =>
  switch world.statusEffect((event :> StatusEffects.identity), None) {
  | Active(_) | EstimatedExpired(_) => true
  | _ => false
  }

let temperature = (id, effectId, output) => {
  let rule = warningRule(
    GainsEffect,
    id,
    {effectId: One(effectId)},
    output,
    ~condition=EffectReminder.isTarget,
    ~delayMs=EffectReminder.beforeExpiry(3000.0),
  )
  bindEffect({
    ...rule,
    guard: stillApplied,
    suppressMs: Computed(({event}) => event.durationMs),
  })
}

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-arch-aethereater",
  ~zones=Zones(["4A3", "4A4", "4A5", "4A6", "4A7", "4A8"]),
  [
    cast("raidwide", Many(["9A57", "9A58", "9B9F", "9BA0"]), aoe()),
    cast("obliterate", One("9A5B"), stack()),
    cast("meltdown", One("9A5C"), callout("awayFromFront")),
    temperature("heat", "102D", stopMoving()),
    temperature("cold", "102E", callout("frozen", ~options={severity: Info})),
    cast("blizzard", One("9B96"), callout("global.getUnder")),
    cast("fire", One("9B9D"), callout("global.getOut")),
    iceOrFire("ice-left", "9A53", "rightUnder"),
    iceOrFire("ice-right", "9A56", "leftUnder"),
    iceOrFire("fire-right", "9A54", "leftOut"),
    iceOrFire("fire-left", "9A55", "rightOut"),
  ],
)
