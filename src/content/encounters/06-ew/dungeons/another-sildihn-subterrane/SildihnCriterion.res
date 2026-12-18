open EncounterDefinition
let belladonna = "Aqueduct Belladonna"
let kaluk = "Aqueduct Kaluk"
let udumbara = "Aqueduct Udumbara"
let dullahan = "Sil'dihn Dullahan"
let armor = "Sil'dihn Armor"
let hellsNebula_condition = ({world}: SildihnState.context) =>
  world.player.isRole("healer") || world.player.isJob("BLU")

let pairs = dict{
  "7658": "779A",
  "7659": "779B",
  "765A": "779C",
  "765B": "779D",
  "7660": "77A2",
  "7661": "77A3",
  "7662": "77A4",
  "7666": "77A8",
  "766A": "77AC",
  "766E": "77B0",
  "766F": "77B1",
  "7670": "77B2",
  "7671": "77B3",
  "7672": "77B4",
  "7678": "77BA",
  "768C": "77BC",
  "768D": "77BE",
  "774F": "7772",
  "7750": "7773",
  "7751": "7774",
  "7752": "7775",
  "775A": "777D",
  "775E": "7781",
  "7766": "7789",
  "7767": "778A",
  "776C": "778F",
  "776E": "7791",
  "776F": "7792",
  "7957": "796F",
  "795B": "7973",
  "795C": "7974",
  "795D": "7975",
  "7960": "7978",
  "7961": "7979",
  "7962": "797A",
  "7963": "797B",
  "7964": "797C",
  "7965": "797D",
  "7966": "797E",
  "7968": "7980",
  "7969": "7981",
  "796A": "7982",
  "796B": "7983",
  "796C": "7984",
  "74AF": "76C5",
  "74AD": "76C4",
  "74B7": "76CA",
  "74BB": "76CD",
}

let buildRules = (idFor: CriterionActions.idFor) =>
  [
    onCast(
      "atropine-spore",
      {abilityId: One(idFor("7960")), source: belladonna},
      callout("global.getIn"),
    ),
    onCast(
      "frond-affront",
      {abilityId: One(idFor("7961")), source: belladonna},
      callout("global.lookAway"),
    ),
    onCast("deracinator", {abilityId: One(idFor("7962")), source: belladonna}, tankBuster({})),
    onCast("left-sweep", {abilityId: One(idFor("7964")), source: kaluk}, goRight()),
    onCast("right-sweep", {abilityId: One(idFor("7963")), source: kaluk}, goLeft()),
    onCast("creeping-ivy", {abilityId: One(idFor("7965")), source: kaluk}, getBehind()),
    onCast("honeyed-left", {abilityId: One(idFor("795B")), source: udumbara}, goRight()),
    onCast("honeyed-right", {abilityId: One(idFor("795C")), source: udumbara}, goLeft()),
    onCast("honeyed-front", {abilityId: One(idFor("795D")), source: udumbara}, getBehind()),
    onCast(
      "arboreal-storm",
      {abilityId: One(idFor("7957")), source: "Aqueduct Dryad"},
      callout("global.getOut"),
    ),
  ]
  ->Array.concat(SildihnSilkie.rules(idFor))
  ->Array.concat([
    onCast(
      "infernal-pain",
      {abilityId: One(idFor("7969")), source: dullahan},
      callout("global.bleedAoe", ~options={severity: Info}),
    ),
    onCast(
      "blighted-gloom",
      {abilityId: One(idFor("7966")), source: dullahan},
      callout("global.getOut"),
    ),
    onCast(
      "kings-will",
      {abilityId: One(idFor("7968")), source: dullahan},
      callout("bigAutos", ~options={severity: Info}),
    ),
    onCast(
      "hells-nebula",
      {abilityId: One(idFor("796C")), source: armor},
      callout("hpToOne", ~options={severity: Info}),
      ~options={condition: hellsNebula_condition},
    ),
    onCast(
      "infernal-weight",
      {abilityId: One(idFor("796B")), source: armor},
      callout("weightAoeIn", ~options={severity: Info}),
    ),
    onCast("dominion-slash", {abilityId: One(idFor("796A")), source: armor}, getBehind()),
  ])
  ->Array.concat(SildihnGladiator.rules(idFor))
  ->Array.concat(SildihnShadowcaster.rules(idFor))

let create = savage =>
  define({
    id: savage
      ? "ew-dungeon-another-sildihn-subterrane-savage"
      : "ew-dungeon-another-sildihn-subterrane",
    zoneId: Zone(savage ? "434" : "433"),
    initialState: SildihnState.initialState,
    triggers: buildRules(CriterionActions.pick(pairs, savage)),
  })
