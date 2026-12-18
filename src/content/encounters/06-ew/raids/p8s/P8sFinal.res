open EncounterDefinition
module Fight = P8sState
type state = Fight.state
type context = Fight.context
type namedTarget = Fight.namedTarget
let source = Fight.source
let initialState = Fight.initialState
let executionKey = Fight.executionKey
let personal = Fight.personal

let dominionHit: executionMatch = {abilityId: One("79DB"), source}
let tyrantsFire: executionMatch = {abilityId: One("75F0"), source}

let towerPartners = ({state, world}: context, hit) =>
  if hit {
    state.deformation->Array.filter(target => !world.player.matches(target.id))
  } else {
    let party =
      world.partyRoster()->Option.mapOr([], roster =>
        roster.event.party->Array.filter(member => member.inParty)
      )
    if party->Array.length != 8 || state.deformation->Array.length != 4 {
      []
    } else {
      let hitIds = Set.fromArray(state.deformation->Array.map(target => target.id))
      party->Array.filterMap(member =>
        switch member.name->Null.toOption {
        | Some(name) if !world.player.matches(member.id) && !(hitIds->Set.has(member.id)) =>
          Some({P8sState.id: member.id, name})
        | _ => None
        }
      )
    }
  }

let towerReminder = (context: context, hit) => {
  let {world} = context
  let wave = hit ? "second" : "first"
  let options: calloutOptions = {severity: hit ? Info : Alert, durationMs: hit ? 10000.0 : 5000.0}
  let possible = towerPartners(context, hit)
  let partners = switch world.player.role() {
  | None => []
  | Some(role) =>
    possible->Array.filter(partner =>
      switch world.actor(partner.id).role() {
      | Some(other) => (other == "dps") == (role == "dps")
      | None => false
      }
    )
  }
  let prefix = "tower." ++ wave
  switch partners {
  | [partner] =>
    authoredAlert(prefix ++ "-partner", ~options={...options, values: dict{"player": partner.name}})
  | _ =>
    switch (possible->Array.get(0), possible->Array.get(1), possible->Array.get(2)) {
    | (Some(first), Some(second), Some(third)) =>
      authoredAlert(
        prefix ++ "-multiple",
        ~options={
          ...options,
          values: dict{"player1": first.name, "player2": second.name, "player3": third.name},
        },
      )
    | _ => authoredAlert(prefix ++ "-unknown", ~options)
    }
  }
}

let beforeFinal = ({state}: context) => !state.final
let startFinal = (_: context) => {...initialState(), final: true}
let resetWaves = ({state}: context) => {...state, fireExecutions: [], tower: Null.null, flare: 0}
let numberValues = value => dict{"num": Numeric(Int.toFloat(value))}

let countFire = ({state, event}: context): decision<state> => {
  let fireExecutions = NumberedHits.record(state.fireExecutions, executionKey(event))
  let alert =
    silentAlert("number", {severity: Info, durationMs: 2000.0})->withValues(
      numberValues(fireExecutions->Array.length),
    )
  {state: {...state, fireExecutions}, alerts: [alert]}
}

let warnFire = ({state, event}: context): decision<state> => {
  switch NumberedHits.claimPersonal(state.fireExecutions, executionKey(event)) {
  | None => {}
  | Some((fireExecutions, num)) =>
    let alert =
      authoredAlert("number", ~options={durationMs: 7900.0})->withValues(numberValues(num))
    {state: {...state, fireExecutions, tower: Null.make(num)}, alerts: [alert]}
  }
}

let warnTower = ({state}: context): decision<state> => {
  let num = state.flare + 1
  let alerts =
    state.tower->Null.toOption == Some(num)
      ? [authoredAlert("soakTower")->withValues(numberValues(num))]
      : []
  {state: {...state, flare: num}, alerts}
}

let startDominion = ({state}: context) => {...state, deformation: [], dominion: true}
let newDeformation = ({state, event}: context) =>
  state.dominion && !(state.deformation->Array.some(target => target.id == event.targetId))
let rememberDeformation = ({state, event}: context) => {
  let target: namedTarget = {id: event.targetId, name: event.target}
  {...state, deformation: state.deformation->Array.concat([target])}
}
let inDominion = ({state}: context) => state.dominion
let warnDeformation = (context: context): decision<state> => {
  let {state, world} = context
  let hit = state.deformation->Array.some(target => world.player.matches(target.id))
  let alerts = hit || state.deformation->Array.length == 4 ? [towerReminder(context, hit)] : []
  {state: {...state, dominion: false}, alerts}
}

let rules =
  [
    bindAbility({
      id: "final-cast",
      eventKind: StartsUsing,
      match: {abilityId: Many(["79DF", "79AC", "75ED", "79D9"]), source},
      condition: beforeFinal,
      updateState: startFinal,
    }),
    bindExecution({
      id: "final-recovery",
      eventKind: ActionExecution,
      match: {abilityId: Many(["72C2", "75ED"]), source},
      condition: beforeFinal,
      updateState: startFinal,
    }),
    onCast(
      "aioniopyr",
      {abilityId: One("79DF"), source},
      callout("global.bleedAoe", ~options=info),
    ),
    onCast("unholy-darkness", {abilityId: One("79DD"), source}, callout("splitBusters")),
  ]
  ->Array.concat(P8sAlignment.rules)
  ->Array.concat(P8sConcepts.rules)
  ->Array.concat([
    bindAbility({
      id: "limitless-desolation",
      eventKind: StartsUsing,
      match: {abilityId: One("75ED"), source},
      updateState: resetWaves,
      response: spread(~options={severity: Alert}, ()),
    }),
    bindExecution({
      id: "tyrant-fire-wave",
      eventKind: ActionExecution,
      match: tyrantsFire,
      postRun: countFire,
    }),
    bindAbility({
      id: "tyrant-fire-personal",
      eventKind: ActionEffect,
      match: asCastMatch(tyrantsFire),
      condition: personal,
      postRun: warnFire,
    }),
    bindAbility({
      id: "tyrant-flare-towers",
      eventKind: StartsUsing,
      match: {abilityId: One("7A88"), source},
      suppressMs: Fixed(1000.0),
      postRun: warnTower,
    }),
    bindAbility({
      id: "dominion",
      eventKind: StartsUsing,
      match: {abilityId: One("79D9"), source},
      updateState: startDominion,
      response: spread(~options={severity: Alert}, ()),
    }),
    bindAbility({
      id: "deformation-collect",
      eventKind: ActionEffect,
      match: asCastMatch(dominionHit),
      condition: newDeformation,
      updateState: rememberDeformation,
    }),
    bindExecution({
      id: "deformation-waves",
      eventKind: ActionExecution,
      match: dominionHit,
      condition: inDominion,
      delayMs: Fixed(500.0),
      suppressMs: Fixed(1000.0),
      postRun: warnDeformation,
    }),
    onCast("aionagonia", {abilityId: One("7A22"), source}, callout("bigBleed")),
  ])
