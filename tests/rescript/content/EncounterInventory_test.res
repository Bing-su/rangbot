@send external throws: (Vitest.matcher, string) => unit = "toThrow"

Vitest.verify("keeps compiled encounter discovery in sync with authored assets", () => {
  let directory = "encounters/zone"
  let source = directory ++ "/ZoneEncounter.res"
  let compiled = source ++ ".js"
  let catalog = directory ++ "/en.toml"
  let discover = ViteContent.encounterDirectories
  LogTest.equal(discover([compiled, catalog, source]), [directory])
  Vitest.expect(() => discover([compiled]))->throws("Stale compiled encounter")
  Vitest.expect(() => discover([source]))->throws("Missing compiled encounter")
  Vitest.expect(() => discover([catalog]))->throws("Missing *Encounter.res")
  Vitest.expect(() => discover([source, compiled, directory ++ "/SecondEncounter.res"]))->throws(
    "Multiple encounter modules",
  )
})
