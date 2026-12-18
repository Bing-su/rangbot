open EncounterDefinition
module Data = EnuoExtremeState

let boss = "Enuo"
let info = {severity: Info}
let initialState = Data.initialState
let settings = EnuoExtremeSettings.settings

let collectFlare = ({state, event}: Data.partnerContext) =>
  state.flareTargets->Array.includes(event.targetId)
    ? state
    : {...state, flareTargets: state.flareTargets->Array.concat([event.targetId])}

let announceFlares = ({state, world}: Data.partnerContext): decision<Data.state> => {
  let next = {...state, flareTargets: []}
  if state.flareTargets->Array.length < 2 {
    {state: next, diagnostic: InsufficientEvidence}
  } else {
    let personal = state.flareTargets->Array.some(world.player.matches)
    let key = personal ? "tankFlareKeepMoving" : "awayFromFlaresKeepMoving"
    {state: next, alerts: [authoredAlert(key, ~options={...info, durationMs: 6000.0})]}
  }
}

let rules =
  [
    onCast("raidwide", {abilityId: Many(["C381", "C334"]), source: boss}, aoe()),
    onCast("lightless-world", {abilityId: One("C36D"), source: boss}, bigAoe()),
    bindAbility({
      id: "meltdown",
      eventKind: StartsUsing,
      match: {abilityId: One("C378"), source: boss},
      alert: authoredAlert("meltdown", ~options=info),
    }),
    bindAbility({
      id: "chains-of-condemnation",
      eventKind: ActionEffect,
      match: {abilityId: One("C378"), source: boss},
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("stopThenSpread", ~options={durationMs: 5000.0, countdownMs: 2000.0}),
    }),
    bindAbility({
      id: "airy-emptiness",
      eventKind: StartsUsing,
      match: {abilityId: One("C370"), source: boss},
      alert: authoredAlert("global.stackWithPartner", ~options=info),
    }),
    bindAbility({
      id: "healer-groups",
      eventKind: StartsUsing,
      match: {abilityId: Many(["C371", "C37D"]), source: boss},
      alert: authoredAlert("global.healerGroups", ~options=info),
    }),
    bindAbility({
      id: "deep-freeze",
      eventKind: StartsUsing,
      match: {abilityId: One("C37C"), source: boss},
      delayMs: Fixed(100.0),
      task: {key: _ => "flares", policy: KeepPending},
      updateState: collectFlare,
      postRun: announceFlares,
    }),
    bindAbility({
      id: "dimension-zero",
      eventKind: StartsUsing,
      match: {abilityId: One("C37F"), source: boss},
      alert: authoredAlert("global.stackMarker"),
    }),
    bindTether({
      id: "endless-chase",
      eventKind: Tether,
      match: {id: Many(["0194", "0195"])},
      condition: isTarget,
      suppressMs: Fixed(8000.0),
      alert: authoredAlert(
        "chasingPuddle",
        ~options={...info, durationMs: 13800.0, countdownMs: 13800.0},
      ),
    }),
  ]
  ->Array.concat(EnuoExtremePositions.rules)
  ->Array.concat(EnuoExtremeGaze.rules)
  ->Array.concat(EnuoExtremeAdds.rules)

let encounter = define({
  id: "dt-trial-enuo-ex",
  zoneId: Zone("552"),
  settings,
  initialState,
  triggers: rules,
})
