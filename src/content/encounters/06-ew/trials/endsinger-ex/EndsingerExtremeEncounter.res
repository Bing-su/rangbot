open EncounterDefinition
module Data = EndsingerExtremeState

type effect = {targetId: string, count: string}
type echoContext = {state: Data.state, event: effect, world: targetWorld}

let boss = Data.boss
let cast = castFrom(boss)
let info = {severity: Info}
let elenchosCombos = ["Tower", "", "Groups", "", "", "Tower", "Groups", ""]
let rewind = Map.fromArray([("17C", 2), ("17D", 1), ("17E", 0)])
let echoes = [
  ("BB0", "global.stackOnYou"),
  ("BAD", "donut"),
  ("BAF", "flare"),
  ("BAE", "global.spread"),
]

let echoRules = echoes->Array.map(((effectId, message)) =>
  bindEffect({
    id: "echo-" ++ effectId,
    eventKind: GainsEffect,
    match: {effectId: One(effectId)},
    condition: ({event, world}: echoContext) =>
      isTarget({event: {targetId: event.targetId}, world}),
    suppressMs: Fixed(60000.0),
    postRun: ({state}: echoContext) => {
      state: {...state, echoed: state.echoed->Array.concat([message])},
      alerts: [authoredAlert(message, ~options=info)],
    },
  })
)

let rewindEcho = bindEffect({
  id: "echo-rewind",
  eventKind: GainsEffect,
  match: {effectId: One("95D")},
  condition: ({event, world}: echoContext) => isTarget({event: {targetId: event.targetId}, world}),
  postRun: ({state, event}: echoContext) =>
    switch rewind->Map.get(event.count)->Option.flatMap(index => state.echoed->Array.get(index)) {
    | None => {diagnostic: InsufficientEvidence}
    | Some(message) => {alerts: [authoredAlert(message, ~options=info)]}
    },
})

let rules = [
  bindAbility({
    id: "elegeia",
    eventKind: ActionEffect,
    match: {abilityId: One("6FF6"), source: boss},
    suppressMs: Fixed(1000.0),
    response: aoe(),
  }),
  cast("telos", One("702E"), bigAoe()),
  bindAbility({
    id: "telomania",
    eventKind: ActionEffect,
    match: {abilityId: One("72C3"), source: boss},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("global.bleedAoe", ~options=info),
  }),
  bindAbility({
    id: "elenchos",
    eventKind: StartsUsing,
    match: {abilityId: Many(["7020", "7022"]), source: boss},
    postRun: ({state, event}: Data.castContext) => {
      let combo = elenchosCombos->Array.get(state.elenchosCount)->Option.getOr("")
      let location = event.abilityId == "7022" ? "sides" : "middle"
      {
        state: {...state, elenchosCount: state.elenchosCount + 1},
        alerts: [authoredAlert(location ++ combo, ~options={durationMs: 5000.0})],
      }
    },
  }),
  cast("hubris", One("702C"), tankCleave(~options={severity: Alert}, ())),
  cast("grip-of-despair", One("701D"), callout("stackMiddle", ~options=info)),
  bindEffect({
    id: "grip-of-despair-chains",
    eventKind: GainsEffect,
    match: {effectId: One("BB1")},
    condition: isTarget,
    alert: authoredAlert("breakChains"),
  }),
  bindAbility({
    id: "eironeia",
    eventKind: StartsUsing,
    match: {abilityId: Many(["702F", "7030"]), source: boss},
    suppressMs: Fixed(4000.0),
    condition: ({state}: Data.context) =>
      elenchosCombos->Array.get(state.elenchosCount - 1) != Some("Groups"),
    alert: authoredAlert("global.healerGroups", ~options=info),
  }),
]

let encounter = define({
  id: "ew-trial-endsinger-ex",
  zoneId: Zone("3E6"),
  initialState: Data.initialState,
  triggers: rules
  ->Array.concat(EndsingerExtremeStars.rules)
  ->Array.concat(EndsingerExtremeHeads.rules)
  ->Array.concat(echoRules)
  ->Array.concat([rewindEcho]),
})
