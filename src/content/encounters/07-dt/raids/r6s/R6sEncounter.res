open EncounterDefinition
module Fight = R6sState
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
    onCast(id, match, callout(stored, ~options=info)),
    onCast(id ++ "-followup", match, callout(key), ~delayMs=Fixed(18000.0)),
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
    onCast("sticky-mousse", {abilityId: One("A695"), source: boss}, callout("sticky")),
    onCast(
      "single-style",
      {abilityId: One("9A3D"), source: boss},
      callout("arrows", ~options={severity: Info}),
    ),
    onCast(
      "twister",
      {abilityId: One("A69D"), source: boss},
      callout("moveAway", ~options={severity: Info}),
      ~suppressMs=1000.0,
    ),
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
    onGainsEffect(
      "heating-up-early",
      {effectId: One("1166")},
      callout("defamationLater", ~options={severity: Info}),
      ~condition=heatingEarly,
    ),
    onGainsEffect(
      "heating-up",
      {effectId: One("1166")},
      callout("defamation", ~options={countdownMs: 5000.0}),
      ~condition=Fight.personal,
      ~delayMs=Computed(heatingDelay),
    ),
    bindTether({
      id: "pudding-graf",
      eventKind: Tether,
      match: {id: Many(["013F", "0140"])},
      condition: ownTether,
      postRun: warnGraf,
    }),
    onHeadMarker("jabberwock", One("0017"), callout("jabberwock"), ~condition=Fight.personal),
    bindAbility({
      id: "elemental-arrows",
      eventKind: StartsUsing,
      match: {abilityId: Many(["A687", "A689"]), source: boss},
      suppressMs: Fixed(1000.0),
      postRun: warnArrows,
    }),
    onHeadMarker(
      "lightning-storm",
      One("025A"),
      spread(~options={severity: Alert}, ()),
      ~condition=Fight.personal,
    ),
    bindMarker({
      id: "pudding-party",
      eventKind: HeadMarker,
      match: {markerId: One("0131")},
      postRun: warnPudding,
    }),
  ])
  ->Array.concat(R6sCanvas.rules)
  ->Array.concat(R6sRiver.rules)

let encounter = define({
  id: "dt-raid-r6s",
  zoneId: Zone("4EB"),
  resetOn: [actorControlReset(One("4000000F"))],
  initialState,
  triggers: rules,
})
