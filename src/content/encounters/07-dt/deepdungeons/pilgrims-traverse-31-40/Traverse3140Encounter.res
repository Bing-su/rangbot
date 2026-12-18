open EncounterDefinition

type cast = {abilityId: string}
type context = {event: cast}

let source = "Forgiven Naivety"
let cast = castFrom(source)
let soldierstone = "Traverse Soldierstone"
let soldierCast = castFrom(soldierstone)
let pegasus = castFrom("Traverse Pegasus")
let petulance = castFrom("Forgiven Petulance")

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
    bindAbility({
      id: "hand-of-judgment",
      eventKind: StartsUsing,
      match: {abilityId: One("9E6D"), source: soldierstone},
      delayMs: Computed(ReactionTiming.beforeCastEnds(3000.0)),
      alert: authoredAlert("global.outOfMelee", ~options={severity: Info}),
    }),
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
      match: {abilityId: Many(["A48B", "A48C"]), source},
      postRun: ({event}: context) => {
        let key = event.abilityId == "A48B" ? "knockbacks" : "raidwides"
        {alerts: [authoredAlert(key, ~options={severity: Info, durationMs: 18000.0})]}
      },
    }),
    cast("near-tide", One("B041"), callout("global.getOut")),
    cast("far-tide", One("B042"), callout("global.getIn")),
  ],
)
