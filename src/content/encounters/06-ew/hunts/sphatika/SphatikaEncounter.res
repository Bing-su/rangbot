open EncounterDefinition

type direction = | @as("front") Front | @as("back") Back | @as("left") Left | @as("right") Right
type order = (direction, direction, direction, direction)
type bearing = {caster: string, order: order}
type state = {bearing: Null.t<bearing>, remaining: array<direction>}
type event = {abilityId: string, sourceId: string}
type context = {event: event, state: state, world: ObservedCombat.world}

external directionLabel: direction => string = "%identity"
@module("#src/engine/ActorIdentity.res.js")
external sameActor: (option<string>, string) => bool = "sameActor"

let initialState = () => {bearing: Null.null, remaining: []}
let source = "Sphatika"
let cast = HuntCasts.from(source)

let stances = ["6BE8", "6BE9"]
let followUps = ["6BEA", "6BEB", "6BEC", "6BED", "6BEE", "6BEF", "6BF0", "6BF1", "6C42", "6C43"]

let bearings = matchAbility([
  ("6BE4", (Back, Front, Front, Back)),
  ("6BE5", (Back, Front, Right, Left)),
  ("6BE6", (Front, Back, Left, Right)),
  ("6BE7", (Right, Left, Left, Right)),
])

let opposite = direction =>
  switch direction {
  | Front => Back
  | Back => Front
  | Left => Right
  | Right => Left
  }

let directionAlert = direction => authoredAlert("direction." ++ directionLabel(direction))
let inCombat = (context: context) => ObservedCombat.observedInCombat(context.world.combatState())

let startStance = (context: context): decision<state> => {
  switch context.state.bearing->Null.toOption {
  | None => {state: initialState()}
  | Some({order: (first, second, third, fourth)}) =>
    let (first, second, third, fourth) = if context.event.abilityId == "6BE9" {
      (opposite(first), opposite(second), opposite(third), opposite(fourth))
    } else {
      (first, second, third, fourth)
    }
    let alerts = if inCombat(context) {
      let sequence = silentAlert(
        "stanceSequence",
        {
          severity: Info,
          durationMs: 10_000.0,
          values: dict{
            "first": directionLabel(first),
            "second": directionLabel(second),
            "third": directionLabel(third),
            "fourth": directionLabel(fourth),
          },
        },
      )
      [sequence, directionAlert(first)]
    } else {
      []
    }
    {state: {bearing: Null.null, remaining: [second, third, fourth]}, alerts}
  }
}

let warnStep = (context: context): decision<state> => {
  let state = context.state
  switch state.remaining->Array.get(0) {
  | None =>
    // A follow-up proves the stance already started, even if its cast was missing.
    state.bearing->Null.toOption->Option.isNone ? {} : {state: initialState()}
  | Some(next) =>
    let remaining = state.remaining->Array.slice(~start=1)
    let alerts = inCombat(context) ? [directionAlert(next)] : []
    {state: {...state, remaining}, alerts}
  }
}

let encounter = HuntCasts.encounter(
  ~id="ew-hunt-sphatika",
  ~zones=Zone("3BD"),
  ~initialState,
  [
    cast("gnaw", One("6BE1"), tankBuster({})),
    cast("caterwaul", One("6BE3"), aoe()),
    bindAbility({
      id: "brace",
      eventKind: StartsUsing,
      match: {abilityId: Many(bearings.keys), source},
      updateState: (context: context) => {
        let {abilityId, sourceId} = context.event
        let bearing = bearings.get(abilityId)->Option.map(order => {caster: sourceId, order})
        {bearing: bearing->Null.fromOption, remaining: []}
      },
    }),
    bindAbility({
      id: "stance",
      eventKind: StartsUsing,
      match: {abilityId: Many(stances), source},
      postRun: startStance,
    }),
    bindAbility({
      id: "stance-step",
      eventKind: StartsUsing,
      match: {abilityId: Many(followUps), source},
      postRun: warnStep,
    }),
    bindAbility({
      id: "discard-spent-brace",
      eventKind: ActionEffect,
      match: {abilityId: Many(stances->Array.concat(followUps)), source},
      // A surviving impact proves a pending Brace was spent. Casts own the step progression.
      condition: (context: context) => {
        let caster = context.state.bearing->Null.toOption->Option.map(bearing => bearing.caster)
        sameActor(caster, context.event.sourceId)
      },
      updateState: (context: context) => {...context.state, bearing: Null.null},
    }),
  ],
)
