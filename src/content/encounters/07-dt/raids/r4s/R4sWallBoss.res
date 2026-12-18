open EncounterDefinition
module Fight = R4sState
type state = Fight.state
type context = Fight.context
let boss = Fight.boss
let info = {severity: Info}

let phases = Map.fromArray([
  ("95F2", "crosstail"),
  ("9623", "twilight"),
  ("9AB9", "midnight"),
  ("9622", "sunrise"),
])
let phaseOrder = ["door", "crosstail", "twilight", "midnight", "sunrise"]
let conversions = Map.fromArray([
  ("9602", "fireLeft"),
  ("9603", "iceLeft"),
  ("9604", "fireRight"),
  ("9605", "iceRight"),
])
let swordSafe = Map.fromArray([
  ("95F9", "swordSidesBack"),
  ("95FA", "swordFrontBack"),
  ("95FB", "swordFrontSides"),
])

let advancesPhase = ({state, event}: context) =>
  phases
  ->Map.get(event.abilityId)
  ->Option.mapOr(false, phase =>
    phaseOrder->Array.indexOf(phase) > phaseOrder->Array.indexOf(state.phase)
  )
let observePhase = ({state, event}: context) => {
  ...state,
  phase: phases->Map.get(event.abilityId)->Option.getOr(state.phase),
  sunrise: Fight.initialSunrise(),
  sabbathSequence: state.sabbathSequence + 1,
  twilightCleaves: [],
  twilightResolved: false,
  twilightSecond: Null.null,
  midnightCardinalsFirst: Null.null,
  midnightFirst: Null.null,
  midnightSecond: Null.null,
}

let warnMustard = ({state, world}: context): decision<state> => {
  let next = {...state, mustardHits: [], kindlingHits: []}
  switch world.player.role() {
  | None => {state: next, diagnostic: InsufficientEvidence}
  | Some(role) => {
      state: next,
      alerts: [authoredAlert(role == "tank" ? "mustardTethers" : "global.spread", ~options=info)],
    }
  }
}

let mustardDamage: castMatch = {abilityId: Many(["961F", "9620"]), source: "Wicked Thunder"}

let registerMustard = ({state, event}: context) => {
  let action = (event :> ActionExecutions.fields)
  if event.abilityId == "961F" {
    {...state, mustardHits: ActionTargets.register(state.mustardHits, action)}
  } else {
    {...state, kindlingHits: ActionTargets.register(state.kindlingHits, action)}
  }
}

let collectMustard = ({state, event}: context) => {
  let hit = (event :> ActionTargets.fields)
  if event.abilityId == "961F" {
    {...state, mustardHits: ActionTargets.collect(state.mustardHits, hit)}
  } else {
    {...state, kindlingHits: ActionTargets.collect(state.kindlingHits, hit)}
  }
}

let mustardReceivers = (party: array<Fight.partyMember>, hits, playerId) => {
  let members = party->Array.filter(member => member.inParty)
  let identified =
    members->Array.filterMap(member =>
      EncounterActors.playerId(Some(member.id))->Option.map(id => (id, member))
    )
  let ids = identified->Array.map(((id, _)) => id)->Set.fromArray
  if members->Array.length != 8 || ids->Set.size != 8 || !(ids->Set.has(playerId)) {
    None
  } else {
    let receivers =
      identified->Array.filterMap(((id, member)) => hits->Set.has(id) ? None : Some(member))
    receivers->Array.length == 2 ? Some(receivers) : None
  }
}

let warnMustardFollowup = ({state, world}: context): decision<state> => {
  let next = {...state, mustardHits: [], kindlingHits: []}
  let incomplete = {state: next, diagnostic: InsufficientEvidence}
  let mustard = ActionTargets.completePlayers(state.mustardHits)
  let kindling = ActionTargets.completePlayers(state.kindlingHits)
  switch (world.player.id, mustard, kindling) {
  | (Some(id), Some(tanks), Some(spreads)) if tanks->Set.size == 2 && spreads->Set.size == 4 =>
    let hits = tanks->Set.toArray->Array.concat(spreads->Set.toArray)->Set.fromArray
    let roster = world.partyRoster()
    let receivers = roster->Option.flatMap(roster => mustardReceivers(roster.event.party, hits, id))
    if hits->Set.size != 6 || (roster->Option.isSome && receivers->Option.isNone) {
      incomplete
    } else if spreads->Set.has(id) {
      {state: next}
    } else if !(tanks->Set.has(id)) {
      {state: next, alerts: [authoredAlert("mustardGet", ~options=info)]}
    } else {
      let names =
        receivers
        ->Option.getOr([])
        ->Array.filterMap(member => member.name->Null.toOption->Option.filter(name => name != ""))
      if names->Array.length != 2 {
        incomplete
      } else {
        {
          state: next,
          alerts: [
            authoredAlert(
              "mustardPass",
              ~options={...info, values: dict{"to": names->Array.join(", ")}},
            ),
          ],
        }
      }
    }
  | _ => incomplete
  }
}

let warnSpecial = ({state, event}: context): decision<state> => {
  let safe = event.abilityId == "9610" ? "Sides" : "Middle"
  let alert = switch state.twilightSecond->Null.toOption {
  | Some(dir) => authoredAlert("twilightSpecial", ~options={values: dict{"dir": dir, "safe": safe}})
  | None => authoredAlert("special" ++ safe)
  }
  {
    state: {...state, twilightSecond: Null.null, twilightResolved: true, twilightCleaves: []},
    alerts: [alert],
  }
}

let warnConversion = ({state, event}: context): decision<state> =>
  switch conversions->Map.get(event.abilityId) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(effect) =>
    let alerts =
      state.aetherial->Null.toOption->Option.isNone
        ? []
        : [
            authoredAlert(
              "aetherialStored",
              ~options={severity: Info, durationMs: 7000.0, values: dict{"effect": effect}},
            ),
          ]
    {state: {...state, aetherial: Null.make(effect)}, alerts}
  }

let warnThrust = ({state}: context): decision<state> =>
  switch state.aetherial->Null.toOption {
  | Some(effect) => {alerts: [authoredAlert("tail." ++ effect)]}
  | None => {diagnostic: InsufficientEvidence}
  }

let tank = ({world}: context) => world.player.isRole("tank")
let partyJob = ({world}: context) => {
  let job = world.player.job()
  job.kind == "available" &&
    job.definition->Option.mapOr(false, definition =>
      [Some("healer"), Some("dps")]->Array.includes(definition.combatRole)
    )
}
let inCrosstail = ({state}: context) => state.phase == "crosstail"
let warnSword = ({event}: context): decision<state> =>
  switch swordSafe->Map.get(event.abilityId) {
  | Some(safe) => {alerts: [authoredAlert(safe)]}
  | None => {diagnostic: InsufficientEvidence}
  }

let rules = [
  bindAbility({
    id: "wall-phase",
    eventKind: StartsUsing,
    match: {abilityId: Many(["95F2", "9623", "9AB9", "9622"]), source: "Wicked Thunder"},
    condition: advancesPhase,
    updateState: observePhase,
  }),
  bindExecution({
    id: "wall-phase-recovery",
    eventKind: ActionExecution,
    match: {abilityId: Many(["95F2", "9623", "9AB9", "9622"]), source: "Wicked Thunder"},
    condition: advancesPhase,
    updateState: observePhase,
  }),
  onCast("azure-thunder", {abilityId: One("962F"), source: "Wicked Thunder"}, aoe()),
  onCast("wicked-thunder", {abilityId: One("949B"), source: "Wicked Thunder"}, bigAoe()),
  bindAbility({
    id: "mustard-initial",
    eventKind: StartsUsing,
    match: {abilityId: One("961E"), source: "Wicked Thunder"},
    postRun: warnMustard,
  }),
  bindExecution({
    id: "mustard-register",
    eventKind: ActionExecution,
    match: mustardDamage,
    updateState: registerMustard,
  }),
  bindAbility({
    id: "mustard-collect",
    eventKind: ActionEffect,
    match: mustardDamage,
    updateState: collectMustard,
  }),
  bindExecution({
    id: "mustard-followup",
    eventKind: ActionExecution,
    match: {abilityId: One("961F"), source: "Wicked Thunder"},
    delayMs: Fixed(200.0),
    task: {policy: KeepPending, cancelOn: {triggerId: One("mustard-initial")}},
    postRun: warnMustardFollowup,
  }),
  bindAbility({
    id: "wicked-special",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9610", "9612"]), source: "Wicked Thunder"},
    postRun: warnSpecial,
  }),
  bindAbility({
    id: "aetherial-conversion",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9602", "9603", "9604", "9605"]), source: "Wicked Thunder"},
    postRun: warnConversion,
  }),
  bindAbility({
    id: "tail-thrust",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9606", "9607", "9608", "9609"]), source: "Wicked Thunder"},
    postRun: warnThrust,
  }),
  onCast(
    "cross-tail-tank",
    {abilityId: One("95F2"), source: "Wicked Thunder"},
    callout("tankLimitBreak", ~options={severity: Alarm}),
    ~condition=tank,
    ~delayMs=Fixed(3000.0),
  ),
  onCast(
    "cross-tail-party",
    {abilityId: One("95F2"), source: "Wicked Thunder"},
    bigAoe(),
    ~condition=partyJob,
    ~delayMs=Fixed(1000.0),
  ),
  onHeadMarker(
    "wicked-blaze",
    One("013C"),
    callout("global.healerGroups", ~options={severity: Info}),
    ~condition=inCrosstail,
    ~suppressMs=1000.0,
  ),
  onCast(
    "flame-slash",
    {abilityId: One("9614"), source: "Wicked Thunder"},
    callout("global.sides"),
  ),
  onActionExecution(
    "raining-swords-towers",
    {abilityId: One("9614"), source: "Wicked Thunder"},
    callout("swordTowers"),
  ),
  onCast(
    "sword-quiver-raidwide",
    {abilityId: Many(["95F9", "95FA", "95FB"]), source: "Wicked Thunder"},
    bigAoe(),
  ),
  bindAbility({
    id: "sword-quiver-safe",
    eventKind: ActionEffect,
    match: {abilityId: Many(["95F9", "95FA", "95FB"]), source: "Wicked Thunder"},
    postRun: warnSword,
  }),
]
