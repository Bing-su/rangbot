open EncounterDefinition
open! SouthHornState
module Rules = SouthHornRules

type tetherSnapshot = {complete: bool, personal: bool}
let tetherEvidenceAgeMs = 750.0

let ownerPosition = ({world, event}: captured<tetherSnapshot>, query): option<Compass.point> =>
  switch query
  ->PositionQueryFields.positions
  ->Option.flatMap(positions =>
    positions->Array.find(({actorId}) => world.actor(Some(event.sourceId)).matches(actorId))
  ) {
  | Some({x, y}) => Some({x, y})
  | None =>
    ActorPositionEvidence.available(
      world.actorPosition,
      event.sourceId,
      tetherEvidenceAgeMs,
    )->Option.map(({x, y}): Compass.point => {x, y})
  }

let deadStarsIceboundStart_updateState = ({state}: context) => {...state, starsSnowballs: []}
let deadStarsSnowballFlightKnockback_delayMs = ReactionTiming.beforeCastEnds(700.0)
let deadStarsAvalaunchTethers_condition = ({state, event}: captured<tetherSnapshot>) =>
  state.starsSnowballs->Array.length < 2 &&
    !(state.starsSnowballs->Array.some(({source}) => source == event.sourceId))
let deadStarsAvalaunchTethers_updateState = ({state, event}: captured<tetherSnapshot>) => {
  ...state,
  starsSnowballs: state.starsSnowballs->Array.concat([
    {source: event.sourceId, target: event.targetId},
  ]),
}
let deadStarsAvalaunchTethers_capture = (
  {state, world, event}: captured<tetherSnapshot>,
): tetherSnapshot => {
  complete: state.starsSnowballs->Array.length == 2,
  personal: world.player.matches(event.targetId),
}
let deadStarsAvalaunchTethers_request = (context: captured<tetherSnapshot>) =>
  if !context.capture.personal || ownerPosition(context, None)->Option.isSome {
    None
  } else {
    Some(
      PositionQueryFields.actors({
        actorIds: [context.event.sourceId],
        maxAgeMs: tetherEvidenceAgeMs,
        timeoutMs: tetherEvidenceAgeMs,
      }),
    )
  }
let deadStarsAvalaunchTethers_postRun = (
  {capture, query, world, state} as context: captured<tetherSnapshot>,
): Rules.result => {
  if capture.personal {
    let bearing =
      ownerPosition(context, query)->Option.flatMap(Compass.bearingRadians(starsCenter, _))
    switch bearing {
    | None => Some(Rules.alert("snowballKnockback"))
    | Some(bearing) =>
      let direction = rotate8(direction8(bearing), 4.0)
      Some({
        alerts: [
          authoredAlert(
            "snowballPersonalKnockback",
            ~options={severity: Alarm, values: dict{"direction": direction}},
          ),
        ],
      })
    }
  } else if (
    !capture.complete ||
    state.starsSnowballs->Array.some(({target}) => world.player.matches(target))
  ) {
    None
  } else {
    Some(Rules.alert("snowballKnockback"))
  }
}

let rules = [
  bindAbility({
    id: "dead-stars-icebound-start",
    eventKind: StartsUsing,
    match: {source: "Nereid", abilityId: One("A636")},
    updateState: deadStarsIceboundStart_updateState,
  }),
  bindAbility({
    id: "dead-stars-snowball-flight-positions",
    eventKind: StartsUsing,
    match: {source: "Nereid", abilityId: One("A5CE")},
    alert: authoredAlert("snowballWildCharge", ~options={severity: Info}),
  }),
  bindAbility({
    id: "dead-stars-snowball-flight-knockback",
    eventKind: StartsUsing,
    match: {source: "Nereid", abilityId: One("A5CE")},
    delayMs: Computed(deadStarsSnowballFlightKnockback_delayMs),
    response: knockback(),
  }),
  Rules.positionTetherDecision({
    id: "dead-stars-avalaunch-tethers",
    eventKind: Tether,
    match: {id: One("00F6")},
    condition: deadStarsAvalaunchTethers_condition,
    updateState: deadStarsAvalaunchTethers_updateState,
    capture: deadStarsAvalaunchTethers_capture,
    request: deadStarsAvalaunchTethers_request,
    postRun: deadStarsAvalaunchTethers_postRun,
  }),
]
