open EncounterDefinition
module Swords = ZoraalJaSwords
module Board = ZoraalJaBoard

type target = {id: string, name: string}
type reap = {targets: Null.t<array<target>>}
type reaping = {targetId: string, target: string}
type reapingContext = Mechanic.context<reap, reaping>
type vollok = {seenSync: bool, unsafe: array<Swords.corner>}
type tracks = {tiles: array<Board.tile>}
type heading = {heading: float}
type facingContext = {event: heading}
type ability = {abilityId: string}
type circuitContext = {event: ability}

module Circuit = ZoraalJaCircuit
let boss = Circuit.boss.name
let fang = "Fang"
let trackSword: castMatch = {abilityId: One("9361"), source: fang}
let vollokSword: castMatch = {abilityId: One("9358"), source: fang}
let reapingCast: castMatch = {abilityId: One("937A"), source: boss}
let cast = castFrom(boss)
let emptyReap = () => {targets: Null.null}
let emptyTracks = () => {tiles: []}

let addReaping = (targets: array<target>, event: reaping) =>
  switch EncounterActors.playerId(Some(event.targetId)) {
  | Some(id) if !(targets->Array.some(target => target.id == id)) =>
    [...targets, {id, name: event.target}]
  | _ => targets
  }

let bitterReaping = ({localState, world}: reapingContext): Mechanic.decision<reap> => {
  let targets = localState.targets->Null.toOption->Option.getOr([])
  let personal = targets->Array.some(target => world.player.matches(Some(target.id)))
  let names = targets->Array.filterMap(target => target.name != "" ? Some(target.name) : None)
  let alert = if personal {
    authoredAlert("global.tankBusterOnYou", ~options=info)
  } else if names->Array.length == 0 {
    authoredAlert("global.tankBuster", ~options=info)
  } else {
    let player = names->Array.join(" + ")
    authoredAlert("global.tankBusterOnPlayer", ~options={...info, values: dict{"player": player}})
  }
  {localState: emptyReap(), alerts: [alert]}
}

module Machine = Mechanic.Timed

let swordPosition = (event: Machine.castEvent): Board.optionalPosition => {
  x: Some(event.x),
  y: Some(event.y),
}

type vollokEvent = Sync | UnsafeCorner(Swords.corner) | Chasm | ResolveChasm

let reactVollok = (state: vollok, message, _): Machine.decision<vollok, vollokEvent> =>
  switch message {
  | Sync => {localState: {...state, seenSync: true}}
  | UnsafeCorner(corner) if state.unsafe->Array.includes(corner) => {}
  | UnsafeCorner(corner) => {localState: {...state, unsafe: [...state.unsafe, corner]}}
  | Chasm => {timers: [After(200.0, ResolveChasm)]}
  | ResolveChasm =>
    let next = {...state, unsafe: []}
    switch Swords.safeVollokCorner(state.unsafe) {
    | None => {localState: next, diagnostic: InsufficientEvidence}
    | Some(safe) => {localState: next, alerts: [authoredAlert(Swords.cornerKey(safe))]}
    }
  }

type trackEvent = UnsafeTiles(array<Board.tile>) | Track | ResolveTrack

let reactTrack = (state: tracks, message, _): Machine.decision<tracks, trackEvent> =>
  switch message {
  | UnsafeTiles(tiles) =>
    let unsafe = tiles->Array.filter(tile => !Array.includes(state.tiles, tile))
    {localState: {tiles: state.tiles->Array.concat(unsafe)}}
  | Track => {timers: [After(2000.0, ResolveTrack)]}
  | ResolveTrack =>
    let key = Swords.safeTrackTile(state.tiles)->Option.mapOr("avoidLineCleaves", Swords.tileKey)
    {localState: emptyTracks(), alerts: [authoredAlert(key, ~options={durationMs: 10500.0})]}
  }

let halfCircuit = Circuit.boss.casts([("936E", Circuit.Under), ("936F", Circuit.Out)])

let encounter = define({
  id: "dt-trial-zoraal-ja",
  zoneId: Zone("4B0"),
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
    Mechanic.make(
      ~id="reaping",
      ~initial=emptyReap,
      [
        Mechanic.cast({
          id: "bitter-reaping",
          match: reapingCast,
          preRun: ({event}) => {targets: Null.make(addReaping([], event))},
          delayMs: Fixed(200.0),
          suppressMs: 1000.0,
          postRun: bitterReaping,
        }),
        Mechanic.cast({
          match: reapingCast,
          collect: ({localState, event}: reapingContext) => {
            targets: localState.targets->Null.map(targets => addReaping(targets, event)),
          },
        }),
      ],
    ),
    Machine.make(
      ~id="vollok",
      ~initial=() => {seenSync: false, unsafe: []},
      ~react=reactVollok,
      [
        Machine.cast({abilityId: One("9359"), source: boss}, "vollok-sync", (_, _, _) => Now(Sync)),
        Machine.cast(vollokSword, "vollok-corner", (state: vollok, event, _) =>
          switch Swords.vollokCorner(swordPosition(event), state.seenSync) {
          | Some(corner) => Now(UnsafeCorner(corner))
          | None => Ignore
          }
        ),
        Machine.cast(vollokSword, "chasm-of-vollok", ~suppressMs=1000.0, (_, _, _) => Now(Chasm)),
      ],
    ),
    Machine.make(
      ~id="track",
      ~initial=emptyTracks,
      ~react=reactTrack,
      [
        Machine.cast(trackSword, "track-tiles", (_, event, _) => Now(
          UnsafeTiles(Swords.trackUnsafeTiles(swordPosition(event))),
        )),
        Machine.cast(trackSword, "forged-track", ~suppressMs=1000.0, (_, _, _) => Now(Track)),
      ],
    ),
    onActionEffect("dutys-edge", {abilityId: One("8AEF"), source: boss, targetIndex: 0}, stack()),
    bindAbility({
      id: "half-full",
      eventKind: StartsUsing,
      match: {abilityId: Many(["9368", "9369"]), source: boss},
      postRun: ({event}: circuitContext) => {
        alerts: [authoredAlert(event.abilityId == "9368" ? "global.goLeft" : "global.goRight")],
      },
    }),
    Mechanic.onEach(
      "half-circuit",
      halfCircuit,
      ~latest=Circuit.sides,
      ~access=Once,
      ~trigger=OnCast(AfterStart(Circuit.delayMs)),
      ((movement, side)) => Mechanic.show(Circuit.message(movement, side)),
    ),
  ],
})
