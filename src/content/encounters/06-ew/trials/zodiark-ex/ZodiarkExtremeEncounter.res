open EncounterDefinition
module Data = ZodiarkState

let cast = castFrom(Data.zodiark)

let rules = [
  cast("ania", One("6B63"), tankBusterSwap(~options={swapWithoutTarget: true}, ())),
  cast("kokytos", One("6C60"), bigAoe()),
  cast("phobos", One("67F0"), callout("global.bleedAoe")),
  bindAbility({
    id: "algedon-knockback",
    eventKind: StartsUsing,
    match: {abilityId: One("67EE"), source: Data.zodiark},
    delayMs: Fixed(3000.0),
    response: knockback(),
  }),
  bindAbility({
    id: "styx",
    eventKind: StartsUsing,
    match: {abilityId: One("67F3"), source: Data.zodiark},
    postRun: ({state}: Data.context) => {
      state: {...state, styxCount: min(state.styxCount + 1, 9)},
      alerts: [
        authoredAlert("styx")->withValues(dict{"count": Numeric(Int.toFloat(state.styxCount))}),
      ],
    },
  }),
  bindAbility({
    id: "adds-cleared-progress",
    eventKind: ActionEffect,
    match: {abilityId: One("67E9"), source: Data.zodiark},
    // Successful adds follow four Paradeigmas, the first Styx, and the first Adikia.
    updateState: ({state}: Data.context) => {
      ...state,
      paradeigmaNumber: max(state.paradeigmaNumber, 4),
      styxCount: max(state.styxCount, 7),
      seenAdikia: true,
    },
  }),
  bindCombatantName({
    id: "roiling-darkness",
    eventKind: AddedCombatant,
    match: {name: "Roiling Darkness"},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("killAdds"),
  }),
]

let encounter = define({
  id: "ew-trial-zodiark-ex",
  zoneId: Zone("3E1"),
  initialState: Data.initialState,
  triggers: rules
  ->Array.concat(ZodiarkParadeigma.rules)
  ->Array.concat(ZodiarkSigils.rules)
  ->Array.concat(ZodiarkEclipse.rules),
})
