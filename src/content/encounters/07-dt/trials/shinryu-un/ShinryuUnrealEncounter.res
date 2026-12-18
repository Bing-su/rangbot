open EncounterDefinition

type state = {phase: int, wingCalled: bool, firstShaker: Null.t<string>}
type stateContext = {state: state}
type ability = {abilityId: string}
type abilityContext = {event: ability, state: state}
type castTarget = {targetId: string, target: string}
type player = {matches: string => bool, isRole: string => bool}
type world = {player: player}
type targetingContext = {event: castTarget, world: world}
type markerContext = {state: state, event: targetEvent, world: world}
type coordinate = CompassGeometry.logCoordinate
type snapshot = {x: coordinate, y: coordinate}
type snapshotEvent = {sourceSnapshot: snapshot}
type snapshotContext = {event: snapshotEvent}
external asTargetWorld: world => targetWorld = "%identity"

let source = "Shinryu"
let cast = castFrom(source)
let info = {severity: Info}
let alarm = {severity: Alarm}
let phases = matchAbility([("C43A", 1), ("C443", 2), ("C440", 3), ("C47B", 4)])
let levinbolt: castMatch = {
  abilityId: Many(["C446", "C482", "C486"]),
  source: "Right Wing",
  target: "Right Wing",
}

let observePhase = ({state, event}: abilityContext) =>
  switch phases.get(event.abilityId) {
  | Some(phase) if phase > state.phase => {...state, phase, firstShaker: Null.null}
  | _ => state
  }

let personal = (event, world) =>
  isTarget({event: {targetId: event.targetId}, world: asTargetWorld(world)})

let akhMorn = ({event, world}: targetingContext): decision<state> => {
  let alert = if personal(event, world) {
    authoredAlert("akhMornOnYou")
  } else if world.player.isRole("tank") {
    authoredAlert("akhMornOn", ~options={values: dict{"player": event.target}})
  } else {
    authoredAlert("akhRhaiSpreadAndMove", ~options=info)
  }
  {alerts: [alert]}
}

let icicle = ({event}: snapshotContext): decision<state> => {
  let {x, y} = event.sourceSnapshot
  switch (x, y) {
  | (Measured(x), Measured(y)) if Math.round(x) == -30.0 =>
    switch Math.round(y) {
    | -15.0 => {alerts: [authoredAlert("leanWest", ~options=alarm)]}
    | -25.0 => {alerts: [authoredAlert("leanEast", ~options=alarm)]}
    | _ => {}
    }
  | _ => {}
  }
}

let shakers = ({event, state, world}: markerContext): decision<state> =>
  switch state.firstShaker->Null.toOption {
  | None => {state: {...state, firstShaker: Null.make(event.targetId)}}
  | Some(first) if first == event.targetId => {}
  | Some(first) =>
    let personal = world.player.matches(first) || world.player.matches(event.targetId)
    let alert = personal
      ? authoredAlert("earthshakerOnYou", ~options=alarm)
      : authoredAlert("avoidEarthshakers")
    {state: {...state, firstShaker: Null.null}, alerts: [alert]}
  }

let tail = (fallback, {event, state}: abilityContext) =>
  state.phase == 3 || (state.phase == 0 && event.abilityId == fallback)

let finalWing = (id, abilityId, wing, message) =>
  bindAbility({
    id,
    eventKind: StartsUsing,
    match: {abilityId: One(abilityId), source: wing},
    condition: ({state}: stateContext) => !state.wingCalled,
    updateState: ({state}: stateContext) => {...state, wingCalled: true},
    alert: authoredAlert(message),
  })

let encounter = define({
  id: "dt-trial-shinryu-un",
  zoneId: Zone("55C"),
  initialState: () => {phase: 0, wingCalled: false, firstShaker: Null.null},
  triggers: [
    CastActionGroup.bind({
      id: "phase-progress",
      eventGroup: "phase-progress",
      match: {abilityId: Many(phases.keys), source},
      events: {
        cast: {updateState: observePhase},
        effect: {updateState: observePhase},
      },
    }),
    bindAbility({
      id: "akh-morn",
      eventKind: StartsUsing,
      match: {abilityId: One("C44F"), source},
      postRun: akhMorn,
    }),
    cast("diamond-dust", One("C439"), callout("iceStack", ~options=info)),
    cast("dragonfist", One("C46D"), callout("outOfMiddle", ~options=info)),
    cast("hellfire", One("C437"), callout("getInWater", ~options={durationMs: 7000.0})),
    bindAbility({
      id: "hypernova",
      eventKind: StartsUsing,
      match: {abilityId: Many(["C481", "C444"]), source: "Right Wing"},
      postRun: context => {
        let message = tail("C481", context) ? "stopToGetFrozen" : "stackInWater"
        {alerts: [authoredAlert(message, ~options={durationMs: 7000.0})]}
      },
    }),
    cast("judgement-bolt", One("C438"), callout("outOfWater", ~options={durationMs: 7000.0})),
    bindAbility({
      id: "levinbolt",
      eventKind: StartsUsing,
      match: levinbolt,
      postRun: context => {
        let message = tail("C482", context) ? "baitBoltKeepMoving" : "spreadOutNoWater"
        {alerts: [authoredAlert(message, ~options={durationMs: 7000.0})]}
      },
    }),
    bindAbility({
      id: "levinbolt-move-away",
      eventKind: StartsUsing,
      match: levinbolt,
      condition: tail("C482", _),
      delayMs: Fixed(9500.0),
      alert: authoredAlert("moveAway", ~options=alarm),
    }),
    bindAbility({
      id: "icicle-direction",
      eventKind: ActionEffect,
      match: {abilityId: One("C44B"), source: "Icicle"},
      postRun: icicle,
    }),
    bindAbility({
      id: "tidal-wave",
      eventKind: StartsUsing,
      match: {abilityId: One("C436"), source},
      delayMs: Fixed(3000.0),
      response: knockback(~options={durationMs: 5000.0}, ()),
    }),
    onCast(
      "final-tidal-wave",
      {abilityId: One("C47B"), source},
      callout("noMoreHeals", ~options=info),
      ~options={condition: ({world}: targetingContext) => world.player.isRole("healer")},
    ),
    bindAbility({
      id: "tail-slap",
      eventKind: StartsUsing,
      match: {abilityId: One("C43E"), source: "Tail"},
      delayMs: Fixed(2000.0),
      alert: authoredAlert("targetTail", ~options=info),
    }),
    bindCombatantName({
      id: "heart",
      eventKind: AddedCombatant,
      match: {name: "The Worm's Heart"},
      condition: ({state}: stateContext) => state.phase == 1,
      alert: authoredAlert("targetHeart", ~options=info),
    }),
    cast("gyre-charge", Many(["BFEB", "BFEC", "C45F"]), callout("avoidDivebomb", ~options=alarm)),
    bindAbility({
      id: "death-sentence",
      eventKind: StartsUsing,
      match: {abilityId: One("C466"), source: "Hakkinryu"},
      postRun: ({event, world}: targetingContext) => {
        let alert = if personal(event, world) {
          authoredAlert("deathSentenceOnYou")
        } else {
          let severity = world.player.isRole("healer") ? Alert : Info
          authoredAlert(
            "deathSentenceOn",
            ~options={severity, values: dict{"player": event.target}},
          )
        }
        {alerts: [alert]}
      },
    }),
    cast("tera-slash", One("C478"), tankBusterSwap(~options={swapWithoutTarget: true}, ())),
    cast("wormwail", One("C475"), callout("global.getUnder")),
    cast("benighting-breath", One("C477"), callout("awayFromFront")),
    finalWing("final-left-wing", "C47D", "Left Wing", "killLeftFirst"),
    finalWing("final-right-wing", "C47E", "Right Wing", "killRightFirst"),
    bindMarker({
      id: "burning-chains",
      eventKind: HeadMarker,
      match: {markerId: One("0061")},
      condition: ({event, world}: markerContext) => isTarget({event, world: asTargetWorld(world)}),
      delayMs: Fixed(3800.0),
      postRun: ({state}: markerContext) => {
        let message = state.phase == 3 ? "breakTethersThenStack" : "breakTethers"
        {alerts: [authoredAlert(message, ~options=info)]}
      },
    }),
    bindMarker({
      id: "tail-marker",
      eventKind: HeadMarker,
      match: {markerId: One("007E")},
      condition: isTarget,
      alert: authoredAlert("tailMarkerOnYou", ~options=alarm),
    }),
    bindMarker({
      id: "earthshakers",
      eventKind: HeadMarker,
      match: {markerId: One("0028")},
      postRun: shakers,
    }),
    bindMarker({
      id: "cocoon-marker",
      eventKind: HeadMarker,
      match: {markerId: One("0039")},
      condition: isTarget,
      response: spread(),
    }),
  ],
})
