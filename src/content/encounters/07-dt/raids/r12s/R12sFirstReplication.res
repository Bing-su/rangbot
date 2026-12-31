open EncounterDefinition
module Fight = R12sState
module Model = R12sReplicationOneModel
module Machine = Mechanic.Timed
type state = Model.replicationOne

let fireClone = (world: Machine.world, id) =>
  ActorPositionEvidence.available(world.actorPosition, id, 1000.0)->Option.mapOr(false, point =>
    Float.mod(point.x, 1.0) != 0.0 ||
    Float.mod(point.y, 1.0) != 0.0 ||
    point.heading->Option.mapOr(false, heading => heading != 0.0)
  )
let assignment = (state: state, world: Machine.world) =>
  Model.replicationAssignment(
    state,
    world.player.id,
    Fight.completeParty(world.partyRoster, world.partyMembership, id => world.actor(Some(id)).id),
  )

type effect = {debuff: Model.debuff, message: string}
let debuffs = matchEffects([
  ("CFB", {debuff: Dark, message: "replicationDebuffDark"}),
  ("B79", {debuff: Fire, message: "replicationDebuffFire"}),
])

type message =
  | Mark(string, effect)
  | FirstMark
  | CheckUnmarked
  | Followup
  | Wing(string, CompassGeometry.logCoordinate)
  | Slam(string)
  | CheckLayout

let layout = (state: state, world: Machine.world): Machine.decision<state, message> => {
  let reference = state.fireActor
  let pattern =
    reference
    ->Null.toOption
    ->Option.flatMap(actor =>
      world.actor(Some(actor.id)).matchesReference(reference)
        ? ActorPositionEvidence.available(
            world.actorPosition,
            actor.id,
            1000.0,
          )->Option.flatMap(point => Model.fireLayout({x: point.x, y: point.y}))
        : None
    )
  switch pattern {
  | None => {diagnostic: InsufficientEvidence}
  | Some(layout) =>
    let assignment = assignment(state, world)
    let fire = assignment == Dark
    let key = switch assignment {
    | Dark => "replicationBaitFire"
    | Unknown => "replicationBaitUncertain"
    | _ => "replicationBaitDark"
    }
    let values = dict{
      "first": fire ? layout.fireIn : layout.darkIn,
      "second": fire ? layout.fireOut : layout.darkOut,
    }
    {
      localState: {...state, finished: true},
      alerts: [authoredAlert(key, ~options={severity: Info, values})],
    }
  }
}

let react = (state: state, message, {world}: Machine.environment<message>): Machine.decision<
  state,
  message,
> => {
  let say = key => [authoredAlert(key, ~options=info)]
  switch message {
  | Mark(target, effect) =>
    let next = switch world.actor(Some(target)).id {
    | None => state
    | Some(id) => Model.collectDebuff(state, id, effect.debuff)
    }
    if !state.announced && world.player.matches(Some(target)) {
      {localState: {...next, announced: true}, alerts: say(effect.message)}
    } else {
      {localState: next}
    }
  | FirstMark => {timers: [After(1300.0, CheckUnmarked)]}
  | CheckUnmarked =>
    switch assignment(state, world) {
    | Fire | Dark => {}
    | Unmarked => {alerts: say("replicationDebuffUnmarked")}
    | Unknown => {alerts: say("replicationDebuffUncertain"), diagnostic: InsufficientEvidence}
    }
  | Followup => {localState: {...state, followup: true}}
  | Wing(axis, x) =>
    if state.followup {
      {alerts: say("replicationWinged" ++ axis ++ "Followup")}
    } else {
      switch x {
      | Measured(x) =>
        let location = x < 87.0 || x > 113.0 ? "EastWest" : "NorthSouth"
        {alerts: say("replicationWinged" ++ location ++ axis)}
      | _ => {diagnostic: InsufficientEvidence}
      }
    }
  | Slam(sourceId) =>
    // Keep the first clone and deadline. Missing position evidence allows a later retry.
    let timers: array<Machine.timer<message>> = [Keep(1000.0, CheckLayout)]
    if state.fireActor->Null.toOption->Option.isSome {
      {timers: timers}
    } else if fireClone(world, sourceId) {
      let fireActor = world.actor(Some(sourceId)).reference
      {localState: {...state, fireActor}, timers}
    } else {
      {}
    }
  | CheckLayout => layout(state, world)
  }
}

let marks: effectMatch = {effectId: Many(debuffs.keys)}
let clone = enemy("Lindschrat")
let wings = clone.casts([("B4DA", "NorthSouth"), ("B4DB", "EastWest")])
let rules = [
  Machine.make(
    ~id="replication-one",
    ~initial=Model.initialReplicationOne,
    ~react,
    [
      Machine.gain(marks, "replication-one-debuffs", (state: state, event, _) =>
        state.followup ? Ignore : Now(Mark(event.targetId, debuffs.require(event.effectId)))
      ),
      Machine.gain(marks, "replication-one-unmarked", ~suppressMs=9999000.0, (state: state, _, _) =>
        state.followup ? Ignore : Now(FirstMark)
      ),
      Machine.execution(
        {abilityId: One("B527"), source: "Lindwurm"},
        "replication-one-followup",
        ~suppressMs=9999000.0,
        (_, _, _) => Now(Followup),
      ),
      Machine.onCast(wings, "winged-scourge", ~suppressMs=1000.0, (axis, event) => Wing(
        axis,
        event.x,
      )),
      Machine.execution({abilityId: One("B4D9"), source: clone.name}, "top-tier-slam-plan", (
        state: state,
        event,
        _,
      ) => state.followup && !state.finished ? Now(Slam(event.sourceId)) : Ignore),
    ],
  ),
]
