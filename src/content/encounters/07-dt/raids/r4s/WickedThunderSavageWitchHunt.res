open EncounterDefinition
module Fight = WickedThunderSavageState
type state = Fight.state
type context = Fight.context
type step = {inOut: string, bait: string, role: string}
let boss = Fight.boss

let witchStep = (abilityId, bait, index, dn): step => {
  let even = mod(index, 2) == 0
  let inOut = (abilityId == "95E1") == even ? "in" : "out"
  switch bait->Null.toOption {
  | None => {inOut, bait: "unknown", role: "unknown"}
  | Some(bait) =>
    let near = (bait == "near") == even
    let role = switch (dn, index < 2) {
    | (false, _) => near ? "near" : "far"
    | (true, true) => near ? "tank" : "healer"
    | (true, false) => near ? "melee" : "ranged"
    }
    {inOut, bait: role, role}
  }
}
let huntCasts = Many(["95E0", "95E1"])
let reminders = [
  (7000.0, 7000.0),
  (14000.0, 3200.0),
  (17400.0, 3200.0),
  (20800.0, 3200.0),
]->Array.mapWithIndex(((delayMs, durationMs), index) =>
  bindAbility({
    id: "witch-hunt-" ++ Int.toString(index + 1),
    eventKind: StartsUsing,
    match: {abilityId: huntCasts, source: boss},
    delayMs: Fixed(delayMs),
    postRun: ({state, event, context}: context) => {
      let step = witchStep(
        event.abilityId,
        state.sequenceBait,
        index,
        context.options.witchHunt == "DN",
      )
      {
        alerts: [
          authoredAlert(
            "witchStep",
            ~options={
              durationMs,
              values: dict{"inOut": step.inOut, "bait": step.bait, "role": step.role},
            },
          ),
        ],
      }
    },
  })
)

type burstEvent = {x: float}
type burstContext = {state: state, event: burstEvent}
let rememberBurst = ({state, event}: burstContext) => {
  let outside = event.x > 110.0 || event.x < 90.0
  {...state, burstSafe: Null.make(outside ? "in" : "out")}
}

let warnElectrifying = ({state}: context): decision<state> => {
  let burst = state.burstSafe->Null.toOption
  let key = burst->Option.isNone ? "spreadAvoid" : "electrifying"
  let alert = authoredAlert(key, ~options={values: dict{"inOut": burst->Option.getOr("unknown")}})
  {state: {...state, burstSafe: Null.null}, alerts: [alert]}
}

let beforeBasic = ({state}: context) => !state.seenBasicWitchHunt
let afterBasic = ({state}: context) => state.seenBasicWitchHunt
let rememberBait = ({state, event}: context) => {
  ...state,
  bait: Null.make(event.count == "2F6" ? "near" : "far"),
}
let markFork = ({state}: context) => {...state, forkedLightning: true}

let warnBasic = ({state}: context): decision<state> => {
  let next = {...state, seenBasicWitchHunt: true, burstSafe: Null.null, bait: Null.null}
  switch (state.bait->Null.toOption, state.burstSafe->Null.toOption) {
  | (Some(bait), Some(inOut)) =>
    let near = (bait == "near") != state.forkedLightning
    let alert = authoredAlert(
      "basicWitch",
      ~options={values: dict{"inOut": inOut, "distance": near ? "near" : "far"}},
    )
    {state: next, alerts: [alert]}
  | _ => {state: next, diagnostic: InsufficientEvidence}
  }
}

let warnOrder = ({state, event, context}: context): decision<state> => {
  let dn = context.options.witchHunt == "DN"
  let values = Dict.make()
  [0, 1, 2, 3]->Array.forEach(index => {
    let step = witchStep(event.abilityId, state.bait, index, dn)
    let suffix = Int.toString(index + 1)
    values->Dict.set("inOut" ++ suffix, step.inOut)
    values->Dict.set("bait" ++ suffix, step.role)
  })
  {
    state: {...state, sequenceBait: state.bait},
    alerts: [authoredAlert("witchOrder", ~options={severity: Info, durationMs: 24000.0, values})],
  }
}

let rules = [
  bindAbility({
    id: "bewitching-flight",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9671", "8DEF"]), source: "Wicked Thunder"},
    alert: authoredAlert("avoidCleaves", ~options={severity: Info}),
  }),
  bindCastExtra({
    id: "burst-position",
    eventKind: StartsUsingExtra,
    match: {id: One("95EA")},
    suppressMs: Fixed(1000.0),
    updateState: rememberBurst,
  }),
  bindAbility({
    id: "electrifying-witch-hunt",
    eventKind: StartsUsing,
    match: {abilityId: One("95E5"), source: "Wicked Thunder"},
    postRun: warnElectrifying,
  }),
  bindCountedEffect({
    id: "basic-bait-collect",
    eventKind: GainsEffect,
    match: {effectId: One("B9A"), count: Many(["2F6", "2F7"])},
    condition: beforeBasic,
    updateState: rememberBait,
  }),
  bindEffect({
    id: "forked-lightning",
    eventKind: GainsEffect,
    match: {effectId: One("24B")},
    condition: Fight.personal,
    updateState: markFork,
  }),
  bindAbility({
    id: "basic-witch-hunt",
    eventKind: StartsUsing,
    match: {abilityId: One("95DE"), source: "Wicked Thunder"},
    delayMs: Fixed(200.0),
    postRun: warnBasic,
  }),
  bindCountedEffect({
    id: "alternating-bait-collect",
    eventKind: GainsEffect,
    match: {effectId: One("B9A"), count: Many(["2F6", "2F7"])},
    condition: afterBasic,
    suppressMs: Fixed(15000.0),
    updateState: rememberBait,
  }),
  bindAbility({
    id: "witch-hunt-order",
    eventKind: StartsUsing,
    match: {abilityId: huntCasts, source: "Wicked Thunder"},
    delayMs: Fixed(200.0),
    postRun: warnOrder,
  }),
]->Array.concat(reminders)
