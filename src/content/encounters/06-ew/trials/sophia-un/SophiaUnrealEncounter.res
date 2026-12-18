open EncounterDefinition

let sophia = SophiaUnrealState.sophia
let cast = castFrom(sophia)
let info = {severity: Info}

let cue = (id, events, beforeMs, alert) =>
  bindTimelineCue({id, on: {kind: TimelineCue, eventId: Many(events), beforeMs}, alert})

let infusion = context => {
  let target = classifyTarget(context)
  let alert = switch (target.relation, target.name) {
  | (Self, _) => authoredAlert("infusionOnYou", ~options=info)
  | (_, Some(name)) => authoredAlert("infusionOn", ~options={...info, values: dict{"player": name}})
  | _ => authoredAlert("infusion", ~options=info)
  }
  {alerts: [alert]}
}

let encounter = define({
  id: "ew-trial-sophia-un",
  zoneId: Zone("461"),
  initialState: SophiaUnrealState.initialState,
  triggers: [
    cue(
      "gnosis",
      ["fight/main/gnosis-224", "fight/main/gnosis-5397"],
      5000.0,
      authoredAlert("global.knockback"),
    ),
    cue(
      "onrush",
      ["fight/main/onrush-3412", "fight/main/onrush-4947"],
      5000.0,
      authoredAlert("avoidDash", ~options=info),
    ),
    cue(
      "cintamani",
      [
        "fight/main/cintamani-x2-3107",
        "fight/main/cintamani-x2-3615",
        "fight/main/cintamani-x3-3820",
        "fight/main/cintamani-x3-4293",
        "fight/main/cintamani-x3-5071",
        "fight/main/cintamani-x3-5815",
        "fight/main/cintamani-x3-6509",
      ],
      4000.0,
      authoredAlert("global.aoe", ~options=info),
    ),
    cue(
      "dischordant-cleansing",
      [
        "fight/main/dischordant-cleansing-3615",
        "fight/main/dischordant-cleansing-5359",
        "fight/main/dischordant-cleansing-5683",
        "fight/main/dischordant-cleansing-6366",
      ],
      6000.0,
      authoredAlert("cleansingPartners"),
    ),
    cue(
      "quasar-meteor-bait",
      ["fight/main/quasar-snapshot-2808", "fight/main/quasar-snapshot-6119"],
      6000.0,
      authoredAlert("baitMeteors", ~options=info),
    ),
    cast("arms-of-wisdom", One("7DBE"), tankBusterSwap()),
    cast("thunder-ii", One("7DAA"), callout("global.awayFromFront")),
    cast("thunder-iii", One("7DA6"), callout("global.getUnder", ~options=info)),
    cast("aero-iii", One("7DA8"), callout("global.getOut")),
    onCast(
      "divine-spark",
      {abilityId: One("7DB0"), source: "The Second Demiurge"},
      lookAwayFromSource(),
    ),
    onCast(
      "gnostic-rant",
      {abilityId: One("7DB2"), source: "The Third Demiurge"},
      callout("behindLancer", ~options=info),
    ),
    bindAbility({
      id: "infusion",
      eventKind: StartsUsing,
      match: {abilityId: One("7D9F"), source: "The First Demiurge"},
      postRun: infusion,
    }),
  ]
  ->Array.concat(SophiaUnrealClones.rules)
  ->Array.concat(SophiaUnrealQuasar.rules),
})
