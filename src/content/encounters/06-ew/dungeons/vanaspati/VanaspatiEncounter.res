open EncounterDefinition

let snatcher = "Terminus Snatcher"
let snatcherCast = castFrom(snatcher)
let wrecker = "Terminus Wrecker"
let wreckerCast = castFrom(wrecker)
let svarbhanu = "Svarbhanu"
let svarbhanuCast = castFrom(svarbhanu)

let encounter = define({
  id: "ew-dungeon-vanaspati",
  zoneId: Zone("3CA"),
  triggers: [
    snatcherCast("note-of-despair", One("6238"), aoe()),
    snatcherCast("mouth-off", One("6231"), callout("silentMouth", ~options={severity: Info})),
    snatcherCast("last-gasp", One("6235"), tankBuster({})),
    snatcherCast("what-is-right", One("6233"), goLeft()),
    snatcherCast("what-is-left", One("6234"), goRight()),
    onCast(
      "wallow",
      {abilityId: One("6236"), source: snatcher},
      spread(),
      ~options={condition: isTarget},
    ),
    wreckerCast("meaningless-destruction", One("6241"), aoe()),
    wreckerCast("total-wreck", One("6242"), tankBuster({})),
    bindAbility({
      id: "aether-spray-knockback",
      eventKind: StartsUsing,
      match: {abilityId: One("623C"), source: wrecker},
      response: knockback(),
      delayMs: Computed(ReactionTiming.beforeCastEnds(5000.0)),
    }),
    wreckerCast(
      "aether-spray-bubble",
      One("623B"),
      callout("getInBubble", ~options={severity: Info}),
    ),
    onCast(
      "double-hex-eye",
      {abilityId: One("6C21"), source: "Terminus Twitcher"},
      callout("global.lookAway", ~options={severity: Info}),
    ),
    svarbhanuCast("flames-of-decay", One("6252"), aoe()),
    onCast(
      "cosmic-kiss-spread",
      {abilityId: One("6250"), source: svarbhanu},
      spread(),
      ~options={condition: isTarget},
    ),
    svarbhanuCast("gnashing-of-teeth", One("6253"), tankBuster({})),
    svarbhanuCast(
      "aetherial-disruption",
      One("6248"),
      callout("oppositeColor", ~options={severity: Info}),
    ),
  ],
})
