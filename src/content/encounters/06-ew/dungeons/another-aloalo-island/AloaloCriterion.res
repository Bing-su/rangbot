open EncounterDefinition
let pairs = dict{
  "8889": "8BE0",
  "8948": "8965",
  "8949": "8966",
  "8959": "8976",
  "8C6E": "8BC7",
  "8C63": "8BC8",
  "8BB8": "8BC9",
  "8C64": "8BCC",
  "8BB9": "8BCA",
  "8BBD": "8C4B",
  "8BBF": "8BCE",
  "8BBE": "8BCD",
  "8C65": "8BD1",
  "8BBB": "8C4F",
  "8AAB": "8ADB",
  "8AAC": "8ADC",
  "8ABC": "8AE0",
  "8AC1": "8AE1",
  "8C4C": "8BD2",
  "8C4D": "8BD3",
  "8BC1": "8BD4",
  "8BC5": "8C3A",
  "8C6F": "8C3C",
  "8C4E": "8C39",
  "88AE": "8C05",
  "8D2E": "8D2F",
  "888B": "8BE2",
  "888C": "8BE3",
  "888D": "8BE4",
  "888E": "8BE5",
  "8CDE": "8CE0",
  "88AD": "8C04",
  "8D1A": "8D1C",
  "894B": "8968",
  "894D": "8927",
  "894E": "896B",
  "8CBC": "8CBF",
  "894A": "8967",
}

let buildRules = (savage, idFor: CriterionActions.idFor) =>
  AloaloCriterionOrdinary.rules(idFor)
  ->Array.concat(AloaloCriterionTrash.rules(idFor, savage))
  ->Array.concat(AloaloCriterionKetuduke.rules(savage, idFor))
  ->Array.concat(AloaloCriterionLala.rules(idFor))
  ->Array.concat(AloaloCriterionReload.rules(idFor))
  ->Array.concat(AloaloCriterionStatice.rules(idFor))

let create = savage =>
  define({
    id: savage ? "ew-dungeon-another-aloalo-island-savage" : "ew-dungeon-another-aloalo-island",
    zoneId: Zone(savage ? "49C" : "49B"),
    initialState: AloaloCriterionState.initialState,
    triggers: buildRules(savage, CriterionActions.pick(pairs, savage)),
  })
