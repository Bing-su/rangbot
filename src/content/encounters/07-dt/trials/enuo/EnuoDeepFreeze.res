open EncounterDefinition

let rule = (~abilityId, ~personal, ~away) => {
  let flares = Mechanic.castTargets(enemy("Enuo"), abilityId)
  Mechanic.on(flares, ~afterFirstMs=100.0).consume("deep-freeze", ({me, targets}) =>
    if targets->Array.length < 2 {
      MissingEvidence
    } else {
      let key = targets->Array.includes(me) ? personal : away
      Mechanic.show(key, ~options={...info, durationMs: 6000.0})
    }
  )
}
