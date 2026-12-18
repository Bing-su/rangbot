open EncounterDefinition
module Swords = ZoraalJaSwords
module Board = ZoraalJaBoard

type target = {id: string, name: string}
type side = | @as("left") Left | @as("right") Right
type state = {
  reapingTargets: array<target>,
  seenSync: bool,
  vollokUnsafe: array<Swords.corner>,
  trackUnsafe: array<Board.tile>,
  circuitSide: Null.t<side>,
}
type stateContext = {state: state}
type reaping = {targetId: string, target: string}
type reapingContext = {event: reaping, state: state}
type player = {matches: string => bool}
type world = {player: player}
type busterContext = {state: state, world: world}
type swordContext = {event: Board.optionalPosition, state: state}
type heading = {heading: float}
type facingContext = {event: heading}
type ability = {abilityId: string}
type circuitContext = {event: ability, state: state}

let boss = "Zoraal Ja"
let fang = "Fang"
let cast = castFrom(boss)
let info = {severity: Info}
let initialState = () => {
  reapingTargets: [],
  seenSync: false,
  vollokUnsafe: [],
  trackUnsafe: [],
  circuitSide: Null.null,
}

let collectReaping = ({event, state}: reapingContext) =>
  if state.reapingTargets->Array.some(target => target.id == event.targetId) {
    state
  } else {
    let target = {id: event.targetId, name: event.target}
    {...state, reapingTargets: state.reapingTargets->Array.concat([target])}
  }

let bitterReaping = ({state, world}: busterContext): decision<state> => {
  let personal = state.reapingTargets->Array.some(target => world.player.matches(target.id))
  let names =
    state.reapingTargets->Array.filterMap(target => target.name != "" ? Some(target.name) : None)
  let alert = if personal {
    authoredAlert("global.tankBusterOnYou", ~options=info)
  } else if names->Array.length == 0 {
    authoredAlert("global.tankBuster", ~options=info)
  } else {
    let player = names->Array.join(" + ")
    authoredAlert("global.tankBusterOnPlayer", ~options={...info, values: dict{"player": player}})
  }
  {state: {...state, reapingTargets: []}, alerts: [alert]}
}

let collectVollok = ({event, state}: swordContext) =>
  switch Swords.vollokCorner(event, state.seenSync) {
  | Some(corner) if !Array.includes(state.vollokUnsafe, corner) => {
      ...state,
      vollokUnsafe: state.vollokUnsafe->Array.concat([corner]),
    }
  | _ => state
  }

let chasmOfVollok = ({state}: stateContext): decision<state> => {
  let next = {...state, vollokUnsafe: []}
  switch Swords.safeVollokCorner(state.vollokUnsafe) {
  | None => {state: next, diagnostic: InsufficientEvidence}
  | Some(safe) => {state: next, alerts: [authoredAlert(Swords.cornerKey(safe))]}
  }
}

let collectTracks = ({event, state}: swordContext) => {
  let unsafe =
    Swords.trackUnsafeTiles(event)->Array.filter(tile => !Array.includes(state.trackUnsafe, tile))
  unsafe->Array.length == 0
    ? state
    : {...state, trackUnsafe: state.trackUnsafe->Array.concat(unsafe)}
}

let forgedTrack = ({state}: stateContext): decision<state> => {
  let key =
    Swords.safeTrackTile(state.trackUnsafe)->Option.mapOr("avoidLineCleaves", Swords.tileKey)
  {state: {...state, trackUnsafe: []}, alerts: [authoredAlert(key, ~options={durationMs: 10500.0})]}
}

let halfCircuitMessage = (side, abilityId) => {
  let under = abilityId == "936E"
  switch side->Null.toOption {
  | None => under ? "global.getUnder" : "global.getOut"
  | Some(Left) => under ? "underLeft" : "outLeft"
  | Some(Right) => under ? "underRight" : "outRight"
  }
}

let encounter = define({
  id: "dt-trial-zoraal-ja",
  zoneId: Zone("4B0"),
  initialState,
  triggers: [
    cast("raidwide", Many(["934B", "934C", "9354", "9356"]), aoe()),
    cast("patricidal-pique", One("9353"), tankBuster({})),
    bindCastExtra({
      id: "double-edged-swords",
      eventKind: StartsUsingExtra,
      match: {id: One("9352")},
      suppressMs: Fixed(4000.0),
      postRun: ({event}: facingContext) => {
        // ACT headings use south as zero. The first sword's facing fixes the order.
        let sectors = CompassGeometry.round(2.0 -. 2.0 *. event.heading /. CompassGeometry.pi)
        let north = Float.mod(sectors, 4.0) == 0.0
        let key = north ? "backThenFront" : "frontThenBack"
        {alerts: [authoredAlert(key, ~options={durationMs: 7300.0})]}
      },
    }),
    bindAbility({
      id: "shadow-burst",
      eventKind: StartsUsing,
      match: {abilityId: One("934D"), source: "Shadow Of Tural"},
      delayMs: Fixed(3000.0),
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("awayFromAdds", ~options=info),
    }),
    cast(
      "vorpal-contracting",
      One("934E"),
      callout("contracting", ~options={...info, durationMs: 9500.0}),
    ),
    bindAbility({
      id: "vorpal-expanding",
      eventKind: StartsUsing,
      match: {abilityId: One("934E"), source: boss},
      delayMs: Fixed(11500.0),
      alert: authoredAlert("expanding", ~options={...info, durationMs: 9500.0}),
    }),
    cast("intermission-raidwide", One("9370"), bigAoe(~options={severity: Alert}, ())),
    cast("smiting-circuit-under", One("9366"), callout("global.getUnder")),
    cast("smiting-circuit-out", One("9367"), callout("global.getOut")),
    bindAbility({
      id: "collect-bitter-reaping",
      eventKind: StartsUsing,
      match: {abilityId: One("937A"), source: boss},
      updateState: collectReaping,
    }),
    bindAbility({
      id: "bitter-reaping",
      eventKind: StartsUsing,
      match: {abilityId: One("937A"), source: boss},
      delayMs: Fixed(200.0),
      suppressMs: Fixed(1000.0),
      postRun: bitterReaping,
    }),
    bindAbility({
      id: "observe-sync",
      eventKind: StartsUsing,
      match: {abilityId: One("9359"), source: boss},
      updateState: ({state}: stateContext) => {...state, seenSync: true},
    }),
    bindAbility({
      id: "vollok-sword-positions",
      eventKind: StartsUsing,
      match: {abilityId: One("9358"), source: fang},
      updateState: collectVollok,
    }),
    bindAbility({
      id: "chasm-of-vollok",
      eventKind: StartsUsing,
      match: {abilityId: One("9358"), source: fang},
      delayMs: Fixed(200.0),
      suppressMs: Fixed(1000.0),
      postRun: chasmOfVollok,
    }),
    bindAbility({
      id: "track-sword-positions",
      eventKind: StartsUsing,
      match: {abilityId: One("9361"), source: fang},
      updateState: collectTracks,
    }),
    bindAbility({
      id: "forged-track",
      eventKind: StartsUsing,
      match: {abilityId: One("9361"), source: fang},
      delayMs: Fixed(2000.0),
      suppressMs: Fixed(1000.0),
      postRun: forgedTrack,
    }),
    onActionEffect("dutys-edge", {abilityId: One("8AEF"), source: boss}, stack()),
    bindAbility({
      id: "half-full",
      eventKind: StartsUsing,
      match: {abilityId: Many(["9368", "9369"]), source: boss},
      postRun: ({event}: circuitContext) => {
        alerts: [authoredAlert(event.abilityId == "9368" ? "global.goLeft" : "global.goRight")],
      },
    }),
    bindAbility({
      id: "collect-half-circuit",
      eventKind: StartsUsing,
      match: {abilityId: Many(["936B", "936C"]), source: boss},
      updateState: ({event, state}: circuitContext) => {
        ...state,
        circuitSide: Null.make(event.abilityId == "936B" ? Left : Right),
      },
    }),
    bindAbility({
      id: "half-circuit",
      eventKind: StartsUsing,
      match: {abilityId: Many(["936E", "936F"]), source: boss},
      delayMs: Fixed(300.0),
      postRun: ({event, state}: circuitContext) => {
        state: {...state, circuitSide: Null.null},
        alerts: [authoredAlert(halfCircuitMessage(state.circuitSide, event.abilityId))],
      },
    }),
  ],
})
