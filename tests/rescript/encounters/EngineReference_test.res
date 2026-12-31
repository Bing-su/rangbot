open EngineReference
module Compare = EngineComparison
let equal = LogTest.equal
let test = Vitest.verify

@module("node:fs") external write: (string, string) => unit = "writeFileSync"
@module("node:fs") external read: (string, @as("utf8") _) => string = "readFileSync"
@val @scope("process") external env: dict<string> = "env"
let sorted = items => {
  let result = items->Set.fromArray->Set.values->Array.fromIterator
  result->Array.sort(String.compare)
  result->Array.join(",")
}

let check = scenario => {
  let reference = replay(scenario)->Array.map(snapshot)
  let repeated = replay(scenario)->Array.map(snapshot)
  equal(reference->Array.length, scenario.inputs->Array.length)
  equal(Compare.firstDifference(scenario.id, reference, repeated), None)
  equal(
    Compare.firstDifference(scenario.id, reference, ordered(scenario)->Array.map(snapshot)),
    None,
  )
  reference->Array.forEach(point =>
    equal(point.Compare.facts->Dict.get("failures"), Some(Replay.raw([])))
  )
}

let verifyZones = (routes: RoutedSession.preparedRoutes) => {
  let sourceId = "baseline"
  let start = EncounterRouter.createPrepared(routes, sourceId, None)
  let ids = routes->Array.flatMap(r => r.zoneIds)->Set.fromArray
  ids->Set.forEach(id => {
    let input = Driver.ordered(dict{}, {sourceId, sequence: 1.}, zone(id))
    let entered = RoutedSession.step(start, input).state
    let tick = Driver.ordered(dict{}, {sourceId, sequence: 2.}, Driver.wire(Input.tick(2., 1.)))
    let advanced = RoutedSession.step(entered, tick).state
    let expected = routes->Array.filter(r => r.zoneIds->Array.includes(id))->Array.map(r => r.id)
    [entered, advanced]->Array.forEach(state => {
      equal(state.sessions->Array.map(active => active.id), expected)
      equal(state.session.contentFailures, [])
    })
  })
}

let row = (route: RoutedSession.preparedRoute, scenarios) => {
  equal(route.zoneIds->Array.length > 0, true)
  let entry = EncounterScenario.registration(route.id)
  let fight = route.encounter
  let rules = fight.encounterLogRules
  let settings =
    entry.settings->Option.mapOr([], settings =>
      settings.options->Array.map(o => ContentOptions.fields(o).id)
    )
  let catalogs = entry.catalogs
  let languages = [("en", catalogs.en), ("ko", catalogs.ko)]->Array.map(((name, catalog)) => {
    equal(catalog.messages->Dict.toArray->Array.length > 0, true)
    name
  })
  let owners = []
  if fight.initialState->Option.isSome {
    owners->Array.push("shared")->ignore
  }
  rules->Array.forEach(rule => {
    if rule.initialLocalState->Option.isSome {
      owners->Array.push("local")->ignore
    }
    if rule.instance->Option.isSome {
      owners->Array.push("keyed")->ignore
    }
  })
  if fight.mechanicRounds->Array.length > 0 {
    owners->Array.push("round")->ignore
  }
  let probe = RegistryCases.lookup(route.id)
  let names = scenarios->Array.filter(s => s.id == route.id)->Array.map(s => s.name)
  route.zoneIds->Array.forEach(id => {
    check({
      id: route.id,
      name: "entry",
      inputs: [zone(id), Driver.wire(Input.tick(2., 1.))],
    })
  })
  [
    route.id,
    sorted(route.zoneIds),
    sorted(languages),
    sorted(settings),
    fight.timeline->Option.isSome ? "yes" : "no",
    sorted(owners),
    sorted(rules->Array.map(rule => rule.on.eventKind)),
    sorted(
      ["entry", probe.expected == Timeline ? "combat transition" : "mechanic"]->Array.concat(names),
    ),
    RegistryCases.batch(route),
    RegistryCases.describe(probe),
    "passed",
    "passed",
    "none",
    "partial synthetic",
    "unknown",
  ]->Array.join("\t")
}

Vitest.test(
  "engine baseline covers the loaded registry and all declared zones",
  {timeout: 30000},
  () => {
    let scenarios = pilots()
    scenarios->Array.forEach(s => check(s))
    let routes = EncounterRegistry.registry->EncounterRegistry.routes->EncounterRouter.prepare
    verifyZones(routes)
    let rows = routes->Array.map(route => row(route, scenarios))
    rows->Array.sort(String.compare)
    let header = "id\tzones\tlanguages\tsettings\ttimeline\tstate\tevents\tfixtures\tbatch\texpected\treference\tcandidate\tdifference\tcoverage\tlive"
    let report = [header]->Array.concat(rows)->Array.join("\n") ++ "\n"
    let path = "tests/fixtures/engine-reference.tsv"
    if env->Dict.get("ENGINE_BASELINE") == Some("write") {
      // Publish pass status only after executing both engines for all zone bindings.
      routes->Array.forEach(route => {
        let probe = RegistryCases.lookup(route.id)
        route.zoneIds->Array.forEach(zone => RegistryProbe.verify(routes, route, probe, zone))
      })
      write(path, report)
    }
    equal(report, read(path))
  },
)

test("comparison localizes ordered output and state faults", () => {
  let before: Compare.checkpoint = {sequence: 1., elapsedMs: 0., facts: dict{}}
  let alerts = [
    {"message": "spread", "severity": "alert"},
    {"message": "stack", "severity": "info"},
  ]
  let step = (items, tasks): Compare.checkpoint => {
    sequence: 2.,
    elapsedMs: 45.,
    facts: dict{"alerts": Replay.raw(items), "tasks": Replay.raw(tasks)},
  }
  let expected = [before, step(alerts, [])]
  let detect = (actual, field) => {
    let diff = Compare.firstDifference("probe", expected, actual)->Option.getOrThrow
    equal((diff.encounter, diff.sequence, diff.elapsedMs, diff.field), ("probe", 2., 45., field))
  }
  detect([before], "frame")
  detect([before, step(alerts->Array.toReversed, [])], "alerts")
  detect(
    [
      before,
      step([{"message": "spread", "severity": "alarm"}, EncounterScenario.at(alerts, 1)], []),
    ],
    "alerts",
  )
  detect([before, step(alerts, ["expired"])], "tasks")
})

test("pilot inputs exercise the intended decisions", () => {
  let examples = pilots()
  let frames = name => examples->Array.find(s => s.name == name)->Option.getOrThrow->replay
  let alerts = name => frames(name)->Array.flatMap(f => f.alerts)
  let expect = (name, fields) =>
    EncounterTimelineScenario.contains(alerts(name), EncounterScenario.someObject(fields))
  expect("triple", {"messageKey": "sequence3", "values": {"dir1": "S", "dir2": "N", "dir3": "S"}})
  expect("stakes", {"messageKey": "stackNumber", "dueMs": 11000., "values": {"num": 2}})
  expect("leave-and-return", {"messageKey": "stackNumber", "dueMs": 22000., "values": {"num": 2}})
  expect("idyllic", {"messageKey": "idyllicCloneTetherDirection", "dueMs": 3300.})
  expect("idyllic", {"messageKey": "idyllicLockedstack", "dueMs": 7900.})
})

test("comparison distinguishes an absent field from a recorded None", () => {
  let present: Compare.checkpoint = {
    sequence: 1.,
    elapsedMs: 0.,
    facts: dict{"phase": Replay.raw(None)},
  }
  let missing = {...present, facts: dict{}}
  equal(Compare.firstDifference("probe", [present], [present]), None)
  let diff = Compare.firstDifference("probe", [present], [missing])->Option.getOrThrow
  equal(diff.field, "phase")
  equal((diff.expected->Option.isSome, diff.actual->Option.isSome), (true, false))
})

test("comparison detects a stale deadline on the exact frame that closes its owner", () => {
  let scenario = pilots()->Array.find(s => s.name == "leave-and-return")->Option.getOrThrow
  let frames = replay(scenario)
  let before = EncounterScenario.at(frames, 1)
  let closed = EncounterScenario.at(frames, 2)
  equal(before.logRuleTasks->Array.length > 0, true)
  equal(closed.logRuleTasks, [])
  let stale = {...closed, logRuleTasks: before.logRuleTasks}
  let expected = frames->Array.map(snapshot)
  let actual = frames->Array.mapWithIndex((frame, index) => snapshot(index == 2 ? stale : frame))
  let diff = Compare.firstDifference(scenario.id, expected, actual)->Option.getOrThrow
  equal((diff.sequence, diff.elapsedMs, diff.field), (3., 2000., "tasks"))
})

// The storage trials consume synthetic observations without invoking the parser in the timed loop.
let exportPilots = () => {
  let traces = pilots()->Array.map(scenario => {
    let frames = replay(scenario)->Array.map(frame =>
      {
        "sequence": frame.sequence,
        "ms": frame.elapsedMs,
        "kind": frame.inputKind,
        "zone": frame.zoneId,
        "event": frame.logEvent,
        "shared": frame.sharedState,
        "alerts": frame.alerts,
        "deadlines": frame.logRuleTasks->Array.map(task => task.dueMs),
      }
    )
    {"name": scenario.name, "frames": frames}
  })
  write(".cache/engine-pilots.json", Driver.json(traces))
}
if env->Dict.get("ENGINE_PILOTS") == Some("write") {
  test("export synthetic engine pilot observations", exportPilots)
}
