let summerford = "./encounters/00-misc/summerford-test/SummerfordEncounter.res.js"
let lindwurm = "./encounters/07-dt/raids/r12s/R12sEncounter.res.js"

@send external errorMatches: (Vitest.matcher, string) => unit = "toThrow"

Vitest.verify("rejects a discovered function that was not created by defineEncounter", () => {
  let candidate = Replay.raw(() => {"id": "summerford", "zoneId": "86"})
  Vitest.expect(() => EncounterRegistry.registerEncounter(summerford, candidate))->errorMatches(
    `Expected an encounter exported with defineEncounter: ${summerford}`,
  )
})

let inspectLazy = (entry: EncounterRegistry.registration) =>
  Vitest.expect(() => entry.encounter)->errorMatches(
    "Encounter trigger IDs must be nonempty and unique",
  )

Vitest.verify("discovers encounter metadata before binding its rules", () => {
  let encounter = EncounterCompiler.defineEncounter({
    id: "lazy-content",
    zoneId: One("0086"),
    triggers: [{id: "", eventKind: "StartsUsing"}],
  })
  let entry = EncounterRegistry.registerEncounter(summerford, Replay.raw(encounter))
  LogTest.equal(entry.id, "lazy-content")
  LogTest.equal(entry.zoneIds, ["86"])
  inspectLazy(entry)
})

Vitest.verify("reads settings translations without binding the encounter triggers", () => {
  let encounter = EncounterCompiler.defineEncounter({
    id: "invalid-r12s",
    zoneId: One("52F"),
    settings: Replay.raw(R12sSettings.settings),
    triggers: [{id: "", eventKind: "StartsUsing"}],
  })
  let entry = EncounterRegistry.registerEncounter(lindwurm, Replay.raw(encounter))
  LogTest.equal(entry.catalogs.en.settings->Dict.get("title"), Some("R12S · Lindwurm"))
  inspectLazy(entry)
})

Vitest.verify(
  "rejects duplicate IDs before binding rules, while allowing shared territories",
  () => {
    let make = id =>
      EncounterCompiler.defineEncounter({
        id,
        zoneId: One("86"),
        triggers: [{id: "", eventKind: "StartsUsing"}],
      })
    let entries = Dict.fromArray([(summerford, make("first")), (lindwurm, make("second"))])
    LogTest.equal(EncounterRegistry.registerAll(entries)->Array.length, 2)
    entries->Dict.set(lindwurm, make("first"))
    Vitest.expect(() => EncounterRegistry.registerAll(entries))->errorMatches(
      "Duplicate encounter ID first: " ++ summerford ++ " and " ++ lindwurm,
    )
    Vitest.expect(() => make(""))->errorMatches("Too small")
  },
)
