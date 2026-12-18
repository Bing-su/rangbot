open EncounterDefinition
module Data = GolbezExtremeState

type player = ActorView.t
type actor = {id: option<string>}
type world = {player: player, actor: option<string> => actor}
type targeted = {event: targetEvent, world: world}
type marker = {markerId: string, targetId: string}
type descent = {state: Data.state, event: marker, world: world}

let boss = Data.boss
let cast = castFrom(boss)
let info = {severity: Info}
let flamesOfEventide =
  ["opening", "first-descent", "first-gale", "second-descent"]->Array.flatMap(step => [
    "fight/" ++ step ++ "/flames-of-eventide-warning",
    "fight/" ++ step ++ "/shadow/out/flames-of-eventide-warning",
    "fight/" ++ step ++ "/shadow/in/flames-of-eventide-warning",
  ])

let opening = (shadow: Null.t<Data.shadow>) =>
  switch shadow->Null.toOption {
  | Some(Stack) => "backFrontStack"
  | Some(Spread) => "backFrontSpread"
  | None => "backThenFront"
  }

let next = (shadow: Null.t<Data.shadow>) =>
  switch shadow->Null.toOption {
  | Some(Stack) => "frontStack"
  | Some(Spread) => "frontSpread"
  | None => "front"
  }

let dragonDescent = ({state, event, world}: descent): decision<Data.state> =>
  switch world.actor(Some(event.targetId)).id {
  | Some(id) if !(state.descentTargets->Array.includes(id)) =>
    let targets = state.descentTargets->Array.concat([id])
    let knockback = event.markerId == "01DA"
    let onYou = world.player.matches(Some(id))
    let alerts = if onYou {
      let key = knockback ? "knockbackOnYou" : "flareOnYou"
      let severity = knockback ? Alarm : Alert
      [authoredAlert(key, ~options={severity: severity})]
    } else {
      []
    }
    let finished = targets->Array.length == 3
    if finished && !(targets->Array.some(id => world.player.matches(Some(id)))) {
      alerts->Array.push(authoredAlert("getTower", ~options=info))
    }
    {state: {...state, descentTargets: finished ? [] : targets}, alerts}
  | _ => {}
  }

let openingRules = [
  bindTimelineCue({
    id: "flames-of-eventide",
    eventId: Many(flamesOfEventide),
    suppressMs: 5000.0,
    alert: tankCleaveCue(),
  }),
  bindCountedEffect({
    id: "flames-of-eventide-swap",
    eventKind: GainsEffect,
    match: {effectId: One("DF5"), count: One("01")},
    condition: ({event, world}: targeted) =>
      !world.player.matches(Some(event.targetId)) && Responses.tankOrBlueMage(world.player),
    suppressMs: Fixed(10000.0),
    alert: authoredAlert("global.tankSwap"),
  }),
]

let rules = [
  cast("lingering-spark-bait", One("8468"), callout("baitCircles")),
  onCast(
    "lingering-spark-move",
    {abilityId: One("846A"), source: boss},
    moveAway(),
    ~suppressMs=3000.0,
  ),
  cast("blade", One("86DB"), callout("backThenFront", ~options={durationMs: 4000.0})),
  onActionExecution(
    "blade-followup",
    {abilityId: One("86DB"), source: boss},
    callout("front", ~options=info),
    ~suppressMs=5000.0,
  ),
  bindAbility({
    id: "phases-of-the-shadow",
    eventKind: StartsUsing,
    match: {abilityId: One("86E7"), source: boss},
    postRun: ({state}: Data.context) => {
      alerts: [authoredAlert(opening(state.shadow), ~options={durationMs: 4000.0})],
    },
  }),
  bindAbility({
    id: "shadow-followup",
    eventKind: ActionEffect,
    match: {abilityId: One("86E7"), source: boss},
    suppressMs: Fixed(5000.0),
    postRun: ({state}: Data.context) => {
      state: {...state, shadow: Null.null},
      alerts: [authoredAlert(next(state.shadow), ~options=info)],
    },
  }),
  onActionExecution(
    "rising-ring",
    {abilityId: One("86ED"), source: boss},
    callout("spreadOut", ~options=info),
    ~suppressMs=5000.0,
  ),
  cast("binding-cold", One("84B3"), callout("global.bleedAoe", ~options=info)),
  cast("void-meteor", One("84AD"), callout("tankBusters")),
  cast("black-fang", One("8471"), bigAoe()),
  onCast(
    "abyssal-quasar",
    {abilityId: One("84AB"), source: boss},
    callout("partnerStack"),
    ~suppressMs=3000.0,
  ),
  cast("eventide-triad", One("8480"), callout("rolePositions")),
  onCast(
    "eventide-fall",
    {abilityId: One("8485"), source: boss},
    callout("global.healerGroups"),
    ~suppressMs=3000.0,
  ),
  bindAbility({
    id: "azdajas-shadow",
    eventKind: StartsUsing,
    match: {abilityId: Many(["8478", "8479"]), source: boss},
    postRun: ({state, event}: Data.castContext) => {
      let out = event.abilityId == "8478"
      {
        state: {...state, shadow: Null.make(out ? Data.Stack : Data.Spread)},
        alerts: [authoredAlert(out ? "outLater" : "inLater", ~options=info)],
      }
    },
  }),
  bindMarker({
    id: "dragon-descent",
    eventKind: HeadMarker,
    match: {markerId: Many(["01D9", "01DA"])},
    postRun: dragonDescent,
  }),
  bindAbility({
    id: "dragon-descent-resolution",
    eventKind: ActionEffect,
    match: {abilityId: One("8498"), source: "Shadow Dragon"},
    updateState: ({state}: Data.context) => {...state, descentTargets: []},
  }),
]

let encounter = define({
  id: "ew-trial-golbez-ex",
  zoneId: Zone("475"),
  initialState: Data.initialState,
  triggers: openingRules->Array.concat(GolbezExtremeGale.rules)->Array.concat(rules),
})
