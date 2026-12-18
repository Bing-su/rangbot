open EncounterDefinition

let source = "Petalodus"
let cast = HuntCasts.from(source)

let waterga = context =>
  HuntMarkerTarget.announce(
    context,
    {
      self: "waterOnYou",
      other: "waterOther",
      unknown: "waterUnknown",
    },
  )

let encounter = casts(
  ~id="ew-hunt-petalodus",
  ~zoneId="3C1",
  [
    cast("marine-mayhem", One("69B7"), interrupt()),
    cast("tidal-guillotine", One("69BC"), callout("global.getOut")),
    cast("ancient-blizzard", One("69BD"), callout("global.awayFromFront")),
    onCastResult(
      "waterga-iv",
      {abilityId: One("69BB"), source},
      ~condition=HuntMarkerTarget.inCombat,
      waterga,
    ),
  ],
)
