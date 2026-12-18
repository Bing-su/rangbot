open EncounterDefinition

let protomanders = Map.fromArray([
  (20.0, "lethargy"),
  (21.0, "storms"),
  (22.0, "dread"),
  (23.0, "safety"),
  (24.0, "sight"),
  (25.0, "strength"),
  (26.0, "steel"),
  (27.0, "affluence"),
  (28.0, "flight"),
  (29.0, "alteration"),
  (30.0, "purity"),
  (31.0, "fortune"),
  (32.0, "witching"),
  (33.0, "serenity"),
  (34.0, "intuition"),
  (35.0, "raising"),
])
let demiclones = Map.fromArray([(1.0, "unei"), (2.0, "doga"), (3.0, "onion")])
let clone = "Meracydian Clone"
let encounter = define({
  id: "ew-deep-dungeon-eureka-orthos",
  zoneId: Zones(["44B", "44C", "44D", "44E", "44F", "450", "451", "452", "453", "454"]),
  triggers: [
    DeepDungeonRules.mimicSpawn(One("2566")),
    DeepDungeonRules.mimicInterrupt("mimic-infatuation", "801E"),
    DeepDungeonRules.duplicateItem("duplicate-protomander", One("1C36"), (_, number) =>
      protomanders->Map.get(number)
    ),
    DeepDungeonRules.duplicateItem("duplicate-demiclone", One("282F"), (_, number) =>
      demiclones->Map.get(number)
    ),
    DeepDungeonRules.passage,
    onCast(
      "petrifaction",
      {abilityId: One("7FD1"), source: "Lamia Queen"},
      callout("global.lookAway"),
    ),
    onCast(
      "meracydian-berserk",
      {abilityId: One("7FCB"), source: clone},
      callout("interruptClone"),
      ~options={condition: DeepDungeonRules.hasSilence},
    ),
    onCast("allagan-meteor", {abilityId: One("7FCE"), source: clone}, callout("global.getOut")),
  ],
})
