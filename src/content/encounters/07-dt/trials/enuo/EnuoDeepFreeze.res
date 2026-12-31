open EncounterDefinition

let rule = (~abilityId, ~personal, ~away) => {
  let flares = Observation.castTargets(enemy("Enuo"), abilityId)
  Observation.on(flares).consume("deep-freeze", ~afterFirstMs=100.0, ({me, targets}) =>
    if targets->Array.length < 2 {
      MissingEvidence
    } else {
      let key = targets->Array.includes(me) ? personal : away
      Observation.show(key, ~options={...info, durationMs: 6000.0})
    }
  )
}
