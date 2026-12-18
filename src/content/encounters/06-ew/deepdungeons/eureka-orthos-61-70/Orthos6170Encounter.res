open EncounterDefinition

let gowrow = castFrom("Orthos Gowrow")
let drake = "Orthos Drake"
let boss = "Aeturna"
let cast = castFrom(boss)

let encounter = casts(
  ~id="ew-deep-dungeon-eureka-orthos-61-70",
  ~zoneId="451",
  [
    onCast(
      "whip-back",
      {abilityId: One("80BA"), source: "Orthos Cobra"},
      callout("global.goFront"),
    ),
    onCast(
      "body-press",
      {abilityId: One("80CF"), source: "Orthos Palleon"},
      callout("global.getOut"),
    ),
    gowrow("ripper-claw", One("80D7"), getBehind()),
    gowrow("tail-smash", One("80DA"), callout("global.goFront")),
    onCast("smoldering-scales", {abilityId: One("80B8"), source: drake}, stun()),
    OrthosFloor.retaliation("blaze-spikes", "C5", drake),
    onCast(
      "electric-cachexia",
      {abilityId: One("80D3"), source: "Orthos Falak"},
      callout("global.getIn"),
    ),
    onCast(
      "stone-gaze",
      {abilityId: One("80C7"), source: "Orthos Basilisk"},
      callout("global.awayFromFront"),
    ),
    cast("steel-claw", One("7AD5"), tankBuster({})),
    bindTether({
      id: "ferocity",
      eventKind: Tether,
      match: {id: One("0039"), source: boss},
      condition: isTarget,
      alert: authoredAlert("awayFromBoss"),
    }),
    cast("preternatural-turn-in", One("7ACD"), callout("global.getUnder")),
    cast("preternatural-turn-out", One("7ACC"), callout("global.getOut")),
    cast("roar", One("7ACB"), aoe()),
  ],
)
