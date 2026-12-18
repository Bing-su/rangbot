open EncounterDefinition

let missile = (context: HuntMarkerTarget.context) => {
  let keys: HuntMarkerTarget.keys = if context.event.abilityId == "6B7D" {
    {self: "missileOnYou", other: "missileOther", unknown: "missileUnknown"}
  } else {
    {self: "ringOnYou", other: "ringOther", unknown: "ringUnknown"}
  }
  HuntMarkerTarget.announce(context, keys)
}

let encounter = casts(
  ~id="ew-hunt-minerva",
  ~zoneId="3BE",
  [
    onCastResult(
      "ballistic-missile",
      {abilityId: Many(["6B7D", "6B7E"]), source: "Minerva"},
      ~condition=HuntMarkerTarget.inCombat,
      missile,
    ),
  ],
)
