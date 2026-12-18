open EncounterDefinition
module Fight = LindwurmState
module Model = LindwurmDoorbossModel
module Rules = LindwurmRules
type context = Fight.context
type state = Fight.state

let dodgeFor = (id): option<Fight.dodge> =>
  switch id {
  | "B4CB" => Some(Right)
  | "B4CD" => Some(Left)
  | "B4CC" => Some(KnockbackNW)
  | "B4CE" => Some(KnockbackNE)
  | _ => None
  }
let sequence = (dodge: Fight.dodge) =>
  switch dodge {
  | Left => "global.leftThenRight"
  | Right => "global.rightThenLeft"
  | KnockbackNE => "slaughterKnockbackNEThenNW"
  | KnockbackNW => "slaughterKnockbackNWThenNE"
  }
let followups = dict{
  "B4D1": "global.goLeft",
  "B4D2": "global.goRight",
  "B4D0": "slaughterKnockbackNW",
  "B4CF": "slaughterKnockbackNE",
}

let slaughtershed = ({state}: context) => state.phase == Slaughtershed
let recordedDodge = ({state}: context) => Option.isSome(state.slaughterDodge->Null.toOption)
let uptimeKnockback = ({event, context}: context) =>
  (event.abilityId == "B4CC" || event.abilityId == "B4CE") && context.options.uptimeKnockbackStrat

let slaughtershedDodgeCollect_rule = Rules.instancedAbility({
  id: "slaughtershed-dodge-collect",
  eventKind: ActionEffect,
  match: {abilityId: Many(["B4CB", "B4CD", "B4CC", "B4CE"]), source: "Lindwurm"},
  instance: Fight.abilityInstance,
  condition: slaughtershed,
  guard: slaughtershed,
  delayMs: Computed(context => uptimeKnockback(context) ? 11500.0 : 0.0),
  updateState: ({event, state}: context) =>
    switch dodgeFor(event.abilityId) {
    | None => state
    | Some(dodge) => {...state, slaughterDodge: Null.make(dodge)}
    },
  postRun: context =>
    uptimeKnockback(context)
      ? Some(
          (
            {alerts: [authoredAlert("global.knockback", ~options={durationMs: 1800.0})]}: decision<
              state,
            >
          ),
        )
      : None,
})

let slaughtershedDodgeSequence_rule = Rules.instancedAbility({
  id: "slaughtershed-dodge-sequence",
  eventKind: ActionEffect,
  match: {abilityId: Many(["B4D4", "B4D5"]), source: "Lindwurm"},
  instance: Fight.abilityInstance,
  condition: recordedDodge,
  suppressMs: Fixed(1000.0),
  postRun: ({state}: context): decision<state> =>
    switch state.slaughterDodge->Null.toOption {
    | None => Rules.insufficient
    | Some(dodge) => {alerts: [authoredAlert(sequence(dodge), ~options={durationMs: 5500.0})]}
    },
})

let slaughtershedDodgeFollowup_rule = Rules.instancedAbility({
  id: "slaughtershed-dodge-followup",
  eventKind: ActionEffect,
  match: {abilityId: Many(["B4D1", "B4D2", "B4D0", "B4CF"]), source: "Lindwurm"},
  instance: Fight.abilityInstance,
  condition: recordedDodge,
  guard: slaughtershed,
  delayMs: Computed(
    ({event}: context) => event.abilityId == "B4D0" || event.abilityId == "B4CF" ? 800.0 : 0.0,
  ),
  updateState: ({state}: context) => {...state, slaughterDodge: Null.null},
  postRun: ({event}: context) =>
    followups->Dict.get(event.abilityId)->Option.mapOr(Rules.insufficient, Rules.alert),
})

let slaughtershedEarlySpots_postRun = ({state}: context) =>
  switch state.doorboss.stackCorner->Null.toOption {
  | None => Rules.insufficient
  | Some(corner) => Rules.infoAlert("slaughterEarly" ++ Model.cornerKey(corner))
  }

let slaughtershedMarkers_rule = Rules.instancedMarker({
  id: "slaughtershed-markers",
  eventKind: HeadMarker,
  match: {markerId: Many(["013D", "0177"])},
  condition: (context: context) => context.event.markerId != "0177" || Fight.isYou(context),
  instance: (event: Fight.event) => event.markerId,
  delayMs: Fixed(100.0),
  suppressMs: Computed(({event}: context) => event.markerId == "0177" ? 1000.0 : 0.0),
  postRun: ({event, state, world}: context) => {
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
  },
})

let slaughtershedSpotsCleanup_postRun = ({state}: context): decision<state> => {
  state: {...state, doorboss: {...state.doorboss, stackCorner: Null.null}},
}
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

let splitVenomousScourge_rule = Rules.group({
  id: "split-venomous-scourge",
  eventGroup: "splitScourge",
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
  bindAbility({
    id: "slaughtershed-early-spots",
    eventKind: ActionEffect,
    match: {abilityId: Many(["B4C6", "B4C3"]), source: "Lindwurm"},
    suppressMs: Fixed(1000.0),
    postRun: slaughtershedEarlySpots_postRun,
  }),
  slaughtershedMarkers_rule,
  bindMarker({
    id: "slaughtershed-spots-cleanup",
    eventKind: HeadMarker,
    match: {markerId: One("013D")},
    delayMs: Fixed(200.0),
    postRun: slaughtershedSpotsCleanup_postRun,
  }),
  splitVenomousScourge_rule,
]
