open EncounterDefinition

type cast = {abilityId: string}
type context = {event: cast}

let source = "Forgiven Naivety"
let cast = castFrom(source)
let soldierstone = "Traverse Soldierstone"
let soldierCast = castFrom(soldierstone)
let pegasus = castFrom("Traverse Pegasus")
let petulance = castFrom("Forgiven Petulance")

let blessings = matchAbility([("A48B", "knockbacks"), ("A48C", "raidwides")])

let encounter = casts(
  ~id="dt-deep-dungeon-pilgrims-traverse-31-40",
  ~zoneId="504",
  [
    pegasus("gallop", One("AE9E"), knockbackOn()),
    pegasus("nicker", One("AE9F"), callout("global.getOut")),
    onCast(
      "deaths-door",
      {abilityId: One("AE96"), source: "Traverse Inquisitor"},
      callout("global.awayFromFront"),
    ),
    petulance("left-tentacle", One("AE92"), goRight()),
    petulance("right-tentacle", One("AE93"), goLeft()),
    onCast(
      "hand-of-judgment",
      {abilityId: One("9E6D"), source: soldierstone},
      callout("global.outOfMelee", ~options=info),
      ~delayMs=beforeCastEnds(3000.0),
    ),
    soldierCast("moatmaker", One("9E6E"), callout("jumpThenOut")),
    soldierCast("buster-knuckles", One("9E6F"), callout("global.getOut")),
    onCast(
      "poison-pollen-pair",
      {abilityId: One("A180"), source: "Forgiven Plague"},
      callout("global.sides"),
    ),
    onCast(
      "petrifying-light",
      {abilityId: One("AE8F"), source: "Forgiven Prejudice"},
      lookAwayFromSource(),
    ),
    bindAbility({
      id: "blown-blessing",
      eventKind: StartsUsing,
      match: {abilityId: Many(blessings.keys), source},
      postRun: ({event}: context) => {
        let key = blessings.require(event.abilityId)
        {alerts: [authoredAlert(key, ~options={severity: Info, durationMs: 18000.0})]}
      },
    }),
    cast("near-tide", One("B041"), callout("global.getOut")),
    cast("far-tide", One("B042"), callout("global.getIn")),
  ],
)
