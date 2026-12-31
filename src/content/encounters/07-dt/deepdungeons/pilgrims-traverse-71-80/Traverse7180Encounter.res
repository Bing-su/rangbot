open EncounterDefinition

let boss = enemy("Forgiven Profanity")
let huldu = castFrom("Traverse Huldu")
let spite = castFrom("Forgiven Spite")
let dissention = castFrom("Forgiven Dissention")
let corruption = "Forgiven Corruption"
let slander = castFrom("Forgiven Slander")
let vanity = castFrom("Forgiven Vanity")
type cleave = {key: string, front: bool}
let cleaves =
  boss.casts([
    ("A9C9", {key: "ring", front: true}),
    ("A9CB", {key: "ring", front: false}),
    ("A9CD", {key: "lair", front: true}),
    ("A9CF", {key: "lair", front: false}),
  ])->Observation.latest
let shadow = Observation.personalEffect([("11A6", true), ("11A7", false)])

let cleaveWithShadow = Observation.pair(cleaves, Observation.optional(shadow))

let ringOrLair = ((cleave, shadow)) => {
  let inverted = shadow->Option.getOr(false)
  let side = cleave.front == inverted ? "front" : "back"
  Observation.show(cleave.key, ~options={values: dict{"side": side}})
}

let encounter = TraverseFloor.restarting(
  ~id="dt-deep-dungeon-pilgrims-traverse-71-80",
  ~zoneId="508",
  [
    onCast(
      "sandblast",
      {abilityId: One("AEE1"), source: "Traverse Scissorjaws"},
      callout("global.awayFromFront"),
    ),
    onCast(
      "gravel-shower",
      {abilityId: One("AEDB"), source: "Forgiven Unbelief"},
      callout("global.awayFromFront"),
    ),
    huldu("fracture", One("A712"), callout("global.outOfMelee", ~options=info)),
    huldu("self-destruct", One("A713"), callout("global.getOut")),
    spite("growing-circles-of-ablution", One("A652"), callout("outThenIn", ~options=info)),
    spite("shrinking-circles-of-ablution", One("A6FC"), callout("inThenOut", ~options=info)),
    onCast(
      "hail-of-heels",
      {abilityId: One("AED7"), source: "Forgiven Arrogance"},
      callout("behindFourTimes"),
    ),
    onCast(
      "earthquake",
      {abilityId: One("AEDF"), source: "Traverse Worm"},
      callout("global.getOut"),
    ),
    dissention("mighty-spin", One("A618"), callout("global.getOut")),
    dissention("trounce", One("A61A"), getBehind()),
    onCast(
      "forward-barrage",
      {abilityId: One("A651"), source: corruption},
      callout("global.awayFromFront"),
    ),
    onCast(
      "rolling-barrage",
      {abilityId: One("A61B"), source: corruption},
      breakLineOfSight(),
      ~delayMs=beforeCastEnds(4000.0),
    ),
    onCast(
      "topple",
      {abilityId: One("AEDD"), source: "Traverse Amemet"},
      callout("global.outOfMelee", ~options=info),
    ),
    slander("metamorphic-blast", One("AED9"), getBehind()),
    slander("orogenic-storm", One("AEDA"), callout("global.avoidAoe")),
    vanity("cross-lasers", One("AED5"), callout("global.intercards")),
    vanity("peripheral-lasers", One("AED6"), callout("global.getIn")),
    Observation.on(cleaveWithShadow).consume("roaring-ring-perilous-lair", ringOrLair),
    boss.cast(
      "stalking-static",
      ["A9D4"],
      callout("avoidFinalAoe", ~options={durationMs: 12000.0}),
    ),
    boss.cast("prowling-death", ["A9D3"], aoe()),
  ],
)
