open EncounterDefinition

type state = {shadowOfDeath: bool}
type cast = {abilityId: string}
type castContext = {event: cast, state: state}
type gain = {effectId: string}
type gainContext = {event: gain, world: targetWorld}
@module("#src/content/Responses.res.js") external isPlayerEffect: gainContext => bool = "isYou"

let source = "Forgiven Profanity"
let cast = castFrom(source)
let huldu = castFrom("Traverse Huldu")
let spite = castFrom("Forgiven Spite")
let dissention = castFrom("Forgiven Dissention")
let corruption = "Forgiven Corruption"
let slander = castFrom("Forgiven Slander")
let vanity = castFrom("Forgiven Vanity")
let info = {severity: Info}
let initialState = () => {shadowOfDeath: false}

let ringOrLair = ({event, state}: castContext): decision<state> => {
  let ability = event.abilityId
  let frontCleave = ability == "A9C9" || ability == "A9CD"
  let side = frontCleave == state.shadowOfDeath ? "front" : "back"
  let key = ability == "A9C9" || ability == "A9CB" ? "ring" : "lair"
  {state: initialState(), alerts: [authoredAlert(key, ~options={values: dict{"side": side}})]}
}

let encounter = TraverseFloor.restarting(
  ~id="dt-deep-dungeon-pilgrims-traverse-71-80",
  ~zoneId="508",
  ~initialState,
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
    bindAbility({
      id: "rolling-barrage",
      eventKind: StartsUsing,
      match: {abilityId: One("A61B"), source: corruption},
      delayMs: Computed(ReactionTiming.beforeCastEnds(4000.0)),
      response: breakLineOfSight(),
    }),
    onCast(
      "topple",
      {abilityId: One("AEDD"), source: "Traverse Amemet"},
      callout("global.outOfMelee", ~options=info),
    ),
    slander("metamorphic-blast", One("AED9"), getBehind()),
    slander("orogenic-storm", One("AEDA"), callout("global.avoidAoe")),
    vanity("cross-lasers", One("AED5"), callout("global.intercards")),
    vanity("peripheral-lasers", One("AED6"), callout("global.getIn")),
    bindAbility({
      id: "roaring-ring-perilous-lair",
      eventKind: StartsUsing,
      match: {abilityId: Many(["A9C9", "A9CB", "A9CD", "A9CF"]), source},
      postRun: ringOrLair,
    }),
    cast("stalking-static", One("A9D4"), callout("avoidFinalAoe", ~options={durationMs: 12000.0})),
    cast("prowling-death", One("A9D3"), aoe()),
    bindEffect({
      id: "prowling-death-collect",
      eventKind: GainsEffect,
      match: {effectId: Many(["11A6", "11A7"])},
      condition: isPlayerEffect,
      updateState: ({event}: gainContext) => {shadowOfDeath: event.effectId == "11A6"},
    }),
  ],
)
