open EncounterDefinition
module Data = ZoraalJaExtremeState
module Board = ZoraalJaBoard
module Track = ZoraalJaExtremeTrack
module Knockaround = ZoraalJaExtremeKnockaround

type world = {player: {id: option<string>, isRole: string => bool}}
type playerContext = {state: Data.state, world: world}
type personalContext = {...targetContext, state: Data.state}
type durationContext = {...targetedEffectContext, state: Data.state}
type map = {location: string}
type mapContext = {state: Data.state, event: map}
type options = {chasmVollokPriority: string}
type config = {options: options}
type vollokContext = {state: Data.state, event: Data.cast, context: config}

let boss = "Zoraal Ja"
let fang = "Fang"
let initialState = Data.initialState
let settings = ZoraalJaExtremeSettings.settings
let phases = matchAbility([
  ("9397", Data.Swords),
  ("938F", Data.Knockaround),
  ("938A", Data.Lines),
  ("93A2", Data.Arena),
])

let observePhase = ({state, event}: Data.castContext) =>
  switch phases.get(event.abilityId) {
  | Some(phase) if phase != state.phase => {...state, phase}
  | _ => state
  }

let phaseRule = observeCastAndExecution({
  id: "phase",
  source: boss,
  castAbilityId: Many(phases.keys),
  updateState: observePhase,
})

let forwardBackward = [
  (Many(["937B", "999A"]), true, "frontRight"),
  (Many(["937C", "999B"]), true, "frontLeft"),
  (Many(["937D", "999C"]), false, "backLeft"),
  (Many(["937E", "999D"]), false, "backRight"),
]->Array.map(((abilityId, front, message)) =>
  bindAbility({
    id: message,
    eventKind: StartsUsing,
    match: {abilityId, source: boss},
    postRun: ({state}: Data.context) => {
      let cue = switch (state.phase, state.drumFar->Null.toOption) {
      | (Knockaround, Some(far)) =>
        let movement = front == far ? "goAcross" : "stay"
        authoredAlert(message ++ "Knockaround", ~options={values: dict{"movement": movement}})
      | _ => authoredAlert(message)
      }
      {alerts: [cue]}
    },
  })
)

let warnRage = ({world}: playerContext): decision<Data.state> => {
  let cue = world.player.isRole("tank")
    ? authoredAlert("global.tankTethers")
    : authoredAlert("avoidTankTethers", ~options={severity: Info})
  {alerts: [cue]}
}

let swordPosition = (event: Data.cast) => event->Data.asSword->Board.swordPosition

let collectVollok = ({state, event}: Data.castContext) => {
  let tile =
    swordPosition(event)->Option.flatMap(position =>
      Board.boardTile(Board.projectToMain(position, Board.platformAt(position), 21.21))
    )
  switch tile {
  | Some(tile) if !(state.vollokUnsafe->Array.includes(tile)) => {
      ...state,
      vollokUnsafe: state.vollokUnsafe->Array.concat([tile]),
    }
  | _ => state
  }
}

let endChoice = priority =>
  switch priority {
  | "north" => "N"
  | "south" => "S"
  | _ => "NS"
  }

let vollokMessage = (unsafe, priority, halfFull) => {
  let safe = Board.tiles->Array.filter(tile => !(unsafe->Array.includes(tile)))
  let east = safe->Array.includes(Board.InsideEast)
  let north = safe->Array.includes(Board.InsideNorth)
  let both = Option.isNone(halfFull)
  if safe->Array.length != 8 {
    None
  } else if both && east && north {
    Some("allInside")
  } else if priority == "inside" && east {
    Some(
      halfFull->Option.mapOr("insideEastWest", side =>
        side == "east" ? "insideEast" : "insideWest"
      ),
    )
  } else if priority != "inside" && safe->Array.includes(Board.NorthCorner) {
    Some((both ? "corner" : "leanCorner") ++ endChoice(priority))
  } else if north {
    Some((both ? "inside" : "leanInside") ++ endChoice(priority))
  } else {
    Some(
      halfFull->Option.mapOr("outerIntercards", side =>
        side == "east" ? "intercardsEast" : "intercardsWest"
      ),
    )
  }
}

let beforeHalfCircuit = ({state}: vollokContext) => state.phase == Swords && !state.seenHalfCircuit
let afterHalfCircuit = ({state}: vollokContext) => state.phase == Swords && state.seenHalfCircuit

let vollokHalfFull = ({state, event, context}: vollokContext): decision<Data.state> => {
  let side = event.abilityId == "9368" ? "west" : "east"
  let next = {...state, vollokUnsafe: []}
  switch vollokMessage(state.vollokUnsafe, context.options.chasmVollokPriority, Some(side)) {
  | None => {state: next, diagnostic: InsufficientEvidence}
  | Some(key) =>
    let values = key->String.startsWith("lean") ? Some(dict{"side": side}) : None
    {state: next, alerts: [authoredAlert(key, ~options={?values, durationMs: 6000.0})]}
  }
}

let vollokWithoutHalfFull = ({state, context}: vollokContext): decision<Data.state> => {
  let next = {...state, vollokUnsafe: []}
  switch vollokMessage(state.vollokUnsafe, context.options.chasmVollokPriority, None) {
  | None => {state: next, diagnostic: InsufficientEvidence}
  | Some(key) => {state: next, alerts: [authoredAlert(key, ~options={durationMs: 6000.0})]}
  }
}

let personalSword = ({state, event, world}: personalContext) =>
  state.phase == Swords && isTarget({event, world})
let inSwordPhase = ({state}: Data.castContext) => state.phase == Swords
let inTrackPhase = ({state}: mapContext) => state.phase == Swords
let trackLayout = ({event, state}: mapContext) => {
  ...state,
  trackLayout: Track.observeTrackLayout(state.trackLayout, event.location),
}
let recordTrackSword = ({event, state}: Data.castContext) =>
  switch swordPosition(event) {
  | Some(position) if position.y < 85.0 || position.y > 115.0 => {
      ...state,
      trackSwords: state.trackSwords->Array.concat([position]),
    }
  | _ => state
  }

let warnTrack = ({state}: Data.castContext): decision<Data.state> => {
  let cue = switch Track.forgedTrackAdvice(state.trackLayout, state.trackSwords) {
  | None => authoredAlert("avoidSwords", ~options={durationMs: 9000.0})
  | Some(advice) =>
    authoredAlert(
      "forgedTrack",
      ~options={
        durationMs: 9000.0,
        values: dict{
          "effect": advice.effect,
          "platform": Track.platformKey(advice.platform),
          "tile": advice.tile,
        },
      },
    )
  }
  {state: {...state, trackLayout: Track.emptyLayout(), trackSwords: []}, alerts: [cue]}
}

let drum = ({state, world}: playerContext): decision<Data.state> => {
  let next = {...state, drumTargets: TargetWindow.closed, drumFar: Null.null}
  switch TargetWindow.marked(state.drumTargets, world.player.id) {
  | None => {state: next, diagnostic: InsufficientEvidence}
  | Some(onYou) => {
      state: {...next, drumFar: Null.make(!onYou)},
      alerts: [authoredAlert(onYou ? "enumOnYou" : "enumKnockback")],
    }
  }
}

let inKnockaround = ({state}: Data.castContext) => state.phase == Knockaround

let recordKnockaroundSword = ({event, state}: Data.castContext) =>
  switch swordPosition(event) {
  | None => state
  | Some(position) =>
    let {platform, quadrant} = Knockaround.observe(position)
    let unsafe =
      state.unsafeQuadrants->Array.includes(quadrant)
        ? state.unsafeQuadrants
        : state.unsafeQuadrants->Array.concat([quadrant])
    {
      ...state,
      knockPlatform: platform == Null.null ? state.knockPlatform : platform,
      unsafeQuadrants: unsafe,
    }
  }

let warnKnockaround = ({state}: Data.castContext): decision<Data.state> => {
  let key = Knockaround.message(state.unsafeQuadrants, state.knockPlatform, state.drumFar)
  {state: {...state, unsafeQuadrants: [], knockPlatform: Null.null}, alerts: [authoredAlert(key)]}
}

let gainTornado = ({state, event, world}: durationContext) =>
  state.phase == Knockaround && isEffectTarget({event, world}) && event.durationMs > 10000.0
let applyTornado = ({state}: durationContext) => {...state, cantTakeTornadoJump: true}
let loseTornado = ({state, event, world}: personalContext) =>
  state.phase == Knockaround && isTarget({event, world})
let clearTornado = ({state}: personalContext) => {...state, cantTakeTornadoJump: false}
let personalTarget = ({event, world}: personalContext) => isTarget({event, world})
let warnChains = ({state}: personalContext): decision<Data.state> => {
  alerts: [authoredAlert(state.cantTakeTornadoJump ? "chainsStay" : "chainsGoAcross")],
}

let recordHalfCircuit = ({event, state}: Data.castContext) => {
  ...state,
  halfCircuitSide: Null.make(event.abilityId == "936B" ? Data.Left : Data.Right),
}

let halfCircuit = (side, inwards) =>
  switch (side->Null.toOption, inwards) {
  | (None, true) => "global.getIn"
  | (None, false) => "global.getOut"
  | (Some(Data.Left), true) => "inLeft"
  | (Some(Data.Left), false) => "outLeft"
  | (Some(Data.Right), true) => "inRight"
  | (Some(Data.Right), false) => "outRight"
  }

let warnCircuit = ({event, state}: Data.castContext): decision<Data.state> => {
  state: {...state, seenHalfCircuit: true, halfCircuitSide: Null.null},
  alerts: [authoredAlert(halfCircuit(state.halfCircuitSide, event.abilityId == "93A0"))],
}

let inLinePhase = ({state}: Data.castContext) => state.phase == Lines && state.seenHalfCircuit
let warnMight = ({event}: Data.castContext): decision<Data.state> => {
  alerts: [authoredAlert(event.abilityId == "9368" ? "bossLeft" : "bossRight")],
}

let recoverCircuit = ({state}: Data.context) => {
  ...state,
  phase: Lines,
  seenHalfCircuit: true,
  halfCircuitSide: Null.null,
}

let rules =
  [phaseRule, onCast("actualize", {abilityId: One("9398"), source: boss}, aoe())]
  ->Array.concat(forwardBackward)
  ->Array.concat([
    bindAbility({
      id: "regicidal-rage",
      eventKind: StartsUsing,
      match: {abilityId: One("993B"), source: boss},
      postRun: warnRage,
    }),
    onCast("dawn-of-an-age", {abilityId: One("9397"), source: boss}, aoe()),
    bindAbility({
      id: "collect-vollok-swords",
      eventKind: StartsUsing,
      match: {abilityId: One("9399"), source: fang},
      updateState: collectVollok,
    }),
    bindAbility({
      id: "vollok-half-full",
      eventKind: StartsUsing,
      match: {abilityId: Many(["9368", "9369"]), source: boss},
      condition: beforeHalfCircuit,
      postRun: vollokHalfFull,
    }),
    onHeadMarker(
      "swords-spread",
      One("00B9"),
      spread(~options={severity: Alert}, ()),
      ~condition=personalSword,
    ),
    bindMapEffect({
      id: "forged-track-layout",
      eventKind: MapEffect,
      match: {flags: Many(["00020001", "02000100"]), location: Many(["02", "03", "05", "08"])},
      condition: inTrackPhase,
      updateState: trackLayout,
    }),
    bindAbility({
      id: "forged-track-swords",
      eventKind: StartsUsing,
      match: {abilityId: One("939C"), source: fang},
      condition: inSwordPhase,
      updateState: recordTrackSword,
    }),
    bindAbility({
      id: "forged-track",
      eventKind: StartsUsing,
      match: {abilityId: One("935F"), source: boss},
      condition: inSwordPhase,
      delayMs: Fixed(600.0),
      postRun: warnTrack,
    }),
    onCast(
      "bitter-whirlwind",
      {abilityId: One("993E"), source: boss},
      tankBusterSwap(~options={swapWithoutTarget: true}, ()),
    ),
    bindAbility({
      id: "drum-of-vollok",
      eventKind: StartsUsing,
      match: {abilityId: One("938F"), source: boss},
      updateState: ({state}: playerContext) => {
        ...state,
        drumTargets: TargetWindow.start(),
        drumFar: Null.null,
      },
      delayMs: Fixed(300.0),
      suppressMs: Fixed(1000.0),
      postRun: drum,
    }),
    bindAbility({
      id: "collect-drum-targets",
      eventKind: StartsUsing,
      match: {abilityId: One("938F"), source: boss},
      updateState: ({state, event}: Data.castContext) => {
        ...state,
        drumTargets: TargetWindow.collect(state.drumTargets, event.targetId),
      },
    }),
    bindAbility({
      id: "collect-knockaround-swords",
      eventKind: StartsUsing,
      match: {abilityId: One("9393"), source: fang},
      condition: inKnockaround,
      updateState: recordKnockaroundSword,
    }),
    bindAbility({
      id: "knockaround-spread",
      eventKind: StartsUsing,
      match: {abilityId: One("9393"), source: fang},
      condition: inKnockaround,
      delayMs: Fixed(200.0),
      suppressMs: Fixed(1000.0),
      postRun: warnKnockaround,
    }),
    bindEffect({
      id: "tornado-resistance-gain",
      eventKind: GainsEffect,
      match: {effectId: One("830")},
      condition: gainTornado,
      updateState: applyTornado,
    }),
    bindEffect({
      id: "tornado-resistance-loss",
      eventKind: LosesEffect,
      match: {effectId: One("830")},
      condition: loseTornado,
      updateState: clearTornado,
    }),
    onCast(
      "dutys-edge",
      {abilityId: One("9374"), source: boss},
      callout("global.stackMarker", ~options={durationMs: 10000.0}),
    ),
    bindEffect({
      id: "burning-chains",
      eventKind: GainsEffect,
      match: {effectId: One("301")},
      condition: personalTarget,
      postRun: warnChains,
    }),
    bindAbility({
      id: "collect-half-circuit",
      eventKind: StartsUsing,
      match: {abilityId: Many(["936B", "936C"]), source: boss},
      updateState: recordHalfCircuit,
    }),
    bindAbility({
      id: "half-circuit",
      eventKind: StartsUsing,
      match: {abilityId: Many(["93A0", "93A1"]), source: boss},
      delayMs: Fixed(300.0),
      postRun: warnCircuit,
    }),
    bindAbility({
      id: "might-of-vollok",
      eventKind: StartsUsing,
      match: {abilityId: Many(["9368", "9369"]), source: boss},
      condition: inLinePhase,
      postRun: warnMight,
    }),
    bindExecution({
      id: "half-circuit-recovery",
      eventKind: ActionExecution,
      match: {abilityId: One("939F"), source: boss},
      updateState: recoverCircuit,
    }),
    bindAbility({
      id: "vollok-without-half-full",
      eventKind: StartsUsing,
      match: {abilityId: One("9399"), source: fang},
      condition: afterHalfCircuit,
      delayMs: Fixed(1000.0),
      suppressMs: Fixed(1000.0),
      postRun: vollokWithoutHalfFull,
    }),
  ])

let encounter = define({
  id: "dt-trial-zoraal-ja-ex",
  zoneId: Zone("4B1"),
  settings,
  initialState,
  triggers: rules,
})
