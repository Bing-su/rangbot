open EncounterDefinition

let source = "Mousse Princess"
let cast = HuntCasts.from(source)

let effects = [
  ("B18", "awayFromRight"),
  ("B1A", "awayFromBack"),
  ("B19", "awayFromLeft"),
  ("B8E", "awayFromFront"),
]

let encounter = casts(
  ~id="ew-hunt-mousse-princess",
  ~zoneId="3BF",
  effects
  ->Array.map(((effectId, direction)) =>
    onGainsEffect(
      direction,
      {effectId: One(effectId), source},
      ~condition=ObservedCombat.inCombat,
      authoredAlert(direction, ~options={severity: Info, durationMs: 6000.0}),
    )
  )
  ->Array.concat([
    cast("banish", One("6ABB"), tankBuster({severity: Info})),
    cast("amorphic-flail", One("6AB9"), callout("global.outOfMelee", ~options={severity: Info})),
  ]),
)
