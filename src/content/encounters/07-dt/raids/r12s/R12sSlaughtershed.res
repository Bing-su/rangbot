open EncounterDefinition
module Fight = R12sState
module Model = R12sDoorbossModel
module Rules = R12sRules
type context = Fight.context
type state = Fight.state

let dodges = matchAbility([
  ("B4CB", Fight.Right),
  ("B4CD", Fight.Left),
  ("B4CC", Fight.KnockbackNW),
  ("B4CE", Fight.KnockbackNE),
])
let followups = matchAbility([
  ("B4D1", Fight.Left),
  ("B4D2", Fight.Right),
  ("B4D0", Fight.KnockbackNW),
  ("B4CF", Fight.KnockbackNE),
])
let isKnockback = (dodge: Fight.dodge) =>
  switch dodge {
  | KnockbackNE | KnockbackNW => true
  | Left | Right => false
  }
let sequence = (dodge: Fight.dodge) =>
  switch dodge {
  | Left => "global.leftThenRight"
  | Right => "global.rightThenLeft"
  | KnockbackNE => "slaughterKnockbackNEThenNW"
  | KnockbackNW => "slaughterKnockbackNWThenNE"
  }
let followupMessage = (dodge: Fight.dodge) =>
  switch dodge {
  | Left => "global.goLeft"
  | Right => "global.goRight"
  | KnockbackNW => "slaughterKnockbackNW"
  | KnockbackNE => "slaughterKnockbackNE"
  }

let slaughtershed = ({state}: context) => state.phase == Slaughtershed
let recordedDodge = ({state}: context) => Option.isSome(state.slaughterDodge->Null.toOption)
let uptimeKnockback = ({event, context}: context) =>
  context.options.uptimeKnockbackStrat && isKnockback(dodges.require(event.abilityId))

let slaughtershedDodgeCollect_rule = Instanced.executionDecision({
  id: "slaughtershed-dodge-collect",
  eventKind: ActionExecution,
  match: {abilityId: Many(dodges.keys), source: "Lindwurm"},
  instance: Fight.abilityInstance,
  condition: slaughtershed,
  guard: slaughtershed,
  delayMs: Computed(context => uptimeKnockback(context) ? 11500.0 : 0.0),
  updateState: ({event, state}: context) => {
    ...state,
    slaughterDodge: Null.make(dodges.require(event.abilityId)),
  },
  postRun: context =>
    uptimeKnockback(context)
      ? Some(announce("global.knockback", ~options={durationMs: 1800.0}))
      : None,
})

let slaughtershedDodgeSequence_rule = Instanced.execution({
  id: "slaughtershed-dodge-sequence",
  eventKind: ActionExecution,
  match: {abilityId: Many(["B4D4", "B4D5"]), source: "Lindwurm"},
  instance: Fight.abilityInstance,
  condition: recordedDodge,
  suppressMs: Fixed(1000.0),
  postRun: ({state}: context): decision<state> =>
    switch state.slaughterDodge->Null.toOption {
    | None => Rules.insufficient
    | Some(dodge) => announce(sequence(dodge), ~options={durationMs: 5500.0})
    },
})

let slaughtershedDodgeFollowup_rule = Instanced.execution({
  id: "slaughtershed-dodge-followup",
  eventKind: ActionExecution,
  match: {abilityId: Many(followups.keys), source: "Lindwurm"},
  instance: Fight.abilityInstance,
  condition: recordedDodge,
  guard: slaughtershed,
  delayMs: Computed(
    ({event}: context) => isKnockback(followups.require(event.abilityId)) ? 800.0 : 0.0,
  ),
  updateState: ({state}: context) => {...state, slaughterDodge: Null.null},
  postRun: ({event}: context) => announce(followupMessage(followups.require(event.abilityId))),
})

let slaughtershedEarlySpots_postRun = ({state}: context) =>
  switch state.doorboss.stackCorner->Null.toOption {
  | None => Rules.insufficient
  | Some(corner) => announce("slaughterEarly" ++ Model.cornerKey(corner), ~options=info)
  }

let markerCall = ({event, state, world}: context): Rules.result => {
  let spread = event.markerId == "0177"
  let self = world.player.matches(event.targetId)
  let group = spread || self ? Some(true) : Fight.roleGroup(world, event.targetId)
  switch group {
  | None => Some(Rules.insufficient)
  | Some(false) => None
  | Some(true) =>
    let direction =
      state.doorboss.stackCorner
      ->Null.toOption
      ->Option.map(corner => spread ? corner == NW ? "NE" : "NW" : Model.cornerKey(corner))
    let dodge = state.slaughterDodge->Null.toOption
    let key =
      "slaughterMarker" ++
      (Option.isSome(direction) ? "Direction" : "") ++ (Option.isSome(dodge) ? "Dodge" : "")
    let values = dict{
      "action": spread ? "spread" : self ? "stackSelf" : "stackOther",
      "player": event.target,
      "direction": direction->Option.getOr("unknown"),
      "dodge": dodge->Option.mapOr("unknown", Fight.dodgeKey),
    }
    Some({alerts: [authoredAlert(key, ~options={durationMs: 6000.0, values})]})
  }
}
type markerStep = CallMarker | ClearSpot
let slaughtershedMarkers_rule = Rules.timedMarker({
  id: "slaughtershed-markers",
  eventKind: HeadMarker,
  match: {markerId: Many(["013D", "0177"])},
  condition: (context: context) => context.event.markerId != "0177" || Fight.isYou(context),
  instance: (event: Fight.event) => event.markerId,
  suppressMs: Computed(({event}: context) => event.markerId == "0177" ? 1000.0 : 0.0),
  postRun: (input: Rules.timedContext<markerStep>) =>
    switch input.capture.message {
    | None =>
      let call: Mechanic.Timed.timer<markerStep> = After(100.0, CallMarker)
      if input.event.markerId == "013D" {
        Rules.schedule([call, After(200.0, ClearSpot)])
      } else {
        Rules.schedule([call])
      }
    | Some(CallMarker) => Rules.finish(markerCall(Rules.contextOf(input)))
    | Some(ClearSpot) =>
      let state = input.state
      let cleared: decision<state> = {
        state: {...state, doorboss: {...state.doorboss, stackCorner: Null.null}},
      }
      Rules.finish(Some(cleared))
    },
})

type signal<'match> = {
  match: 'match,
  suppressMs: interval<context>,
  instance: Fight.event => string,
  postRun: context => decision<state>,
}
type splitEvents = {
  @as("ActorControl") heads: signal<actorControlMatch>,
  @as("ActionEffect") venom: signal<castMatch>,
}

let splitVenomousScourge_rule = bindEventGroup({
  id: "split-venomous-scourge",
  events: (
    {
      heads: {
        match: {command: One("8000000D"), data0: Many(["1E01", "1E001"])},
        suppressMs: Fixed(9999000.0),
        instance: _ => "heads",
        postRun: ({world}: context) =>
          switch world.player.role() {
          | None => Rules.insufficient
          | Some(role) => {
              alerts: [
                authoredAlert(
                  role == Tank ? "splitHeadsTank" : "splitHeadsParty",
                  ~options={severity: Info, durationMs: 9000.0},
                ),
              ],
            }
          },
      },
      venom: {
        match: {abilityId: One("B4AB")},
        suppressMs: Fixed(9999000.0),
        instance: _ => "venom",
        postRun: ({world}: context) =>
          switch world.player.role() {
          | None => Rules.insufficient
          | Some(role) => {
              alerts: [
                authoredAlert(
                  role == Tank ? "venomHeadsTank" : "venomHeadsParty",
                  ~options={durationMs: 2400.0},
                ),
              ],
            }
          },
      },
    }: splitEvents
  ),
})

let rules = [
  slaughtershedDodgeCollect_rule,
  slaughtershedDodgeSequence_rule,
  slaughtershedDodgeFollowup_rule,
  bindExecution({
    id: "slaughtershed-early-spots",
    eventKind: ActionExecution,
    match: {abilityId: Many(["B4C6", "B4C3"]), source: "Lindwurm"},
    suppressMs: Fixed(1000.0),
    postRun: slaughtershedEarlySpots_postRun,
  }),
  slaughtershedMarkers_rule,
  splitVenomousScourge_rule,
]
