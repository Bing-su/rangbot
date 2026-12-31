open RegistryCases
let routes = EncounterRegistry.registry->EncounterRegistry.routes->EncounterRouter.prepare
Vitest.verify("each registered ID has exactly one gameplay or timeline scenario", () => {
  let ids = probes->Array.map(p => p.id)
  let registered = routes->Array.map(r => r.id)
  ids->Array.sort(String.compare)
  registered->Array.sort(String.compare)
  LogTest.equal(ids, registered)
})
routes->Array.forEach(route => {
  let probe = lookup(route.id)
  let group = batch(route)
  route.zoneIds->Array.forEach(zone =>
    Vitest.verify(
      group ++ " " ++ route.id ++ " " ++ zone,
      () => RegistryProbe.verify(routes, route, probe, zone),
    )
  )
})
