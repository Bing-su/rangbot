open EncounterDefinition
module Swords = ZoraalJaSwords
module Board = ZoraalJaBoard

type target = {id: string, name: string}
type state = {
  reapingTargets: Null.t<array<target>>,
  seenSync: bool,
  vollokUnsafe: array<Swords.corner>,
  trackUnsafe: array<Board.tile>,
}
type stateContext = {state: state}
type reaping = {targetId: string, target: string}
type player = {matches: string => bool}
type world = {player: player}
type reapingContext = {event: reaping, state: state, world: world}
type swordContext = {event: Board.optionalPosition, state: state}
type heading = {heading: float}
type facingContext = {event: heading}
type ability = {abilityId: string}
type circuitContext = {event: ability, state: state}

module Circuit = ZoraalJaCircuit
let boss = Circuit.boss.name
let fang = "Fang"
let trackSword: castMatch = {abilityId: One("9361"), source: fang}
let vollokSword: castMatch = {abilityId: One("9358"), source: fang}
let reapingCast: castMatch = {abilityId: One("937A"), source: boss}
let cast = castFrom(boss)
let initialState = () => {
  reapingTargets: Null.null,
  seenSync: false,
  vollokUnsafe: [],
  trackUnsafe: [],
}

let addReaping = (targets: array<target>, event: reaping) =>
  switch EncounterActors.playerId(Some(event.targetId)) {
  | Some(id) if !(targets->Array.some(target => target.id == id)) =>
    [...targets, {id, name: event.target}]
  | _ => targets
  }

let bitterReaping = ({state, world}: reapingContext): decision<state> => {
  let targets = state.reapingTargets->Null.toOption->Option.getOr([])
  let personal = targets->Array.some(target => world.player.matches(target.id))
  let names = targets->Array.filterMap(target => target.name != "" ? Some(target.name) : None)
  let alert = if personal {
    authoredAlert("global.tankBusterOnYou", ~options=info)
  } else if names->Array.length == 0 {
    authoredAlert("global.tankBuster", ~options=info)
  } else {
    let player = names->Array.join(" + ")
    authoredAlert("global.tankBusterOnPlayer", ~options={...info, values: dict{"player": player}})
  }
  {state: {...state, reapingTargets: Null.null}, alerts: [alert]}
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

let halfCircuit = Circuit.boss.casts([("936E", Circuit.Under), ("936F", Circuit.Out)])

let encounter = define({
  id: "dt-trial-zoraal-ja",
  zoneId: Zone("4B0"),
  initialState,
  triggers: [
    cast("raidwide", Many(["934B", "934C", "9354", "9356"]), aoe()),
    cast("patricidal-pique", One("9353"), tankBuster()),
    bindCastExtra({
      id: "double-edged-swords",
      eventKind: StartsUsingExtra,
      match: {id: One("9352")},
      suppressMs: Fixed(4000.0),
      postRun: ({event}: facingContext) => {
        // ACT headings use south as zero. The first sword's facing fixes the order.
        let sectors = Math.round(2.0 -. 2.0 *. event.heading /. Math.Constants.pi)
        let north = Float.mod(sectors, 4.0) == 0.0
        let key = north ? "backThenFront" : "frontThenBack"
        {alerts: [authoredAlert(key, ~options={durationMs: 7300.0})]}
      },
    }),
    onCast(
      "shadow-burst",
      {abilityId: One("934D"), source: "Shadow Of Tural"},
      callout("awayFromAdds", ~options=info),
      ~delayMs=Fixed(3000.0),
      ~suppressMs=1000.0,
    ),
    cast(
      "vorpal-contracting",
      One("934E"),
      callout("contracting", ~options={...info, durationMs: 9500.0}),
    ),
    onCast(
      "vorpal-expanding",
      {abilityId: One("934E"), source: boss},
      callout("expanding", ~options={...info, durationMs: 9500.0}),
      ~delayMs=Fixed(11500.0),
    ),
    cast("intermission-raidwide", One("9370"), bigAoe(~options={severity: Alert}, ())),
    cast("smiting-circuit-under", One("9366"), callout("global.getUnder")),
    cast("smiting-circuit-out", One("9367"), callout("global.getOut")),
    bindAbility({
      id: "bitter-reaping",
      eventKind: StartsUsing,
      match: reapingCast,
      updateState: ({state, event}: reapingContext) => {
        ...state,
        reapingTargets: Null.make(addReaping([], event)),
      },
      delayMs: Fixed(200.0),
      suppressMs: Fixed(1000.0),
      postRun: bitterReaping,
    }),
    bindAbility({
      id: "collect-bitter-reaping",
      eventKind: StartsUsing,
      match: reapingCast,
      updateState: ({state, event}: reapingContext) => {
        ...state,
        reapingTargets: state.reapingTargets->Null.map(targets => addReaping(targets, event)),
      },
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
      match: vollokSword,
      updateState: collectVollok,
    }),
    bindAbility({
      id: "chasm-of-vollok",
      eventKind: StartsUsing,
      match: vollokSword,
      delayMs: Fixed(200.0),
      suppressMs: Fixed(1000.0),
      postRun: chasmOfVollok,
    }),
    bindAbility({
      id: "track-sword-positions",
      eventKind: StartsUsing,
      match: trackSword,
      updateState: collectTracks,
    }),
    bindAbility({
      id: "forged-track",
      eventKind: StartsUsing,
      match: trackSword,
      delayMs: Fixed(2000.0),
      suppressMs: Fixed(1000.0),
      postRun: forgedTrack,
    }),
    onActionEffect("dutys-edge", {abilityId: One("8AEF"), source: boss, targetIndex: 0}, stack()),
    bindAbility({
      id: "half-full",
      eventKind: StartsUsing,
      match: {abilityId: Many(["9368", "9369"]), source: boss},
      postRun: ({event}: circuitContext) => {
        alerts: [authoredAlert(event.abilityId == "9368" ? "global.goLeft" : "global.goRight")],
      },
    }),
    Observation.onEach(
      "half-circuit",
      halfCircuit,
      ~latest=Circuit.sides,
      ~access=Once,
      ~trigger=OnCast(AfterStart(Circuit.delayMs)),
      ((movement, side)) => Observation.show(Circuit.message(movement, side)),
    ),
  ],
})
