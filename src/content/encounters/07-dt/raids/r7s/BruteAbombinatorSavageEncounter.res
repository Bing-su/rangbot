open EncounterDefinition

type weapons = {sword: string, resolved: bool}
type state = {
  hits: Null.t<int>,
  seeds: array<string>,
  stone: Null.t<string>,
  pairedPhase: Null.t<string>,
  pairedWeapons: Null.t<weapons>,
}
type event = {
  abilityId: string,
  targetId: string,
  target: string,
  location: string,
  castTimeMs: float,
}
type jobDefinition = {category: option<string>}
type job = {kind: string, definition: option<jobDefinition>}
type player = {matches: string => bool, role: unit => option<string>, job: unit => job}
type world = {player: player, combatStart: unit => option<PositionEvidence.combatStart>}
type context = {state: state, event: event, world: world}

let boss = "Brute Abombinator"
let info = {severity: Info}
let initialState = () => {
  hits: Null.null,
  seeds: [],
  stone: Null.null,
  pairedPhase: Null.null,
  pairedWeapons: Null.null,
}
let pollen = ["05", "09", "0D", "11", "15", "19", "1D", "21"]
let pollenNE = ["05", "09", "15", "19"]

let simple = [
  ("quarry", "A575", "quarry", Info),
  ("glower", "A94C", "glower", Alert),
  ("demolition", "A596", "tethers", Info),
  ("slaminator", "A5AE", "tower", Info),
  ("lariat-right", "A5A8", "lariatRight", Alert),
  ("lariat-left", "A5AA", "lariatLeft", Alert),
  ("powerslam", "A59E", "global.bigAoe", Alert),
]->Array.map(((id, abilityId, key, severity)) =>
  bindAbility({
    id,
    eventKind: StartsUsing,
    match: {abilityId: One(abilityId), source: boss},
    alert: authoredAlert(key, ~options={severity: severity}),
  })
)

let observeLaterWeapons = ({state}: context) => {
  ...state,
  pairedPhase: Null.make("later"),
  hits: Null.make(8),
}
let observeFirstWeapons = ({state}: context) => {
  ...state,
  hits: Null.make(Math.Int.max(7, state.hits->Null.toOption->Option.getOr(7))),
  pairedPhase: Null.make(state.pairedPhase->Null.toOption->Option.getOr("first")),
}

let warnImpact = ({state, world}: context): decision<state> => {
  let hits = switch state.hits->Null.toOption {
  | Some(hits) => Some(hits)
  | None => world.combatStart()->Option.map(_ => 6)
  }
  let alert = switch hits {
  | None => authoredAlert("global.aoe", ~options=info)
  | Some(hits) =>
    authoredAlert("brutal", ~options=info)->withValues(dict{"count": Numeric(Int.toFloat(hits))})
  }
  {
    state: {...state, hits: hits->Option.map(value => Math.Int.min(value + 1, 8))->Null.fromOption},
    alerts: [alert],
  }
}

let warnStoneringer = ({state, event}: context): decision<state> => {
  let stone = event.abilityId == "A55D" || event.abilityId == "A57F" ? "Out" : "In"
  let later = event.abilityId == "A57F" || event.abilityId == "A580"
  let key = (later ? "later" : "move") ++ stone
  {
    state: {...state, stone: Null.make(stone)},
    alerts: [authoredAlert(key, ~options={...info, durationMs: event.castTimeMs +. 10000.0})],
  }
}

let warnSmash = ({event, state, world}: context): decision<state> => {
  let stone = state.stone->Null.toOption->Option.getOr("Unknown")
  let durationMs = event.castTimeMs +. 2000.0
  let alert = switch world.player.role() {
  | None => authoredAlert("smashUnknown", ~options={durationMs, values: dict{"stone": stone}})
  | Some(role) =>
    let tank = role == "tank"
    let inside = tank == (event.abilityId == "A55F")
    let key = tank ? "smashTank" : "smashParty"
    authoredAlert(
      key,
      ~options={durationMs, values: dict{"stone": stone, "move": inside ? "In" : "Out"}},
    )
  }
  {state: {...state, stone: Null.null}, alerts: [alert]}
}

let warnPollen = ({event}: context): decision<state> => {
  alerts: [
    authoredAlert(
      pollenNE->Array.includes(event.location) ? "pollenNE" : "pollenNW",
      ~options=info,
    ),
  ],
}
let personal = ({event, world}: context) => world.player.matches(event.targetId)
let newSeed = ({event, state}: context) => !(state.seeds->Array.includes(event.targetId))
let warnSeed = (context: context): decision<state> => {
  let {event, state, world} = context
  let seeds = state.seeds->Array.concat([event.targetId])
  let complete = seeds->Array.length == 4
  let next = {...state, seeds: complete ? [] : seeds}
  if personal(context) {
    {state: next, alerts: [authoredAlert("seed", ~options=info)]}
  } else if complete && !(seeds->Array.some(id => world.player.matches(id))) {
    {state: next, alerts: [authoredAlert("puddles")]}
  } else {
    {state: next}
  }
}
let hasSeeds = ({state}: context) => state.seeds->Array.length > 0
let clearSeeds = ({state}: context) => {...state, seeds: []}
let earlyImpact = ({state}: context) =>
  state.hits->Null.toOption->Option.mapOr(false, hits => hits < 8)

let warnExplosion = ({event}: context): decision<state> => {
  alerts: [authoredAlert("explosion", ~options={durationMs: event.castTimeMs +. 5000.0})],
}
let targetName = ({event}: context) => dict{"target": event.target}
let warnNeo = ({event}: context): decision<state> => {
  alerts: [
    authoredAlert("neo", ~options={durationMs: event.castTimeMs, countdownMs: event.castTimeMs}),
  ],
}

let warnSwing = ({state, event}: context): decision<state> => {
  let inside = event.abilityId == "A593" || event.abilityId == "A5A5"
  let wall = inside ? "wallIn" : "wallOut"
  let weapons = state.pairedWeapons->Null.toOption
  let pairedWeapons = weapons->Option.map(weapons => {...weapons, resolved: true})->Null.fromOption
  let next = {...state, stone: Null.null, pairedWeapons}
  let first = state.pairedPhase->Null.toOption == Some("first")
  let key = switch weapons {
  | _ if event.abilityId == "A592" || event.abilityId == "A593" => wall
  | None => wall
  | Some(weapons) if weapons.resolved => first ? wall ++ ".spread" : wall
  | Some(weapons) =>
    let side = inside == (weapons.sword == "left") ? "left" : "right"
    let followup = first ? "raidwide" : "lariat"
    wall ++ "." ++ followup ++ "." ++ side
  }
  {state: next, alerts: [authoredAlert(key)]}
}

let warnFlare = context => {alerts: [authoredAlert(personal(context) ? "flare" : "avoidFlare")]}

let rememberPaired = ({event, state}: context) => {
  let resolved =
    state.pairedWeapons->Null.toOption->Option.mapOr(false, weapons => weapons.resolved)
  let sword = event.abilityId == "A5A0" ? "left" : "right"
  // Every paired-weapon sequence follows the seven-hit Brutal Impact.
  {
    ...state,
    hits: Null.make(8),
    pairedPhase: resolved ? Null.make("later") : state.pairedPhase,
    pairedWeapons: Null.make({sword, resolved: false}),
  }
}

let rangedOrHealer = ({world}: context) => {
  let job = world.player.job()
  job.kind == "available" &&
    job.definition->Option.mapOr(false, definition =>
      [Some("healer"), Some("physicalRanged"), Some("magicalRanged")]->Array.includes(
        definition.category,
      )
    )
}

let rules = simple->Array.concat([
  bindAbility({
    id: "brutal-impact",
    eventKind: StartsUsing,
    match: {abilityId: One("A55B"), source: boss},
    postRun: warnImpact,
  }),
  bindAbility({
    id: "first-weapons-cast",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A57C", "A59E"]), source: boss},
    updateState: observeFirstWeapons,
  }),
  bindAbility({
    id: "brutal-impact-recovery",
    eventKind: ActionEffect,
    match: {abilityId: Many(["A57C", "A59E"]), source: boss},
    updateState: observeFirstWeapons,
  }),
  bindAbility({
    id: "later-weapons-cast",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A5B0", "A90A"]), source: boss},
    updateState: observeLaterWeapons,
  }),
  bindAbility({
    id: "later-weapons-action",
    eventKind: ActionEffect,
    match: {abilityId: Many(["A5B0", "A90A"]), source: boss},
    updateState: observeLaterWeapons,
  }),
  bindAbility({
    id: "stoneringer",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A55D", "A55E", "A57F", "A580"]), source: boss},
    postRun: warnStoneringer,
  }),
  bindAbility({
    id: "smash",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A55F", "A560"]), source: boss},
    postRun: warnSmash,
  }),
  bindMapEffect({
    id: "pollen",
    eventKind: MapEffect,
    match: {location: Many(pollen), flags: One("00020001")},
    postRun: warnPollen,
  }),
  bindAbility({
    id: "sinister-seeds",
    eventKind: StartsUsing,
    match: {abilityId: One("A56E"), source: boss},
    condition: newSeed,
    postRun: warnSeed,
  }),
  bindAbility({
    id: "sinister-seeds-resolved",
    eventKind: ActionEffect,
    match: {abilityId: One("A56E"), source: boss},
    condition: hasSeeds,
    updateState: clearSeeds,
  }),
  bindAbility({
    id: "impact",
    eventKind: ActionEffect,
    match: {abilityId: One("A56E"), source: boss},
    condition: earlyImpact,
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("global.healerGroups"),
  }),
  bindAbility({
    id: "explosion",
    eventKind: StartsUsing,
    match: {abilityId: One("A576"), source: boss},
    suppressMs: Fixed(10000.0),
    postRun: warnExplosion,
  }),
  bindMarker({
    id: "pulp",
    eventKind: HeadMarker,
    match: {markerId: One("00A1")},
    alert: authoredAlert("pulp", ~options=info),
    resolve: targetName,
  }),
  bindAbility({
    id: "neo-bombarian",
    eventKind: StartsUsing,
    match: {abilityId: One("A57C"), source: boss},
    postRun: warnNeo,
  }),
  bindAbility({
    id: "brutish-swing",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A592", "A593", "A5A3", "A5A5"]), source: boss},
    postRun: warnSwing,
  }),
  onCast("revenge-of-the-vines", {abilityId: One("A587"), source: boss}, bigAoe()),
  bindTether({
    id: "thorny-tether",
    eventKind: Tether,
    match: {id: One("0152")},
    alert: authoredAlert("tankTether", ~options=info),
    resolve: targetName,
  }),
  bindMarker({
    id: "flare",
    eventKind: HeadMarker,
    match: {markerId: One("0147")},
    postRun: warnFlare,
  }),
  bindAbility({
    id: "strange-seeds",
    eventKind: StartsUsing,
    match: {abilityId: One("A598"), source: boss},
    condition: personal,
    alert: authoredAlert("seed"),
  }),
  bindAbility({
    id: "tendrils",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A599", "A59A", "A59C", "A59D"]), source: boss},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("tendrils", ~options=info),
  }),
  bindAbility({
    id: "killer-seeds",
    eventKind: StartsUsing,
    match: {abilityId: One("A59B"), source: boss},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("global.stackWithPartner"),
  }),
  bindAbility({
    id: "paired-stoneringer",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A5A0", "A5A1"]), source: boss},
    updateState: rememberPaired,
  }),
  bindAbility({
    id: "debris",
    eventKind: StartsUsing,
    match: {abilityId: One("A5B0"), source: boss},
    condition: rangedOrHealer,
    alert: authoredAlert("tethers", ~options=info),
  }),
])

let encounter = define({
  id: "dt-raid-r7s",
  zoneId: Zone("4ED"),
  resetOn: [actorControlReset(One("4000000F"))],
  initialState,
  triggers: rules,
})
