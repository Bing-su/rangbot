open EncounterDefinition
module Fight = HoneyBLovelySavageState
type state = Fight.state
type context = Fight.context
let initialState = Fight.initialState

let store = value => ({state}: context) => {...state, stored: Null.make(value)}
let showStored = (key, severity) =>
  ({state}: context): decision<state> => {
    let move = state.stored->Null.toOption->Option.getOr("none")
    {alerts: [authoredAlert(key ++ "." ++ move, ~options={severity: severity})]}
  }

let rules =
  HoneyBLovelySavageHearts.rules
  ->Array.concat(HoneyBLovelySavageVenom.rules)
  ->Array.concat([
    onCast(
      "raidwide",
      {abilityId: Many(["9183", "9C24", "9C25", "9C26", "918F"]), source: "Honey B. Lovely"},
      aoe(),
    ),
    bindAbility({
      id: "store-partners",
      eventKind: StartsUsing,
      match: {abilityId: Many(["9185", "9B09"]), source: "Honey B. Lovely"},
      updateState: store("partners"),
      alert: authoredAlert("stored.partners", ~options={severity: Info}),
    }),
    bindAbility({
      id: "store-spread",
      eventKind: StartsUsing,
      match: {abilityId: Many(["9184", "9B08"]), source: "Honey B. Lovely"},
      updateState: store("spread"),
      alert: authoredAlert("stored.spread", ~options={severity: Info}),
    }),
    bindAbility({
      id: "beeline",
      eventKind: StartsUsing,
      match: {abilityId: Many(["9186", "9B0C"]), source: "Honey B. Lovely"},
      alert: authoredAlert("global.sides"),
    }),
    bindAbility({
      id: "beeline-reminder",
      eventKind: StartsUsing,
      match: {abilityId: Many(["9186", "9B0C"]), source: "Honey B. Lovely"},
      delayMs: Fixed(1500.0),
      postRun: showStored("reminder.middle", Info),
    }),
    bindAbility({
      id: "beeline-resolve",
      eventKind: ActionEffect,
      match: {abilityId: Many(["9186", "9B0C"]), source: "Honey B. Lovely"},
      postRun: showStored("resolve.middle", Alert),
    }),
    bindAbility({
      id: "twist",
      eventKind: StartsUsing,
      match: {abilityId: Many(["9187", "9B0D"]), source: "Honey B. Lovely"},
      alert: authoredAlert("getUnder"),
    }),
    bindAbility({
      id: "twist-reminder",
      eventKind: StartsUsing,
      match: {abilityId: Many(["9187", "9B0D"]), source: "Honey B. Lovely"},
      delayMs: Fixed(1500.0),
      postRun: showStored("reminder.out", Info),
    }),
    bindAbility({
      id: "twist-resolve",
      eventKind: ActionEffect,
      match: {abilityId: Many(["9187", "9B0D"]), source: "Honey B. Lovely"},
      postRun: showStored("resolve.out", Alert),
    }),
    bindAbility({
      id: "loveseeker",
      eventKind: StartsUsing,
      match: {abilityId: One("9B7D"), source: "Honey B. Lovely"},
      alert: authoredAlert("global.getOut"),
    }),
    bindAbility({
      id: "centerstage",
      eventKind: StartsUsing,
      match: {abilityId: One("91AC"), source: "Honey B. Lovely"},
      alert: authoredAlert("centerstage", ~options={severity: Info, durationMs: 9000.0}),
    }),
    bindAbility({
      id: "outerstage",
      eventKind: StartsUsing,
      match: {abilityId: One("91AD"), source: "Honey B. Lovely"},
      alert: authoredAlert("outerstage", ~options={severity: Info, durationMs: 9000.0}),
    }),
    onCast("rotten-heart", {abilityId: One("91AA"), source: "Honey B. Lovely"}, bigAoe()),
  ])

let encounter = define({
  id: "dt-raid-r2s",
  zoneId: Zone("4CC"),
  initialState,
  triggers: rules,
})
