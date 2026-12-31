open EncounterDefinition

type gain = {targetId: string, durationMs: float}
type gainContext = {event: gain, world: targetWorld}
type ability = {abilityId: string}
type castContext = {event: ability}
let isPlayerEffect = ({event, world}: gainContext) => world.player.matches(Some(event.targetId))

let gnoll = "Traverse Gnoll"
let rider = castFrom("Traverse Rider")
let troubadour = castFrom("Invoked Troubadour")
let cerberus = castFrom("Invoked Cerberus")
let humbaba = "Invoked Humbaba"
let baal = "Invoked Baal"
let boss = castFrom("Malacoda")

let stopForPyretic = ({event}: gainContext): decision<unit> => {
  let durationMs = event.durationMs
  let options =
    durationMs > 0.0 ? {severity: Alarm, durationMs, countdownMs: durationMs} : {severity: Alarm}
  {alerts: [authoredAlert("stopEverything", ~options)]}
}

let blows = matchAbility([("A93B", 3.0), ("A93C", 4.0)])

let encounter = casts(
  ~id="dt-deep-dungeon-pilgrims-traverse-81-90",
  ~zoneId="509",
  [
    onCast("cubus-dark-ii", {abilityId: One("AEE7"), source: "Traverse Cubus"}, getBehind()),
    onCast("nox-blast", {abilityId: One("AEE6"), source: gnoll}, callout("global.awayFromFront")),
    bindAbility({
      id: "maul",
      eventKind: StartsUsing,
      match: {abilityId: One("AEE5"), source: gnoll},
      postRun: TraverseFloor.targetedNotice("maul", Alert, _),
    }),
    onCast(
      "claw",
      {abilityId: One("AEE2"), source: "Invoked Gremlin"},
      callout("global.awayFromFront"),
    ),
    rider("valfodr", One("A937"), knockbackOn()),
    rider("storm-slash", One("A939"), callout("global.awayFromFront")),
    onCast(
      "abyssal-swing",
      {abilityId: One("AEEC"), source: "Invoked Arch Demon"},
      callout("global.awayFromFront"),
    ),
    onCast(
      "blizzard-trap",
      {abilityId: One("AEEB"), source: "Invoked Satana"},
      callout("global.outOfMelee", ~options=info),
    ),
    bindAbility({
      id: "passions-heat",
      eventKind: StartsUsing,
      match: {abilityId: One("A93A"), source: "Invoked Succubus"},
      postRun: TraverseFloor.targetedNotice("heat", Alarm, _),
    }),
    bindEffect({
      id: "invoked-succubus-passions-heat-pyretic",
      eventKind: GainsEffect,
      match: {effectId: One("3C0")},
      condition: isPlayerEffect,
      postRun: stopForPyretic,
    }),
    troubadour("troubadour-dark-ii", One("AEF3"), getBehind()),
    troubadour("inner-demons", One("AEF4"), callout("global.outOfMelee", ~options=info)),
    cerberus("lightning-bolt", One("AEF0"), callout("global.avoidAoe")),
    cerberus("hellclaw", One("AEF1"), callout("global.awayFromFront")),
    cerberus("tail-blow", One("AEF2"), callout("global.goFront")),
    bindAbility({
      id: "triple-quadruple-blow",
      eventKind: StartsUsing,
      match: {abilityId: Many(blows.keys), source: humbaba},
      postRun: ({event}: castContext) => {
        let count = blows.require(event.abilityId)
        let alert =
          authoredAlert("blowsThenBehind", ~options=info)->withValues(dict{"count": Numeric(count)})
        {alerts: [alert]}
      },
    }),
    onCast("bellows", {abilityId: One("AD05"), source: humbaba}, getBehind()),
    onCast(
      "double-hex-eye",
      {abilityId: One("AEEE"), source: "Invoked Caym"},
      lookAwayFromSource(),
    ),
    onCast(
      "incinerating-lahar",
      {abilityId: One("A87D"), source: baal},
      breakLineOfSight(),
      ~delayMs=beforeCastEnds(4000.0),
    ),
    onCast("abyssal-ray", {abilityId: One("A87E"), source: baal}, getBehind()),
    onCast(
      "claw-and-tail",
      {abilityId: One("A87C"), source: "Traverse Cama"},
      callout("global.sides"),
    ),
    boss("backhand-right", One("ACDA"), callout("behindLeft")),
    boss("backhand-left", One("ACDB"), callout("behindRight")),
    boss("fore-hind-folly", One("ACE2"), callout("global.sides")),
    boss("twin-winged-treachery", One("ACE3"), callout("frontBack")),
    boss("skinflayer", One("ACEA"), knockback()),
  ],
)
