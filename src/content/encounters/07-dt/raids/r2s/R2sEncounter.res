open EncounterDefinition
module Fight = R2sState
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
  R2sHearts.rules
  ->Array.concat(R2sVenom.rules)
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
    onCast(
      "beeline",
      {abilityId: Many(["9186", "9B0C"]), source: "Honey B. Lovely"},
      callout("global.sides"),
    ),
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
    onCast(
      "twist",
      {abilityId: Many(["9187", "9B0D"]), source: "Honey B. Lovely"},
      callout("getUnder"),
    ),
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
    onCast(
      "loveseeker",
      {abilityId: One("9B7D"), source: "Honey B. Lovely"},
      callout("global.getOut"),
    ),
    onCast(
      "centerstage",
      {abilityId: One("91AC"), source: "Honey B. Lovely"},
      callout("centerstage", ~options={severity: Info, durationMs: 9000.0}),
    ),
    onCast(
      "outerstage",
      {abilityId: One("91AD"), source: "Honey B. Lovely"},
      callout("outerstage", ~options={severity: Info, durationMs: 9000.0}),
    ),
    onCast("rotten-heart", {abilityId: One("91AA"), source: "Honey B. Lovely"}, bigAoe()),
  ])

let encounter = define({
  id: "dt-raid-r2s",
  zoneId: Zone("4CC"),
  initialState,
  triggers: rules,
})
