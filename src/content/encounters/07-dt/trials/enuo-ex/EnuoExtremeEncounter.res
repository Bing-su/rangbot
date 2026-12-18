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
    onCast("meltdown", {abilityId: One("C378"), source: boss}, callout("meltdown", ~options=info)),
    onActionEffect(
      "chains-of-condemnation",
      {abilityId: One("C378"), source: boss},
      callout("stopThenSpread", ~options={durationMs: 5000.0, countdownMs: 2000.0}),
      ~suppressMs=5000.0,
    ),
    onCast(
      "airy-emptiness",
      {abilityId: One("C370"), source: boss},
      callout("global.stackWithPartner", ~options=info),
    ),
    onCast(
      "healer-groups",
      {abilityId: Many(["C371", "C37D"]), source: boss},
      callout("global.healerGroups", ~options=info),
    ),
    bindAbility({
      id: "deep-freeze",
      eventKind: StartsUsing,
      match: {abilityId: One("C37C"), source: boss},
      delayMs: Fixed(100.0),
      task: {key: _ => "flares", policy: KeepPending},
      updateState: collectFlare,
      postRun: announceFlares,
    }),
    onCast("dimension-zero", {abilityId: One("C37F"), source: boss}, callout("global.stackMarker")),
    onTether(
      "endless-chase",
      Many(["0194", "0195"]),
      callout("chasingPuddle", ~options={...info, durationMs: 13800.0, countdownMs: 13800.0}),
      ~condition=isTarget,
      ~suppressMs=8000.0,
    ),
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
