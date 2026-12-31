open EncounterDefinition
module S = EncounterScope
module Driver = EncounterDriver
module Input = CombatInputFixture

let definition = S.define(
  ~id="probe",
  ~zoneId=Zone("123"),
  ~initialState=R12sState.initialState,
  ScopedReplication.rules,
)
Vitest.verify("shared phase, local clones and delayed lock survive a module boundary", () => {
  let catalog = "[messages]\nphase='Phase'\nlock='Lock'\ncheck='Check'"
  let compiled = EncounterCompiler.compileEncounter(
    compilerInput(definition),
    None,
    {en: catalog, ko: catalog},
  )
  let d = Driver.create({encounter: Replay.raw(compiled.encounter)}, "probe", None, None)
  d.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0, "zoneId": "123"}))->ignore
  let log = (time, line) => d.log(time, line)->ignore
  let boss: Input.actor = {id: "40000001", name: "Lindwurm"}
  log(1.0, "ChangePrimaryPlayer 02:10000001:Player")
  log(2.0, Input.cast("B4DC", boss, None, None))
  [
    "100:80",
    "120:80",
    "120:100",
    "120:120",
    "100:120",
    "80:120",
    "80:100",
    "80:80",
  ]->Array.forEachWithIndex((point, i) => {
    let source = "4000001" ++ Int.toString(i)
    let target = "1000000" ++ Int.toString(i + 1)
    log(
      5000.0 +. Int.toFloat(i),
      "AddCombatant 03:" ++
      source ++
      ":Understudy:0:64:0000:0::0:0:1:1:0:0:0:0:" ++
      point ++ ":0:0",
    )
    log(
      5001.0 +. Int.toFloat(i),
      "Tether 23:" ++ source ++ ":Understudy:" ++ target ++ ":Player:0000:0000:0175:0000:0000:0000",
    )
  })
  log(5100.0, Input.action("B4D8", boss, None))
  log(5150.0, "Tether 23:40000010:Understudy:10000001:Player:0000:0000:0175:0000:0000:0000")
  d.tick(5200.0)->ignore
  log(5300.0, Input.cast("B4EC", boss, None, None))
  LogTest.equal(d.failures, [])
  LogTest.equal(
    d.alerts->Array.map(a => (a.messageKey, a.dueMs)),
    [("phase", 2.0), ("lock", 5200.0), ("check", 5300.0)],
  )
})
