open EncounterDefinition

let encounter = define({
  id: "dt-raid-r2n",
  zoneId: Zone("4CB"),
  triggers: [
    onCast("call-me-honey", {abilityId: One("9164"), source: "Honey B. Lovely"}, aoe()),
    onCast(
      "honey-beeline",
      {abilityId: Many(["9B39", "9B3B"]), source: "Honey B. Lovely"},
      callout("global.sides"),
    ),
    onCast(
      "tempting-twist",
      {abilityId: Many(["9B3A", "9B3C"]), source: "Honey B. Lovely"},
      callout("getUnder", ~options={severity: Info}),
    ),
    onCast("honeyed-breeze", {abilityId: One("9167"), source: "Honey B. Lovely"}, tankBuster({})),
    onCast("drop-of-venom", {abilityId: One("9170"), source: "Honey B. Lovely"}, stack()),
    onCast(
      "blow-kiss",
      {abilityId: One("9173"), source: "Honey B. Lovely"},
      callout("awayFromFront"),
    ),
    bindAbility({
      id: "heartsore",
      eventKind: StartsUsing,
      match: {abilityId: One("917A"), source: "Honey B. Lovely"},
      response: spread(),
      suppressMs: Fixed(5000.0),
    }),
    onCast(
      "loveseeker",
      {abilityId: One("9AC1"), source: "Honey B. Lovely"},
      callout("global.getOut"),
    ),
    onCast("honey-b-finale", {abilityId: One("917B"), source: "Honey B. Lovely"}, aoe()),
    bindAbility({
      id: "heartsick",
      eventKind: StartsUsing,
      match: {abilityId: One("9B8D"), source: "Honey B. Lovely"},
      alert: authoredAlert("stacks", ~options={severity: Info}),
      suppressMs: Fixed(1000.0),
    }),
  ],
})
