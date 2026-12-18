open EncounterDefinition

let source = "Neyoozoteel"
let cast = castFrom(source)
let omen = (id, abilityId, key) =>
  onActionExecution(
    id,
    {abilityId: One(abilityId), source},
    callout(key, ~options={durationMs: 19000.0}),
  )

let encounter = casts(
  ~id="dt-hunt-neyoozoteel",
  ~zoneId="4A5",
  [
    cast("noxious-sap", One("91BC"), callout("global.awayFromFront")),
    cast("cocopult", One("91BB"), callout("stackThenAway", ~options={severity: Info})),
    omen("omen-front", "9200", "global.goFront"),
    omen("omen-right", "9201", "global.goRight"),
    omen("omen-left", "9202", "global.goLeft"),
    omen("omen-behind", "9203", "global.getBehind"),
  ],
)
