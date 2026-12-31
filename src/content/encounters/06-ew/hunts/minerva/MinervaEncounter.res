open EncounterDefinition

let markers = matchAbility([
  (
    "6B7D",
    {HuntMarkerTarget.self: "missileOnYou", other: "missileOther", unknown: "missileUnknown"},
  ),
  ("6B7E", {HuntMarkerTarget.self: "ringOnYou", other: "ringOther", unknown: "ringUnknown"}),
])
let missile = (context: HuntMarkerTarget.context) =>
  HuntMarkerTarget.announce(context, markers.require(context.event.abilityId))

let encounter = casts(
  ~id="ew-hunt-minerva",
  ~zoneId="3BE",
  [
    onCastResult(
      "ballistic-missile",
      {abilityId: Many(markers.keys), source: "Minerva"},
      ~condition=HuntMarkerTarget.inCombat,
      missile,
    ),
  ],
)
