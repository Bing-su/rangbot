open EncounterDefinition
module Data = EnuoExtremeState

let boss = "Enuo"
let info = {severity: Info}
let initialState = Data.initialState
let settings = EnuoExtremeSettings.settings

let rules =
  [
    onCast("raidwide", {abilityId: Many(["C381", "C334"]), source: boss}, aoe()),
    onCast("lightless-world", {abilityId: One("C36D"), source: boss}, bigAoe()),
    onCast("meltdown", {abilityId: One("C378"), source: boss}, callout("meltdown", ~options=info)),
    onActionExecution(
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
    EnuoDeepFreeze.rule(
      ~abilityId="C37C",
      ~personal="tankFlareKeepMoving",
      ~away="awayFromFlaresKeepMoving",
      ~field={
        read: (state: Data.state) => state.flareTargets,
        write: (state, flareTargets) => {...state, flareTargets},
      },
    ),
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
