open EncounterDefinition
module Fight = WickedThunderSavageState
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
  let next = {...state, mustardTargets: [], kindlingTargets: []}
  switch world.player.role() {
  | None => {state: next, diagnostic: InsufficientEvidence}
  | Some(role) => {
      state: next,
      alerts: [authoredAlert(role == "tank" ? "mustardTethers" : "global.spread", ~options=info)],
    }
  }
}

let collectMustard = ({state, event, world}: context) =>
  switch world.actor(Some(event.targetId)).id {
  | None => state
  | Some(id) =>
    if event.abilityId == "961F" {
      state.mustardTargets->Array.includes(id)
        ? state
        : {...state, mustardTargets: state.mustardTargets->Array.concat([id])}
    } else if state.kindlingTargets->Array.includes(id) {
      state
    } else {
      {...state, kindlingTargets: state.kindlingTargets->Array.concat([id])}
    }
  }

let warnMustardFollowup = ({state, world}: context): decision<state> => {
  let next = {...state, mustardTargets: [], kindlingTargets: []}
  let hits = state.mustardTargets->Array.concat(state.kindlingTargets)
  let incomplete = {state: next, diagnostic: InsufficientEvidence}

  // Six distinct hits establish the two eligible receivers.
  if (
    world.player.id->Option.isNone ||
    state.mustardTargets->Array.length != 2 ||
    state.kindlingTargets->Array.length != 4 ||
    hits->Set.fromArray->Set.size != 6
  ) {
    incomplete
  } else if state.kindlingTargets->Array.some(id => world.player.matches(Some(id))) {
    {state: next}
  } else if !(state.mustardTargets->Array.some(id => world.player.matches(Some(id)))) {
    {state: next, alerts: [authoredAlert("mustardGet", ~options=info)]}
  } else {
    let party = world.partyRoster()->Option.mapOr([], roster => roster.event.party)
    let distinct =
      party->Array.map(member => world.actor(Some(member.id)).id)->Set.fromArray->Set.size
    if party->Array.length != 8 || distinct != 8 {
      incomplete
    } else {
      let receivers = party->Array.filter(member => {
        let actor = world.actor(Some(member.id))
        !(hits->Array.some(target => actor.matches(target)))
      })
      let names =
        receivers->Array.filterMap(member =>
          member.name->Null.toOption->Option.filter(name => name != "")
        )
      if receivers->Array.length != 2 || names->Array.length != 2 {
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
  bindAbility({
    id: "wall-phase-recovery",
    eventKind: ActionEffect,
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
  bindAbility({
    id: "mustard-collect",
    eventKind: ActionEffect,
    match: {abilityId: Many(["961F", "9620"]), source: "Wicked Thunder"},
    updateState: collectMustard,
  }),
  bindAbility({
    id: "mustard-followup",
    eventKind: ActionEffect,
    match: {abilityId: One("961F"), source: "Wicked Thunder"},
    delayMs: Fixed(200.0),
    suppressMs: Fixed(1000.0),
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
  bindAbility({
    id: "cross-tail-tank",
    eventKind: StartsUsing,
    match: {abilityId: One("95F2"), source: "Wicked Thunder"},
    condition: tank,
    delayMs: Fixed(3000.0),
    alert: authoredAlert("tankLimitBreak", ~options={severity: Alarm}),
  }),
  bindAbility({
    id: "cross-tail-party",
    eventKind: StartsUsing,
    match: {abilityId: One("95F2"), source: "Wicked Thunder"},
    condition: partyJob,
    delayMs: Fixed(1000.0),
    response: bigAoe(),
  }),
  bindMarker({
    id: "wicked-blaze",
    eventKind: HeadMarker,
    match: {markerId: One("013C")},
    condition: inCrosstail,
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("global.healerGroups", ~options={severity: Info}),
  }),
  bindAbility({
    id: "flame-slash",
    eventKind: StartsUsing,
    match: {abilityId: One("9614"), source: "Wicked Thunder"},
    alert: authoredAlert("global.sides"),
  }),
  bindAbility({
    id: "raining-swords-towers",
    eventKind: ActionEffect,
    match: {abilityId: One("9614"), source: "Wicked Thunder"},
    alert: authoredAlert("swordTowers"),
  }),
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
