open EncounterDefinition

let pomanders = Map.fromArray([
  (1.0, "safety"),
  (2.0, "sight"),
  (3.0, "strength"),
  (4.0, "steel"),
  (5.0, "affluence"),
  (6.0, "flight"),
  (7.0, "alteration"),
  (8.0, "purity"),
  (9.0, "fortune"),
  (10.0, "witching"),
  (11.0, "serenity"),
  (14.0, "intuition"),
  (15.0, "raising"),
  (36.0, "haste"),
  (37.0, "purification"),
  (38.0, "devotion"),
])

let incense = Map.fromArray([
  ("23F8", Map.fromArray([(5.0, "poisonfruit")])),
  ("282F", Map.fromArray([(4.0, "mazeroot"), (5.0, "barkbalm")])),
])

let encounter = define({
  id: "dt-deep-dungeon-pilgrims-traverse",
  zoneId: Zones(["501", "502", "503", "504", "505", "506", "507", "508", "509", "50A"]),
  triggers: [
    DeepDungeonRules.mimicSpawn(Many(["14264", "14265", "14266"])),
    DeepDungeonRules.mimicInterrupt("mimic-malice", "AF34"),
    DeepDungeonRules.duplicateItem("duplicate-pomander", One("1C36"), (_, number) =>
      pomanders->Map.get(number)
    ),
    DeepDungeonRules.duplicateItem(
      "duplicate-incense",
      Many(incense->Map.keys->Array.fromIterator),
      (id, number) => incense->Map.get(id)->Option.flatMap(items => items->Map.get(number)),
    ),
    DeepDungeonRules.passage,
  ],
})
