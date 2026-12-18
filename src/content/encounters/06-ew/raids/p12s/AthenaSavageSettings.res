open EncounterSettings

let choices = names => names->Array.map(value => {value, labelKey: value})
let settings: definition = {
  titleKey: "title",
  options: [
    Select({
      id: "engravement1DropTower",
      labelKey: "engravement",
      defaultValue: "tower",
      choices: choices(["tetherbase", "quadrant", "clockwise", "tower"]),
    }),
    Select({
      id: "classicalConceptsPairOrder",
      labelKey: "classical",
      defaultValue: "shapeAndDebuff",
      choices: choices(["xsct", "cxts", "ctsx", "ctxs", "tcxs", "shapeAndDebuff"]),
    }),
    Toggle({id: "classicalConcepts2ActualNoFlip", labelKey: "noFlip", defaultValue: false}),
    Select({
      id: "pangenesisFirstTower",
      labelKey: "pangenesis",
      defaultValue: "agnostic",
      choices: choices(["agnostic", "not", "one"]),
    }),
  ],
}
