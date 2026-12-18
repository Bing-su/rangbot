open EncounterDefinition

let boss = "Twintania's Clone"
let cast = castFrom(boss)

let encounter = OrthosFloor.restarting(
  ~id="ew-deep-dungeon-eureka-orthos-31-40",
  ~zoneId="44E",
  [
    onCast(
      "double-hex-eye",
      {abilityId: One("7EB5"), source: "Orthos Mirrorknight"},
      callout("global.lookAway"),
    ),
    onCast(
      "particle-collision",
      {abilityId: One("7F25"), source: "Orthospider"},
      callout("global.outOfMelee"),
    ),
    onCast(
      "cursed-gaze",
      {abilityId: One("7EC0"), source: "Orthonaga"},
      callout("global.awayFromFront"),
    ),
    onCast(
      "111-tonze-swing",
      {abilityId: One("7EB8"), source: "Orthotaur"},
      callout("global.getOut"),
    ),
    onCast(
      "11-tonze-swipe",
      {abilityId: One("7EB7"), source: "Orthotaur"},
      callout("global.awayFromFront"),
    ),
    onCast("forearming", {abilityId: One("8193"), source: "Phantom Orthoray"}, getBehind()),
    onCast(
      "atmospheric-displacement",
      {abilityId: One("7EB4"), source: "Phantom Orthoray"},
      callout("global.getOut"),
    ),
    onCast(
      "rams-voice",
      {abilityId: One("7EBB"), source: "Orthochimera"},
      callout("global.getOut"),
    ),
    onCast(
      "dragons-voice",
      {abilityId: One("7EBC"), source: "Orthochimera"},
      callout("global.getUnder"),
    ),
    onCast(
      "kneeling-snath",
      {abilityId: One("7EC1"), source: "Orthoempuse"},
      knockback(),
      ~options={condition: isTarget},
    ),
    bindAbility({
      id: "twister",
      eventKind: StartsUsing,
      match: {abilityId: One("7AEC"), source: boss},
      delayMs: Computed(ReactionTiming.beforeCastEnds(1000.0)),
      alert: authoredAlert("twisters"),
    }),
    cast("twisting-dive", One("7AEF"), callout("divebomb")),
    onActionEffect(
      "twisting-dive-twisters",
      {abilityId: One("7AEF"), source: boss},
      callout("twisters"),
    ),
    cast("turbine", One("7AEB"), knockback()),
  ],
)
