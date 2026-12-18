open EncounterDefinition
open! SouthHornState
module Rules = SouthHornRules

let combined = "Dead Stars"
// Landings reported after this window belong to a later jump.
let vengefulLandingWindowMs = 8000.0

let vengefulWarning = (direction, strategy) => {
  let appearance = {durationMs: 7500.0, severity: Info}
  let waymark = switch direction {
  | "N" => Some("A")
  | "SW" => Some("2/3")
  | "SE" => Some("C/D")
  | _ => None
  }
  switch (strategy, waymark) {
  | ("direction", _) => authoredAlert("global.dir" ++ direction, ~options=appearance)
  | ("waymark", Some(waymark)) =>
    authoredAlert("vengefulWaymark", ~options={...appearance, values: dict{"waymark": waymark}})
  | _ =>
    authoredAlert(
      "vengefulCombined",
      ~options={
        ...appearance,
        values: dict{"waymark": waymark->Option.getOr("???"), "direction": direction},
      },
    )
  }
}
let deadStarsBossTether_condition = ({world, event}: context) =>
  world.player.matches(event.sourceId)
let deadStarsBossTether_postRun = ({event}: context): decision<state> => {
  alerts: [
    authoredAlert(
      "deadStarsTetheredBoss",
      ~options={...Rules.info, values: dict{"boss": event.target}},
    ),
  ],
}
let deadStarsVengefulStart_updateState = ({state, nowMs}: context) => {
  ...state,
  vengeful: Null.make({atMs: nowMs, first: Null.null}),
}
let deadStarsVengefulImpact_updateState = ({state}: context) => {...state, vengeful: Null.null}
let deadStarsFistfightAoe_delayMs = ReactionTiming.beforeCastEnds(5200.0)
let deadStarsCollateralDamageSpread_delayMs = ({event}: context) => event.castTimeMs +. 2000.0

let vengefulLandings = Rules.abilityExtraDecision({
  id: "dead-stars-vengeful-landings",
  eventKind: AbilityExtra,
  match: {id: "A5B4", dataFlag: 1},
  postRun: ({event, state, nowMs, context}: context) =>
    switch (state.vengeful->Null.toOption, Input.point(event.x, event.y)) {
    | (Some(wave), Some({x, y})) if nowMs -. wave.atMs <= vengefulLandingWindowMs =>
      switch wave.first->Null.toOption {
      | None =>
        Some({
          state: {
            ...state,
            vengeful: Null.make({...wave, first: Null.make({actorId: event.sourceId, x, y})}),
          },
        })
      | Some(first) if first.actorId == event.sourceId => None
      | Some(first) =>
        let middle: Compass.point = {x: (first.x +. x) /. 2.0, y: (first.y +. y) /. 2.0}
        let next = {...state, vengeful: Null.null}
        switch Compass.bearingRadians(starsCenter, middle) {
        | None => Some({state: next, diagnostic: InsufficientEvidence})
        | Some(bearing) =>
          let alert = vengefulWarning(
            direction8(bearing),
            context.options.deadStarsVengefulDirection,
          )
          Some({state: next, alerts: [alert]})
        }
      }
    | _ => None
    },
})

let rules =
  SouthStarsOoze.rules
  ->Array.concat(SouthStarsSnowball.rules)
  ->Array.concat(SouthStarsTargets.rules)
  ->Array.concat([
    onCast(
      "dead-stars-decisive-battle-and-aoes",
      {source: "Phobos", abilityId: Many(["A5FC", "A5D9", "A5E5"])},
      aoe(),
    ),
    bindTether({
      id: "dead-stars-boss-tether",
      eventKind: Tether,
      match: {id: One("00F9")},
      condition: deadStarsBossTether_condition,
      postRun: deadStarsBossTether_postRun,
    }),
    bindAbilitySources({
      id: "dead-stars-three-body-problem",
      eventKind: StartsUsing,
      match: {sources: Many(starsTrio), abilityId: One("A5B5")},
      alert: authoredAlert("deadStarsOutOfHitbox", ~options={severity: Info}),
    }),
    bindAbilitySources({
      id: "dead-stars-vengeful-start",
      eventKind: ActionEffect,
      match: {sources: Many(starsTrio), abilityId: One("A5BC")},
      suppressMs: Fixed(1000.0),
      updateState: deadStarsVengefulStart_updateState,
    }),
    vengefulLandings,
    bindAbilitySources({
      id: "dead-stars-vengeful-impact",
      eventKind: ActionEffect,
      match: {sources: Many(starsTrio), abilityId: Many(["A5BD", "A5BE", "A5BF"])},
      updateState: deadStarsVengefulImpact_updateState,
    }),
    onCast(
      "dead-stars-delta-attack",
      {source: "Phobos", abilityId: One("A5FD")},
      bigAoe(~options={durationMs: 7000.0}, ()),
    ),
    bindAbility({
      id: "dead-stars-fistfight",
      eventKind: StartsUsing,
      match: {source: "Phobos", abilityId: One("A5E7")},
      alert: authoredAlert("outOfMiddleGroups", ~options={severity: Info}),
    }),
    bindAbility({
      id: "dead-stars-fistfight-aoe",
      eventKind: StartsUsing,
      match: {source: combined, abilityId: One("A5E9")},
      suppressMs: Fixed(1000.0),
      delayMs: Computed(deadStarsFistfightAoe_delayMs),
      response: bigAoe(),
    }),
    bindAbility({
      id: "dead-stars-collateral-damage",
      eventKind: StartsUsing,
      match: {source: combined, abilityId: One("A5ED")},
      alert: authoredAlert("jetsThenSpread", ~options={severity: Info}),
    }),
    bindAbility({
      id: "dead-stars-collateral-damage-spread",
      eventKind: StartsUsing,
      match: {source: combined, abilityId: One("A5ED")},
      delayMs: Computed(deadStarsCollateralDamageSpread_delayMs),
      alert: authoredAlert("global.spread"),
    }),
  ])
