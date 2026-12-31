open EncounterDefinition
module Sweeps = OrigenicsSweeps
let boss = enemy("Herpekaris")
type sequence = {directions: Sweeps.t}
module Machine = Mechanic.Timed
type message = Sweep(Sweeps.side) | Impact(Sweeps.side) | FollowUp | Shriek | ArenaOpened
let empty = () => {directions: Sweeps.empty()}

let react = (state: sequence, message, _): Machine.decision<sequence, message> =>
  switch message {
  | Sweep(side) =>
    switch Sweeps.collect(state.directions, side) {
    | None => {}
    | Some((directions, alerts)) => {localState: {directions: directions}, alerts}
    }
  | Impact(side) => {alerts: [Sweeps.first(side)], timers: [After(7100.0, FollowUp)]}
  | FollowUp => {alerts: [Sweeps.followup(state.directions)]}
  | Shriek => {localState: empty(), alerts: [authoredAlert("global.aoe", ~options=info)]}
  // Shriek clears directions. Only opening the arena cancels the pending call.
  | ArenaOpened => {localState: empty(), timers: [Cancel(FollowUp)]}
  }

let attacks = boss.casts(Sweeps.directions)
let sweeps = rooms =>
  Machine.make(
    ~id="sweeps",
    ~initial=empty,
    ~react,
    [
      Machine.system(DungeonArena.openingMatch(rooms), "sweeps-opening", ArenaOpened),
      Machine.cast({abilityId: One("8EA7"), source: boss.name}, "strident-shriek", (_, _, _) => Now(
        Shriek,
      )),
      Machine.execution(attacks.sameIdExecution, "sweeps-first", ~suppressMs=10000.0, (
        _,
        event,
        _,
      ) => Now(Impact(attacks.decode(event.abilityId)))),
      Machine.onCast(attacks, "sweeps-directions", (side, _) => Sweep(side)),
    ],
  )

let rules = rooms => [
  sweeps(rooms),
  boss.cast("collective-agony", ["8E79"], stack()),
  boss.cast("convulsive-crush", ["8EA6"], tankBuster()),
  boss.cast(
    "poison-heart",
    ["9421"],
    spread(),
    ~condition=isTarget,
    ~cancelOn=DungeonArena.cancelOnOpening,
    ~at=AfterStart(3000.0),
  ),
  boss.cast("venomspill-right", ["924B", "8E66"], goLeft()),
  boss.cast("venomspill-left", ["8E64", "8E65"], goRight()),
]
