open EncounterDefinition
module Fight = SugarRiotSavageState
type state = Fight.state
type context = Fight.context
let boss = Fight.boss
let initialState = Fight.initialState
let info = {severity: Info}

let rememberTint = ({event, state}: context) => {
  ...state,
  tint: Null.make(event.effectId == "1163" ? "warm" : "cool"),
}

let warnRiot = ({event, state, world}: context): decision<state> =>
  switch (world.player.role(), state.tint->Null.toOption) {
  | (None, _) => {diagnostic: InsufficientEvidence}
  | (Some("tank"), None) => {alerts: [authoredAlert("global.tankCleaveOnYou")]}
  | (Some("tank"), Some(tint)) =>
    let color = tint == "warm" ? "blue" : "red"
    let inside = event.abilityId == (color == "blue" ? "A691" : "A692")
    let key = color ++ (inside ? ".in" : ".out")
    {alerts: [authoredAlert(key)]}
  | _ => {alerts: [authoredAlert("avoidCleave")]}
  }

let colorClash = [
  ("healers", "global.healerGroups", "A68B", "storedHealers"),
  ("partners", "global.stackWithPartner", "A68D", "storedPartners"),
]->Array.flatMap(((id, key, abilityId, stored)) => {
  let id = "color-clash-" ++ id
  let match: castMatch = {abilityId: One(abilityId), source: boss}
  [
    bindAbility({id, eventKind: StartsUsing, match, alert: authoredAlert(stored, ~options=info)}),
    bindAbility({
      id: id ++ "-followup",
      eventKind: StartsUsing,
      match,
      delayMs: Fixed(18000.0),
      alert: authoredAlert(key),
    }),
  ]
})

let heatingEarly = (context: context) => {
  let job = context.world.player.job()
  let role = job.definition->Option.flatMap(definition => definition.combatRole)
  Fight.personal(context) && (job.kind != "available" || role != Some("healer"))
}
let heatingDelay = ({event}: context) => ReactionTiming.remaining(event.durationMs, 5000.0)
let ownTether = ({event, world}: context) => world.player.matches(event.sourceId)
let warnGraf = ({event}: context): decision<state> => {
  alerts: [authoredAlert(event.id == "013F" ? "wingedBomb" : "bomb", ~options=info)],
}

let warnArrows = ({event}: context): decision<state> => {
  alerts: [authoredAlert(event.abilityId == "A687" ? "fire" : "thunder")],
}

let warnPudding = (context: context): decision<state> => {
  let alert = Fight.personal(context)
    ? authoredAlert("stackSelf", ~options=info)
    : authoredAlert("stackOther", ~options={...info, values: dict{"target": context.event.target}})
  {alerts: [alert]}
}

let rules =
  [
    onCast("mousse-mural", {abilityId: One("A6BC"), source: boss}, aoe()),
    onCast("ready-ore-not", {abilityId: One("A6AA"), source: boss}, bigAoe()),
    bindAbility({
      id: "sticky-mousse",
      eventKind: StartsUsing,
      match: {abilityId: One("A695"), source: boss},
      alert: authoredAlert("sticky"),
    }),
    bindAbility({
      id: "single-style",
      eventKind: StartsUsing,
      match: {abilityId: One("9A3D"), source: boss},
      alert: authoredAlert("arrows", ~options={severity: Info}),
    }),
    bindAbility({
      id: "twister",
      eventKind: StartsUsing,
      match: {abilityId: One("A69D"), source: boss},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("moveAway", ~options={severity: Info}),
    }),
    bindEffect({
      id: "color-tint",
      eventKind: GainsEffect,
      match: {effectId: Many(["1163", "1164"])},
      condition: Fight.personal,
      updateState: rememberTint,
    }),
    bindAbility({
      id: "color-riot",
      eventKind: StartsUsing,
      match: {abilityId: Many(["A691", "A692"]), source: boss},
      postRun: warnRiot,
    }),
  ]
  ->Array.concat(colorClash)
  ->Array.concat([
    bindEffect({
      id: "heating-up-early",
      eventKind: GainsEffect,
      match: {effectId: One("1166")},
      condition: heatingEarly,
      alert: authoredAlert("defamationLater", ~options={severity: Info}),
    }),
    bindEffect({
      id: "heating-up",
      eventKind: GainsEffect,
      match: {effectId: One("1166")},
      condition: Fight.personal,
      delayMs: Computed(heatingDelay),
      alert: authoredAlert("defamation", ~options={countdownMs: 5000.0}),
    }),
    bindTether({
      id: "pudding-graf",
      eventKind: Tether,
      match: {id: Many(["013F", "0140"])},
      condition: ownTether,
      postRun: warnGraf,
    }),
    bindMarker({
      id: "jabberwock",
      eventKind: HeadMarker,
      match: {markerId: One("0017")},
      condition: Fight.personal,
      alert: authoredAlert("jabberwock"),
    }),
    bindAbility({
      id: "elemental-arrows",
      eventKind: StartsUsing,
      match: {abilityId: Many(["A687", "A689"]), source: boss},
      suppressMs: Fixed(1000.0),
      postRun: warnArrows,
    }),
    bindMarker({
      id: "lightning-storm",
      eventKind: HeadMarker,
      match: {markerId: One("025A")},
      condition: Fight.personal,
      response: spread(~options={severity: Alert}, ()),
    }),
    bindMarker({
      id: "pudding-party",
      eventKind: HeadMarker,
      match: {markerId: One("0131")},
      postRun: warnPudding,
    }),
  ])
  ->Array.concat(SugarRiotSavageCanvas.rules)
  ->Array.concat(SugarRiotSavageRiver.rules)

let encounter = define({
  id: "dt-raid-r6s",
  zoneId: Zone("4EB"),
  resetOn: [actorControlReset(One("4000000F"))],
  initialState,
  triggers: rules,
})
