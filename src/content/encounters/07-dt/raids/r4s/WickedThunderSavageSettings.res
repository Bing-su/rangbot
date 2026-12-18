open EncounterSettings

let none = {value: "none", labelKey: "none"}
let dn = {value: "DN", labelKey: "dn"}
let settings: definition = {
  titleKey: "title",
  options: [
    Select({
      id: "sunrise",
      labelKey: "sunrise",
      descriptionKey: "sunriseDescription",
      defaultValue: "none",
      choices: [none, {value: "snakePrio", labelKey: "snakePrio"}],
    }),
    Toggle({
      id: "sunriseUptime",
      labelKey: "sunriseUptime",
      descriptionKey: "sunriseUptimeDescription",
      defaultValue: false,
    }),
    Select({
      id: "ionCluster",
      labelKey: "ionCluster",
      descriptionKey: "ionClusterDescription",
      defaultValue: "none",
      choices: [none, dn],
    }),
    Select({
      id: "witchHunt",
      labelKey: "witchHunt",
      descriptionKey: "witchHuntDescription",
      defaultValue: "none",
      choices: [none, dn],
    }),
  ],
}
