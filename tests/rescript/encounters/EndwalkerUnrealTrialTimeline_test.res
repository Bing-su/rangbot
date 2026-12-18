open TimelineFixture

@module("#src/content/encounters/06-ew/trials/sophia-un/timeline.kdl?raw")
external sophiaUnKdl: string = "default"
@module("$project/tests/fixtures/cactbot/sophia-un.txt?raw")
external sophiaUnSource: string = "default"
let sophiaUn = load("sophia-un", sophiaUnKdl, sophiaUnSource)

@module("#src/content/encounters/06-ew/trials/zurvan-un/timeline.kdl?raw")
external zurvanUnKdl: string = "default"
@module("$project/tests/fixtures/cactbot/zurvan-un.txt?raw")
external zurvanUnSource: string = "default"
let zurvanUn = load("zurvan-un", zurvanUnKdl, zurvanUnSource)

@module("#src/content/encounters/06-ew/trials/ultima-un/timeline.kdl?raw")
external ultimaKdl: string = "default"
@module("$project/tests/fixtures/cactbot/ultima-un.txt?raw")
external ultimaSource: string = "default"
let ultima = load("ultima-un", ultimaKdl, ultimaSource)

module Driver = EncounterDriver
module Input = CombatInputFixture
type cueBinding = {
  messageKey: string,
  entryId: string,
  beforeMs: float,
  suppression?: EncounterCompiler.suppression,
}
external asCueBinding: EncounterCompiler.output => cueBinding = "%identity"
external encounterInput: EncounterCompiler.encounter => unknown = "%identity"
let registration = name =>
  EncounterRegistry.registry->Array.find(entry => entry.id == name)->Option.getOrThrow
let bindings = (entry: EncounterRegistry.registration, key) =>
  entry.encounter.timelineTriggers
  ->Array.map(asCueBinding)
  ->Array.filter(rule => rule.messageKey == key)
let driver = (entry: EncounterRegistry.registration, id, zone, observedPull) => {
  let run = Driver.create({encounter: encounterInput(entry.encounter)}, id, None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, zone)))->ignore
  if observedPull {
    run.log(0.0, "260 104:0:0:1:0")->ignore
  }
  run.log(0.0, "260 104:0:1:0:1")->ignore
  equal(run.upcoming()->Array.length > 0, observedPull)
  run
}
let hit = (run: Driver.driver, atMs, name, id) => {
  let source: Input.actor = {id: "40000001", name}
  run.log(atMs, Input.action(id, source, Some({targetIndex: 1.0, targetCount: 2.0})))->ignore
}
let hasUpcoming = (run: Driver.driver, id, remainingMs) =>
  equal(run.upcoming()->Array.some(row => row.id == id && row.remainingMs == remainingMs), true)
let fromPhase = (signal: TimelineScopes.signal, id) =>
  signal.from->Option.mapOr(false, from => from->String.includes(id))
let repeatSignal = (row: Source.sourceRow, atMs, beforeMs): Source.comparedSignal => {
  let signal = row.signal->Option.getOrThrow
  {kind: signal.kind, fields: signal.fields, atMs: Some(atMs), beforeMs, afterMs: Some(row.afterMs)}
}

module Sophia = {
  let fixture = sophiaUn
  let entry = registration("ew-trial-sophia-un")

  Vitest.verify("preserves Sophia's source schedule and Execute jump on the same clock", () => {
    requireSource(fixture)
    let jump = fixture.rows->Array.find(row => row.jump->Option.isSome)->Option.getOrThrow
    let main = phase(fixture, "fight/main")
    let repeat =
      main.enter->Array.find(signal => fromPhase(signal, "fight/main"))->Option.getOrThrow
    let events = fixture.rows->Array.map(row => row === jump ? {...row, signal: None} : row)
    Source.scheduleMatches(events, Source.phaseBody(main), 0.0)
    equal(Source.authoredSignal(repeat), repeatSignal(jump, jump.atMs, jump.beforeMs))
    equal(repeat.resumeAtMs->Option.map(jumpTarget), jump.jump->Option.map(value => value.target))
  })

  [false, true]->Array.forEach(observedPull => {
    Vitest.verify(
      "starts the intermission clock on Cloudy Heavens with pull observed: " ++
      Bool.toString(observedPull),
      () => {
        let run = driver(entry, "sophia-cloudy-heavens", "461", observedPull)
        hit(run, 90000.0, "Sophia", "7DB8")
        hasUpcoming(run, "fight/main/horizontal-kenoma-vertical-kenoma-1209", 10300.0)
      },
    )
  })

  // Source timelineTriggers define the cue lead times.
  [
    ("Gnosis", "global.knockback", 5000.0),
    ("Onrush", "avoidDash", 5000.0),
    ("Cintamani", "global.aoe", 4000.0),
    ("Dischordant Cleansing", "cleansingPartners", 6000.0),
    ("Quasar (Snapshot)", "baitMeteors", 6000.0),
  ]->Array.forEach(((name, messageKey, lead)) => {
    Vitest.verify(`binds ${messageKey} to every corresponding source row`, () => {
      let expected =
        fixture.rows
        ->Array.filter(row => row.visible && row.name->String.includes(name))
        ->Array.map(row => ("fight/main/" ++ row.id, lead))
      equal(expected->Array.length > 0, true)
      equal(bindings(entry, messageKey)->Array.map(rule => (rule.entryId, rule.beforeMs)), expected)
    })
  })
}

module Zurvan = {
  let fixture = zurvanUn
  let entry = registration("ew-trial-zurvan-un")

  Vitest.verify(
    "preserves Zurvan's source schedule, observed repeats, and earlier Soar correction",
    () => {
      requireSource(fixture)
      let main = phase(fixture, "fight/main")
      let repeats = main.enter->Array.filter(signal => fromPhase(signal, "fight/main"))
      let jumps = fixture.rows->Array.filter(row => row.jump->Option.isSome)
      equal(jumps->Array.length, 3)
      equal(repeats->Array.length, jumps->Array.length)
      jumps->Array.forEach(jump => {
        let repeat =
          repeats->Array.find(signal => signal.atMs == Some(jump.atMs))->Option.getOrThrow
        // The earlier Soar at 283.1s has priority through its 30-second late window.
        let beforeMs = jump.name == "Soar" ? jump.atMs -. 313100.0 : jump.beforeMs
        equal(Source.authoredSignal(repeat), repeatSignal(jump, jump.atMs, beforeMs))
        equal(
          repeat.resumeAtMs->Option.map(jumpTarget),
          jump.jump->Option.map(value => value.target),
        )
      })
      let events =
        fixture.rows->Array.map(row => row.jump->Option.isSome ? {...row, signal: None} : row)
      Source.scheduleMatches(events, Source.phaseBody(main), 0.0)
    },
  )

  [false, true]->Array.forEach(observedPull => {
    Vitest.verify(
      "recovers the Purge schedule and the next Metal Cutter warning with pull observed: " ++
      Bool.toString(observedPull),
      () => {
        let run = driver(entry, "zurvan-purge", "485", observedPull)
        hit(run, 30000.0, "Zurvan", "8559")
        hasUpcoming(run, "fight/main/metal-cutter-617", 21100.0)
        equal(run.tick(47099.0).alerts, [])
        run.tick(47100.0).alerts
        ->Vitest.expect
        ->Vitest.matches([{"messageKey": "global.tankCleaveCue"}])
      },
    )
  })

  Vitest.verify(
    "binds the source's four-second warning and phase cooldown to every Metal Cutter",
    () => {
      let purge = fixture.rows->Array.find(row => row.name == "the Purge")->Option.getOrThrow
      let expected =
        fixture.rows
        ->Array.filter(row => row.visible && row.name->String.includes("Metal Cutter"))
        ->Array.map(row => (
          "fight/main/" ++ row.id,
          4000.0,
          Some(row.atMs < purge.atMs ? 10000.0 : 16000.0),
        ))
      let actual =
        bindings(entry, "global.tankCleaveCue")->Array.map(rule => (
          rule.entryId,
          rule.beforeMs,
          rule.suppression->Option.map(suppression => suppression.durationMs),
        ))
      equal(expected->Array.length > 0, true)
      equal(actual, expected)
    },
  )
}

module Ultima = {
  let fixture = ultima
  // The entering action starts the phase clock while its source row remains visible.
  let entryRows = Set.fromArray([450000.0, 650000.0, 900000.0, 1000000.0])
  // Clip windows to the start of their phase.
  let clippedWindows = Map.fromArray([
    (100000.0, 1700.0),
    (115900.0, 17600.0),
    (810600.0, 13300.0),
    (1042700.0, 42700.0),
  ])

  Vitest.verify("parses the pinned Ultima source schedule", () => requireSource(fixture))

  [
    ("garuda/opening", 0.0, 0.0, 84800.0),
    ("titan/rotation", 98300.0, 100000.0, 230600.0),
    ("ifrit/opening", 297300.0, 300000.0, 396500.0),
    ("ifrit/vent", 450000.0, 450000.0, 466000.0),
    ("ifrit/early-eruption", 466500.0, 469200.0, 506300.0),
    ("ifrit/early-cyclone", 547300.0, 550000.0, 594700.0),
    ("ifrit/bridge", 650000.0, 650000.0, 684300.0),
    ("ifrit/late-cyclone", 697300.0, 700000.0, 743900.0),
    ("ifrit/late-eruption", 797300.0, 800000.0, 838400.0),
    ("ifrit/late-lasers", 900000.0, 900000.0, 927400.0),
    ("final/rotation", 1000000.0, 1000000.0, 1141500.0),
    ("enrage/ultima", 9989300.0, 10000000.0, 10000000.0),
  ]->Array.forEach(((id, origin, first, last)) => {
    Vitest.verify(`preserves source rows on their own clock (${id})`, () => {
      let rows =
        fixture.rows
        ->Array.filter(row => row.atMs >= first && row.atMs <= last)
        ->Array.filter(row => row.visible || row.jump->Option.isNone)
        ->Array.map(
          row => {
            ...row,
            signal: row.jump->Option.isSome || entryRows->Set.has(row.atMs) ? None : row.signal,
            beforeMs: clippedWindows->Map.get(row.atMs)->Option.getOr(row.beforeMs),
          },
        )
      equal(rows->Array.length > 0, true)
      schedule(fixture, id, origin, rows)
    })
  })

  [
    ("opening", 297300.0, 385200.0, "early-cyclone", 547300.0),
    ("opening", 297300.0, 385900.0, "vent", 450000.0),
    ("early-eruption", 466500.0, 492700.0, "early-cyclone", 547300.0),
    ("early-eruption", 466500.0, 495800.0, "bridge", 650000.0),
    ("early-cyclone", 547300.0, 577400.0, "early-eruption", 466500.0),
    ("early-cyclone", 547300.0, 580400.0, "bridge", 650000.0),
    ("bridge", 650000.0, 669900.0, "late-cyclone", 697300.0),
    ("bridge", 650000.0, 671000.0, "late-eruption", 797300.0),
    ("bridge", 650000.0, 678000.0, "late-lasers", 900000.0),
    ("late-cyclone", 697300.0, 727300.0, "late-eruption", 797300.0),
    ("late-cyclone", 697300.0, 732000.0, "late-lasers", 900000.0),
    ("late-eruption", 797300.0, 825100.0, "late-cyclone", 697300.0),
    ("late-eruption", 797300.0, 829800.0, "late-lasers", 900000.0),
    ("late-lasers", 900000.0, 912300.0, "late-eruption", 797300.0),
    ("late-lasers", 900000.0, 913200.0, "late-cyclone", 697300.0),
  ]->Array.forEach(((predecessor, origin, time, destination, target)) => {
    Vitest.verify(
      `preserves the Ifrit edge from ${predecessor} (origin ${Float.toString(
          origin,
        )}, signal row ${Float.toString(time)}) to ${destination}`,
      () => {
        let row = fixture.rows->Array.find(row => row.atMs == time)->Option.getOrThrow
        equal(row.jump->Option.map(jump => jump.target), Some(jumpTarget(target)))
        let entry =
          phase(fixture, "ifrit/" ++ destination).enter
          ->Array.find(signal => fromPhase(signal, "ifrit/" ++ predecessor))
          ->Option.getOrThrow
        let atMs = time -. origin
        equal(Source.authoredSignal(entry), repeatSignal(row, atMs, Math.min(atMs, row.beforeMs)))
        equal(entry.resumeAtMs->Option.getOr(0.0), 0.0)
      },
    )
  })
}
