module Input = CombatInputFixture
module Driver = EncounterDriver

let check = (raid, title, run) => Vitest.verify(raid ++ " " ++ title, run)
let checkAsync = (raid, title, run) => Vitest.verifyAsync(raid ++ " " ++ title, run)
let equal = (actual, expected) => actual->Vitest.expect->Vitest.equal(expected)
let partial = (actual, expected) => actual->Vitest.expect->Vitest.matches(expected)
let entry = DawntrailTimelineFixture.registryEntry
let definition = (registration: EncounterCompiler.registration) =>
  EncounterCompiler.unknown(registration.encounter)
let withInputs = (raid, inputs, ~sourceId=?, ~context=?, ()) =>
  Driver.runEncounter(definition(entry(raid)), inputs, sourceId, context)
let driver = (raid, sourceId, language, options) =>
  Driver.create({encounter: definition(entry(raid))}, sourceId, language, options)
let actor = (id, name): Input.actor => {id, name}
let boss = name => actor("40000001", name)
let zone = (sequence, name) => Input.zone(sequence, 0.0, name)->Driver.wire
let log = (sequence, atMs, line) => Input.log(sequence, atMs, line)->Driver.wire
let tick = (sequence, atMs) => Input.tick(sequence, atMs)->Driver.wire
let line = (atMs, text) => (atMs, Some(text))
let pause = atMs => (atMs, None)
let player = (sequence, atMs, id, name) =>
  log(sequence, atMs, "ChangePrimaryPlayer 02:" ++ id ++ ":" ++ name)
let cast = (sequence, atMs, ability, source, target, options) =>
  log(sequence, atMs, Input.cast(ability, source, target, options))
let snapshot = (run: Driver.driver, name) =>
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0, "zoneId": name}))->ignore
let scheduled = (sequence, events) =>
  events->Array.mapWithIndex(((atMs, line), index) => {
    let sequence = Int.toFloat(sequence + index)
    switch line {
    | Some(line) => log(sequence, atMs, line)
    | None => tick(sequence, atMs)
    }
  })
let alerts = (run: Driver.driver, index) =>
  run.frames->Array.get(index)->Option.getOrThrow->(frame => frame.SessionFrame.alerts)
let visible = (run: Driver.driver, suffix) =>
  run.upcoming()
  ->Array.find(row => row.id->String.endsWith(suffix))
  ->Option.map(row => row.remainingMs)
let translated = (instance, language, key) =>
  switch ContentRuntime.translate(instance, key, Some({language: language})) {
  | Translated({text}) => Some(text)
  | Missing(_) => None
  }
