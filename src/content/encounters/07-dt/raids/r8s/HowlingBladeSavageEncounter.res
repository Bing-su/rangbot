open EncounterDefinition
module Fight = HowlingBladeSavageState
type state = Fight.state
type context = Fight.context
type platformCapture = {remaining: Null.t<int>}
type platformContext = Fight.captured<platformCapture>
let boss = Fight.boss
let info = {severity: Info}
let initialState = Fight.initialState

let advanceWarnings = [
  ("platform", ["quake-iii-6623", "quake-iii-7184", "quake-iii-8387"], 7000.0, "platform"),
  (
    "ultraviolent",
    [
      "ultraviolent-ray-1-6743",
      "ultraviolent-ray-2-7074",
      "ultraviolent-ray-3-8527",
      "ultraviolent-ray-4-9246",
    ],
    8000.0,
    "uvPositions",
  ),
]->Array.flatMap(((name, events, beforeMs, key)) =>
  events->Array.map(eventId =>
    bindTimelineCue({
      id: "cue-" ++ name ++ "-" ++ eventId,
      on: {kind: TimelineCue, eventId: One("fight/platforms/" ++ eventId), beforeMs},
      alert: authoredAlert(key, ~options=info),
    })
  )
)

let bossWarnings = [
  ("windfang-intercard", "A39D", "inIntercards"),
  ("windfang-cardinal", "A39E", "inCardinals"),
  ("stonefang-intercard", "A3A1", "outIntercards"),
  ("stonefang-cardinal", "A3A2", "outCardinals"),
  ("mooncleaver", "A465", "changePlatform"),
]->Array.map(((id, abilityId, key)) =>
  bindAbility({
    id,
    eventKind: StartsUsing,
    match: {abilityId: One(abilityId), source: boss},
    alert: authoredAlert(key, ~options=info),
  })
)

let enterTwo = ({state}: context) => {
  ...state,
  phase: "two",
  platforms: Null.make(state.platforms->Null.toOption->Option.getOr(5)),
  purgeTarget: Null.null,
}
let inChampion = ({state}: context) => state.phase == "champion"
let endCircuit = ({state}: context) => {...state, phase: "two", beams: [], barrage: [], uv: false}
let havocDelay = ({event}: context) => ReactionTiming.remaining(event.castTimeMs, 2000.0)
let inTwo = ({state}: context) => state.phase == "two"

let warnPurge = ({event, state}: context): decision<state> =>
  switch state.purgeTarget->Null.toOption {
  | None => {state: {...state, purgeTarget: Null.make(event.target)}}
  | Some(first) => {
      state: {...state, purgeTarget: Null.null},
      alerts: [
        authoredAlert(
          "purge",
          ~options={...info, values: dict{"first": first, "second": event.target}},
        ),
      ],
    }
  }

let anyTether = ({event, world}: context) =>
  world.player.matches(event.targetId) || world.player.matches(event.sourceId)
let warnWolf = ({event}: context): decision<state> => {
  alerts: [authoredAlert(event.id == "013E" ? "farTether" : "closeTether", ~options=info)],
}

let platformsLeft = ({state}: context) => state.platforms->Null.toOption != Some(0)
let platformsLeftForNotice = ({state}: platformContext) => state.platforms->Null.toOption != Some(0)
let rememberEight = ({state, event}: context) =>
  if event.abilityId == "AA02" {
    {...state, platforms: Null.make(state.platforms->Null.toOption->Option.getOr(5))}
  } else {
    state
  }

let countPlatforms = ({state, event, world}: context) => {
  let remaining = state.platforms->Null.toOption
  let platforms = if event.abilityId == "AA0A" {
    Null.make(Math.Int.min(remaining->Option.getOr(4), 4))
  } else {
    let observed = switch remaining {
    | Some(remaining) => Some(remaining)
    | None => world.combatStart()->Option.map(_ => 5)
    }
    observed->Option.map(count => Math.Int.max(0, count - 1))->Null.fromOption
  }
  {...state, platforms}
}

let capturePlatforms = ({state}: platformContext): platformCapture => {remaining: state.platforms}
let platformDelay = ({event}: platformContext) => event.castTimeMs
let warnPlatform = ({capture}: platformContext): decision<state> => {
  let alert = switch capture.remaining->Null.toOption {
  | None => authoredAlert("unknownPlatform", ~options=info)
  | Some(1) => authoredAlert("finalPlatform", ~options=info)
  | Some(remaining) =>
    authoredAlert("numberedPlatform", ~options=info)->withValues(
      dict{"number": Numeric(Int.toFloat(5 - remaining))},
    )
  }
  {alerts: [alert]}
}

let rules =
  HowlingBladeSavageOpening.rules
  ->Array.concat(HowlingBladeSavageWolves.rules)
  ->Array.concat(HowlingBladeSavagePlatforms.rules)
  ->Array.concat(advanceWarnings)
  ->Array.concat([
    bindTimelineCue({
      id: "cue-mooncleaver",
      on: {kind: TimelineCue, eventId: One("fight/platforms/mooncleaver-7266"), beforeMs: 7000.0},
      alert: authoredAlert("baitMooncleaver", ~options=info),
    }),
    bindTimelineCue({
      id: "cue-howling-eight",
      on: {kind: TimelineCue, eventId: One("fight/platforms/ultraviolent-ray-4-9246")},
      alert: authoredAlert("eightPosition", ~options=info),
    }),
  ])
  ->Array.concat(bossWarnings)
  ->Array.concat([
    bindAbility({
      id: "phase-two",
      eventKind: ActionEffect,
      match: {abilityId: One("A82D"), source: boss},
      updateState: enterTwo,
    }),
    bindAbility({
      id: "circuit-end",
      eventKind: ActionEffect,
      match: {abilityId: One("A45A"), source: boss},
      condition: inChampion,
      updateState: endCircuit,
    }),
    onCast("heavy-raidwide", {abilityId: Many(["A3DA", "A3B2"]), source: boss}, bigAoe()),
    onCast(
      "ravenous-saber",
      {abilityId: One("A749"), source: boss},
      bigAoe(~options={durationMs: 7000.0}, ()),
    ),
    onCast("titanic-pursuit", {abilityId: One("A3C7"), source: boss}, aoe()),
    bindAbility({
      id: "aero",
      eventKind: StartsUsing,
      match: {abilityId: One("A3B7"), source: boss},
      suppressMs: Fixed(16000.0),
      response: knockback(),
    }),
    bindAbility({
      id: "tracking-tremors",
      eventKind: StartsUsing,
      match: {abilityId: One("A3B9"), source: boss},
      alert: authoredAlert("stackEight", ~options={...info, durationMs: 9000.0}),
    }),
    bindMarker({
      id: "great-divide",
      eventKind: HeadMarker,
      match: {markerId: One("0256")},
      response: sharedTankBuster(),
    }),
    bindAbility({
      id: "howling-havoc",
      eventKind: StartsUsing,
      match: {abilityId: One("A3DD"), source: "Wolf of Stone"},
      delayMs: Computed(havocDelay),
      response: aoe(),
    }),
    bindAbility({
      id: "shadowchase-rotate",
      eventKind: StartsUsing,
      match: {abilityId: One("A3BD"), source: boss},
      delayMs: Computed(Fight.castDuration),
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("rotate", ~options=info),
    }),
    bindAbility({
      id: "weal-of-stone",
      eventKind: StartsUsing,
      match: {abilityId: One("A78E"), source: "Wolf of Stone"},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("lines"),
    }),
    bindAbility({
      id: "quake",
      eventKind: StartsUsing,
      match: {abilityId: One("A45A"), source: boss},
      alert: authoredAlert("global.healerGroups"),
    }),
    onCast("twinbite", {abilityId: One("A4CD"), source: boss}, tankBuster({})),
    bindMarker({
      id: "elemental-purge",
      eventKind: HeadMarker,
      match: {markerId: One("0017")},
      condition: inTwo,
      postRun: warnPurge,
    }),
    bindTether({
      id: "lone-wolf",
      eventKind: Tether,
      match: {id: Many(["013E", "013D"])},
      condition: anyTether,
      postRun: warnWolf,
    }),
    bindAbility({
      id: "howling-eight",
      eventKind: StartsUsing,
      match: {abilityId: Many(["AA02", "A494"]), source: boss},
      condition: platformsLeft,
      updateState: rememberEight,
      alert: authoredAlert("stackEight", ~options={...info, durationMs: 15000.0}),
    }),
    bindAbility({
      id: "platform-count",
      eventKind: StartsUsing,
      match: {abilityId: Many(["AA0A", "A49C"]), source: boss},
      updateState: countPlatforms,
    }),
    bindPositionCast({
      id: "enrage-platform-change",
      eventKind: StartsUsing,
      match: {abilityId: Many(["AA0A", "A49C"]), source: boss},
      condition: platformsLeftForNotice,
      capture: capturePlatforms,
      delayMs: Computed(platformDelay),
      postRun: warnPlatform,
    }),
  ])

let encounter = define({
  id: "dt-raid-r8s",
  zoneId: Zone("4EF"),
  resetOn: [actorControlReset(One("4000000F"))],
  initialState,
  triggers: rules,
})
