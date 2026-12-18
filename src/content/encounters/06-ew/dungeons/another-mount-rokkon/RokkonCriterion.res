open EncounterDefinition
let pairs = dict{
  "8412": "8439",
  "8413": "843A",
  "8415": "843C",
  "8417": "843E",
  "8418": "843F",
  "8419": "8440",
  "8505": "8539",
  "8506": "853A",
  "8511": "8541",
  "8525": "854B",
  "8531": "8553",
  "8653": "8665",
  "8654": "8666",
  "8655": "8667",
  "8656": "8668",
  "8658": "866A",
  "8659": "866B",
  "8660": "8672",
  "8661": "8673",
  "8662": "8674",
  "8663": "8675",
  "8664": "8676",
  "8685": "8688",
  "8686": "8689",
  "865A": "866C",
  "841A": "8441",
  "83F9": "8420",
  "83FA": "8421",
  "841B": "8442",
  "840B": "8432",
  "840C": "8433",
  "840D": "8434",
  "865C": "866E",
  "865D": "866F",
  "865E": "8670",
  "851B": "8546",
  "85E0": "860C",
  "85E3": "860D",
  "85D1": "8600",
  "85D4": "8603",
  "85DC": "8608",
  "85DD": "8609",
  "85DA": "8607",
  "85CA": "85F9",
}

let buildRules = (savage, idFor: CriterionActions.idFor) =>
  RokkonOrdinary.rules(idFor)
  ->Array.concat(RokkonShishio.rules(idFor))
  ->Array.concat(RokkonGorai.rules(idFor))
  ->Array.concat(RokkonMoko.rules(savage, idFor))
  ->Array.concat(RokkonShadow.rules(idFor))

let create = savage =>
  define({
    id: savage ? "ew-dungeon-another-mount-rokkon-savage" : "ew-dungeon-another-mount-rokkon",
    zoneId: Zone(savage ? "484" : "483"),
    settings: RokkonSettings.settings,
    initialState: RokkonState.initialState,
    triggers: buildRules(savage, CriterionActions.pick(pairs, savage)),
  })
