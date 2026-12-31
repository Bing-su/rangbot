open EndwalkerDungeonScenario
type polarityCase = {name: string, omit: array<string>, expected: array<(string, float)>}
type sourceBounds = (string, float, float, float, array<float>)
type sourceCase = {fixture: string, source: string, document: document, bounds: array<sourceBounds>}
type dungeonClocks = {
  dungeon: string,
  create: unit => TimelineState.frame,
  first: string,
  second: string,
  third: string,
  phases: array<string>,
}
@module("$project/tests/fixtures/cactbot/the_tower_of_babil.txt?raw")
external babilSource: string = "default"
@module("$project/tests/fixtures/cactbot/vanaspati.txt?raw")
external vanaspatiSource: string = "default"
@module("$project/src/content/encounters/06-ew/dungeons/the-tower-of-babil/timeline.kdl?raw")
external babilTimeline: string = "default"
@module("$project/src/content/encounters/06-ew/dungeons/vanaspati/timeline.kdl?raw")
external vanaspatiTimeline: string = "default"
let babilDocument = readDocument(babilTimeline)
let vanaspatiDocument = readDocument(vanaspatiTimeline)
let babil = () => createTimeline(babilDocument)
let vanaspati = () => createTimeline(vanaspatiDocument)
let project = (frame, horizonMs) => TimelineRuntime.project(frame, {horizonMs, maxRows: 30.0})
let seal = (frame, atMs, param1) =>
  TimelineReplay.advance(
    frame,
    atMs,
    Some("SystemLogMessage"),
    Some(dict{"id": "7DC", "param1": param1}),
  )
let player: Input.actor = {id: "10000001", name: "Player"}
let barnabas: Input.actor = {id: "40000001", name: "Barnabas"}
let marker = (id, target: Input.actor) =>
  `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
      target.name,
    )}:0000:0000:${id}:0000:0000:0000`
let enter = (id, zoneId, arena) => {
  let entry = registration(id)

  let driver = createDriver(entry, id, None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": zoneId, "elapsedMs": 0.0}))->ignore
  driver.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  driver.log(10.0, "260 104:0:0:0:0")->ignore
  driver.log(20.0, "260 104:0:1:0:1")->ignore
  driver.log(100.0, `SystemLogMessage 29:80000001:7DC:0:${arena}:F`)->ignore
  driver
}
(
  [
    {
      dungeon: "Babil",
      create: babil,
      first: "101C",
      second: "101D",
      third: "101E",
      phases: ["barnabas/opening", "lugae/opening", "anima/opening"],
    },
    {
      dungeon: "Vanaspati",
      create: vanaspati,
      first: "FAC",
      second: "FAD",
      third: "FAE",
      phases: ["snatcher/opening", "wrecker/opening", "svarbhanu/opening"],
    },
  ]: array<dungeonClocks>
)->Array.forEach(scenario =>
  check(
    "leveling-dungeons",
    `switches ${Driver.text(scenario.dungeon)} boss clocks at seals and retries after unseal`,
    () => {
      let first = seal(scenario.create(), 1000.0, scenario.first)
      equal(first.TimelineState.phaseId, Some(at(scenario.phases, 0)))
      let second = seal(first, 12000.0, scenario.second)
      equal(second.TimelineState.phaseId, Some(at(scenario.phases, 1)))
      let wipe = TimelineReplay.advance(
        second,
        19000.0,
        Some("SystemLogMessage"),
        Some(dict{"id": "7DE"}),
      )
      equal(project(wipe, 30000.0).rows, [])
      equal(
        seal(wipe, 22000.0, scenario.second).TimelineState.phaseId,
        Some(at(scenario.phases, 1)),
      )
      equal(
        seal(second, 19000.0, scenario.third).TimelineState.phaseId,
        Some(at(scenario.phases, 2)),
      )
    },
  )
)

[("6246", 33800.0, "scrapline", 51500.0), ("6245", 36400.0, "pound", 49400.0)]->Array.forEach(((
  id,
  atMs,
  route,
  join,
)) =>
  check("leveling-dungeons", `selects Barnabas's ${id} route and converges at Thundercall`, () => {
    let first = seal(babil(), 0.0, "101C")
    let before = TimelineReplay.advance(first, 32000.0, None, None)
    equal(project(before, 35000.0).alternatives->Array.length, 2)
    let selected = TimelineReplay.advance(
      before,
      atMs,
      Some("StartsUsing"),
      Some(dict{"id": id, "source": barnabas.name}),
    )
    equal(selected.TimelineState.phaseId, Some(`barnabas/polarity/order/${route}`))
    let thundercall =
      project(selected, 60000.0).rows->Array.filter(
        ({eventId}) => eventId->String.includes("/thundercall-"),
      )
    partial(
      thundercall,
      [{"eventId": "barnabas/thundercall/thundercall-4000", "remainingMs": join}],
    )
    let common = TimelineReplay.advance(
      selected,
      atMs +. join,
      Some("Ability"),
      Some(dict{"id": "62ED", "source": barnabas.name}),
    )
    equal(common.TimelineState.phaseId, Some("barnabas/thundercall"))
    contains(
      project(common, 7000.0).rows,
      someObject({"remainingMs": 6500.0, "eventId": "barnabas/thundercall/rolling-scrapline-4065"}),
    )
  })
)

check(
  "leveling-dungeons",
  "enters Barnabas's common schedule after both polarity casts are missed",
  () => {
    let opened = seal(babil(), 0.0, "101C")
    let common = TimelineReplay.advance(
      opened,
      85300.0,
      Some("Ability"),
      Some(dict{"id": "62ED", "source": barnabas.name}),
    )
    equal(common.TimelineState.phaseId, Some("barnabas/thundercall"))
    equal(
      TimelineReplay.advance(
        babil(),
        85300.0,
        Some("Ability"),
        Some(dict{"id": "62ED", "source": barnabas.name}),
      ).TimelineState.running,
      false,
    )
  },
)

check(
  "leveling-dungeons",
  "retains Barnabas's source timing and late selector window after Thundercall",
  () => {
    let opened = seal(babil(), 0.0, "101C")
    let selected = TimelineReplay.advance(
      opened,
      33800.0,
      Some("StartsUsing"),
      Some(dict{"id": "6246", "source": barnabas.name}),
    )
    let common = TimelineReplay.advance(
      selected,
      85300.0,
      Some("Ability"),
      Some(dict{"id": "62ED", "source": barnabas.name}),
    )
    let alternatives = project(common, 70000.0).alternatives
    equal(alternatives->Array.map(({atMs}) => atMs), [131800.0, 134400.0])
    equal(
      TimelineReplay.advance(
        common,
        135300.0,
        Some("StartsUsing"),
        Some(dict{"id": "6246", "source": barnabas.name}),
      ).TimelineState.phaseId,
      Some("barnabas/polarity/order/scrapline"),
    )
  },
)

check(
  "leveling-dungeons",
  "keeps the pad choice unresolved when only the opening's second Chakram arrives",
  () => {
    let opened = seal(babil(), 0.0, "101D")
    let second = TimelineReplay.advance(
      opened,
      48300.0,
      Some("Ability"),
      Some(dict{"id": "62F3", "source": "Lugae"}),
    )
    equal(second.TimelineState.phaseId, Some("lugae/opening"))
    equal(project(second, 10000.0).rows, [])
    equal(
      TimelineReplay.advance(
        second,
        106700.0,
        Some("Ability"),
        Some(dict{"id": "62F5", "source": "Lugae"}),
      ).TimelineState.phaseId,
      Some("lugae/downpour"),
    )
  },
)

check(
  "leveling-dungeons",
  "keeps the predicted Mighty Blow after only the second Chakram following Downpour",
  () => {
    let opened = seal(babil(), 0.0, "101D")
    let downpour = TimelineReplay.advance(
      opened,
      40300.0,
      Some("Ability"),
      Some(dict{"id": "62F5", "source": "Lugae"}),
    )
    let second = TimelineReplay.advance(
      downpour,
      117200.0,
      Some("Ability"),
      Some(dict{"id": "62F3", "source": "Lugae"}),
    )
    equal(second.TimelineState.phaseId, Some("lugae/opening/pads/downpour"))
    contains(
      project(second, 10000.0).rows,
      someObject({
        "eventId": "lugae/opening/pads/downpour/mighty-blow-13463",
        "remainingMs": 2500.0,
      }),
    )
  },
)

[
  ("62F3", 39800.0, "chakram", "magitek-chakram-12000", "62F5", 66900.0, "downpour"),
  ("62F5", 40300.0, "downpour", "downpour-12669", "62F3", 68400.0, "chakram"),
]->Array.forEach(((id, atMs, route, firstEvent, nextId, duration, nextRoute)) =>
  check(
    "leveling-dungeons",
    `selects Lugae's ${id} opening and follows the other pad at the next observation`,
    () => {
      let opened = seal(babil(), 0.0, "101D")
      let routeId = `lugae/opening/pads/${route}`
      let alternatives = project(opened, 50000.0).alternatives
      partial(
        alternatives
        ->Array.find(({optionId}) => optionId == routeId)
        ->Option.map(item => item.TimelineUpcoming.rows)
        ->Option.flatMap(values => values->Array.get(0)),
        {"eventId": `${routeId}/${firstEvent}`, "remainingMs": atMs},
      )
      let option = TimelineReplay.advance(
        opened,
        atMs,
        Some("Ability"),
        Some(dict{"id": id, "source": "Lugae"}),
      )
      equal(option.TimelineState.phaseId, Some(routeId))
      let next = TimelineReplay.advance(
        option,
        atMs +. duration,
        Some("Ability"),
        Some(dict{"id": nextId, "source": "Lugae"}),
      )
      equal(next.TimelineState.phaseId, Some(`lugae/${nextRoute}`))
    },
  )
)

check(
  "leveling-dungeons",
  "recovers Anima's return from an active opening after missing Imperatum",
  () => {
    let opened = seal(babil(), 0.0, "101E")
    let returned = TimelineReplay.advance(
      opened,
      205800.0,
      Some("Ability"),
      Some(dict{"id": "5D40", "source": "Anima"}),
    )
    equal(returned.TimelineState.phaseId, Some("anima/return"))
    contains(
      project(returned, 12000.0).rows,
      someObject({"eventId": "anima/return/targetable-22162", "remainingMs": 10400.0}),
    )
  },
)

check(
  "leveling-dungeons",
  "recovers inside Anima's alternate dimension from 5D79 if Imperatum is missed",
  () => {
    let opened = seal(babil(), 0.0, "101E")
    let entered = TimelineReplay.advance(
      opened,
      85000.0,
      Some("Ability"),
      Some(dict{"id": "5D79", "source": "Anima"}),
    )
    equal(entered.TimelineState.phaseId, Some("anima/imperatum"))
    contains(
      project(entered, 20000.0).rows,
      someObject({"eventId": "anima/imperatum/targetable-21015", "remainingMs": 16500.0}),
    )
  },
)

check(
  "leveling-dungeons",
  "resumes the return schedule from observed Oblivion when its follow-up is missed",
  () => {
    let opened = seal(babil(), 0.0, "101E")
    let entered = TimelineReplay.advance(
      opened,
      82500.0,
      Some("Ability"),
      Some(dict{"id": "6309", "source": "Anima"}),
    )
    let oblivion = TimelineReplay.advance(
      entered,
      199100.0,
      Some("Ability"),
      Some(dict{"id": "630F", "source": "Anima"}),
    )
    let returned = TimelineReplay.advance(oblivion, 205800.0, None, None)
    equal(returned.TimelineState.phaseId, Some("anima/return"))
    contains(
      project(returned, 12000.0).rows,
      someObject({"eventId": "anima/return/targetable-22162", "remainingMs": 10400.0}),
    )
  },
)

check(
  "leveling-dungeons",
  "corrects the scheduled return once when the follow-up to Oblivion arrives late",
  () => {
    let opened = seal(babil(), 0.0, "101E")
    let oblivion = TimelineReplay.advance(
      opened,
      199100.0,
      Some("Ability"),
      Some(dict{"id": "630F", "source": "Anima"}),
    )
    let returned = TimelineReplay.advance(
      oblivion,
      206800.0,
      Some("Ability"),
      Some(dict{"id": "5D40", "source": "Anima"}),
    )
    let repeated = TimelineReplay.advance(
      returned,
      206900.0,
      Some("Ability"),
      Some(dict{"id": "5D40", "source": "Anima"}),
    )
    equal(repeated.TimelineState.phaseId, Some("anima/return"))
    contains(
      project(repeated, 12000.0).rows,
      someObject({"eventId": "anima/return/targetable-22162", "remainingMs": 10300.0}),
    )
  },
)

[
  ("6238", "Terminus Snatcher"),
  ("6241", "Terminus Wrecker"),
  ("6252", "Svarbhanu"),
]->Array.forEach(((id, name)) =>
  check(
    "leveling-dungeons",
    `keeps the ${id} raidwide warning without guessing a boss clock after a missed seal`,
    () => {
      let entry = registration("ew-dungeon-vanaspati")

      let driver = createDriver(entry, "vanaspati", None, None)
      driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3CA", "elapsedMs": 0.0}))->ignore
      partial(
        driver.log(7100.0, Input.cast(id, {id: "40000001", name}, None, None)).alerts,
        [{"messageKey": "global.aoe"}],
      )
      equal(driver.upcoming(), [])
    },
  )
)

[
  ("FAC", "snatcher", "6238", "Terminus Snatcher", 72100.0, 149300.0, "lost-hope-804", 8300.0),
  ("FAD", "wrecker", "6241", "Terminus Wrecker", 80700.0, 162400.0, "unholy-water-10910", 10300.0),
  ("FAE", "svarbhanu", "6252", "Svarbhanu", 136200.0, 187700.0, "chaotic-pulse-21434", 7200.0),
]->Array.forEach(((arena, boss, id, source, first, repeat, nextEvent, nextDelay)) =>
  check(
    "leveling-dungeons",
    `starts and reanchors Vanaspati's ${arena} rotation at the source clock`,
    () => {
      let opened = seal(vanaspati(), 0.0, arena)
      let rotation = TimelineReplay.advance(
        opened,
        first,
        Some("Ability"),
        Some(dict{"id": id, "source": source}),
      )
      equal(rotation.TimelineState.phaseId, Some(`${boss}/rotation`))
      let next = TimelineReplay.advance(
        rotation,
        repeat +. 1000.0,
        Some("Ability"),
        Some(dict{"id": id, "source": source}),
      )
      contains(
        project(next, 12000.0).rows,
        someObject({"eventId": `${boss}/rotation/${nextEvent}`, "remainingMs": nextDelay}),
      )
    },
  )
)

let babilRows: array<sourceBounds> = [
  ("barnabas/opening", 5700.0, 33800.0, 0.0, []),
  ("barnabas/polarity/order/scrapline", 200000.0, 244800.0, 193300.0, []),
  ("barnabas/polarity/order/pound", 300000.0, 342700.0, 293300.0, []),
  ("barnabas/thundercall", 400000.0, 446500.0, 400000.0, [400000.0]),
  ("lugae/opening", 1009700.0, 1039800.0, 1000000.0, []),
  ("lugae/opening/pads/chakram", 1200000.0, 1266900.0, 1200000.0, [1200000.0]),
  ("lugae/chakram", 1200000.0, 1266900.0, 1200000.0, [1200000.0]),
  ("lugae/opening/pads/downpour", 1266900.0, 2000000.0, 1266900.0, [1266900.0, 1335300.0]),
  ("lugae/downpour", 1266900.0, 2000000.0, 1266900.0, [1266900.0, 1335300.0]),
  ("anima/opening", 2009800.0, 2082600.0, 2000000.0, [2082500.0]),
  ("anima/imperatum", 2082500.0, 2205800.0, 2082500.0, [2082500.0]),
  ("anima/return", 2216200.0, 2249800.0, 2205800.0, []),
  (
    "anima/rotation",
    2249800.0,
    Float.Constants.positiveInfinity,
    2249800.0,
    [2249800.0, 2368600.0],
  ),
]
let vanaspatiRows: array<sourceBounds> = [
  ("snatcher/opening", 7100.0, 72100.0, 0.0, []),
  ("snatcher/rotation", 72100.0, 1000000.0, 72100.0, [72100.0, 149300.0]),
  ("wrecker/opening", 1006200.0, 1080700.0, 1000000.0, []),
  ("wrecker/rotation", 1080700.0, 2000000.0, 1080700.0, [1080700.0, 1162400.0]),
  ("svarbhanu/opening", 2005100.0, 2136200.0, 2000000.0, []),
  (
    "svarbhanu/rotation",
    2136200.0,
    Float.Constants.positiveInfinity,
    2136200.0,
    [2136200.0, 2187700.0],
  ),
]
(
  [
    {
      fixture: "the_tower_of_babil.txt",
      source: babilSource,
      document: babilDocument,
      bounds: babilRows,
    },
    {
      fixture: "vanaspati.txt",
      source: vanaspatiSource,
      document: vanaspatiDocument,
      bounds: vanaspatiRows,
    },
  ]: array<sourceCase>
)->Array.forEach(({fixture, source, document, bounds}) =>
  check("leveling-dungeons", `preserves scheduled rows from ${Driver.text(fixture)}`, () => {
    let parsed = TimelineSourceParity.parseEvents(fixture, source)
    equal(parsed.diagnostics, [])
    let events = parsed.rows
    bounds->Array.forEach(
      ((id, start, end, origin, controls)) => {
        let phase = document.phases->Array.find(candidate => candidate.TimelineScopes.id == id)
        let rows =
          events
          ->Array.filter(({atMs}) => atMs >= start && atMs < end)
          ->Array.map(
            row => {
              let signal = if controls->Array.includes(row.atMs) {
                None
              } else {
                row.signal->Option.map(
                  signal => {
                    let id = signal.fields->Dict.get("id")->Option.flatMap(ids => ids->Array.get(0))
                    if id == Some("623[34]") {
                      let fields = signal.fields->Dict.toArray->Dict.fromArray
                      fields->Dict.set("id", ["6233", "6234"])
                      {...signal, fields}
                    } else {
                      signal
                    }
                  },
                )
              }
              let beforeMs =
                row.beforeMs >= origin && origin != 0.0 ? row.atMs -. origin : row.beforeMs
              {...row, signal, beforeMs}
            },
          )
        scheduleMatches(rows, phase, origin)->ignore
      },
    )
  })
)

check(
  "leveling-dungeons",
  "forecasts a single Downpour and continues its schedule if the effect is missed",
  () => {
    let opened = seal(babil(), 0.0, "101D")
    let chakram = TimelineReplay.advance(
      opened,
      39800.0,
      Some("Ability"),
      Some(dict{"id": "62F3", "source": "Lugae"}),
    )
    let downpour =
      project(chakram, 80000.0).rows->Array.filter(({eventId}) =>
        eventId->String.includes("/downpour-")
      )
    partial(downpour, [{"eventId": "lugae/downpour/downpour-12669", "remainingMs": 66900.0}])
    equal(
      TimelineReplay.advance(chakram, 106700.0, None, None).TimelineState.phaseId,
      Some("lugae/downpour"),
    )
  },
)

check(
  "leveling-dungeons",
  "recovers a repeated Downpour after the opening pad choice expires",
  () => {
    let opened = seal(babil(), 0.0, "101D")
    equal(
      TimelineReplay.advance(opened, 60000.0, None, None).TimelineState.phaseId,
      Some("lugae/opening"),
    )
    let recovered = TimelineReplay.advance(
      opened,
      106700.0,
      Some("Ability"),
      Some(dict{"id": "62F5", "source": "Lugae"}),
    )
    equal(recovered.TimelineState.phaseId, Some("lugae/downpour"))
    contains(
      project(recovered, 10000.0).rows,
      someObject({"eventId": "lugae/downpour/magitek-missile-12744", "remainingMs": 7500.0}),
    )
  },
)

check(
  "leveling-dungeons",
  "calls Lugae's purple pad once from later effect rows and accepts the next action",
  () => {
    let driver = enter("ew-dungeon-the-tower-of-babil", "3C9", "101D")
    let lugae: Input.actor = {id: "40000002", name: "Lugae"}
    driver.log(
      39900.0,
      Input.action("62F3", lugae, Some({targetIndex: 1.0, targetCount: 4.0})),
    )->ignore
    driver.log(
      39901.0,
      Input.action("62F3", lugae, Some({targetIndex: 2.0, targetCount: 4.0})),
    )->ignore
    driver.log(48400.0, Input.action("62F3", lugae, None))->ignore
    driver.log(174700.0, Input.action("62F3", lugae, None))->ignore
    equal(
      driver.alerts->Array.map(({messageKey, dueMs}) => (messageKey, dueMs)),
      [("shrink", 39900.0), ("shrink", 174700.0)],
    )
    equal(driver.failures, [])
  },
)

(
  [
    {name: "normal", omit: [], expected: [("scraplineClose", 34300.0), ("poundFar", 66000.0)]},
    {name: "first cast missed", omit: ["first-cast"], expected: [("poundFar", 66000.0)]},
    {
      name: "second marker missed",
      omit: ["second-marker"],
      expected: [("scraplineClose", 34300.0)],
    },
    {name: "both missing", omit: ["first-cast", "second-marker"], expected: []},
  ]: array<polarityCase>
)->Array.forEach(scenario =>
  check(
    "leveling-dungeons",
    `consumes Barnabas's polarity between Scrapline and Pound with ${Driver.text(scenario.name)}`,
    () => {
      let driver = enter("ew-dungeon-the-tower-of-babil", "3C9", "101C")
      let logs = [
        (33500.0, marker("00A2", player), None),
        (33800.0, Input.cast("6246", barnabas, None, None), Some("first-cast")),
        (34000.0, marker("0123", barnabas), None),
        (65300.0, marker("00A2", player), Some("second-marker")),
        (65500.0, Input.cast("6245", barnabas, None, None), None),
      ]
      logs->Array.forEach(
        ((atMs, event, observation)) => {
          if !(observation->Option.mapOr(false, value => scenario.omit->Array.includes(value))) {
            driver.log(atMs, event)->ignore
          }
        },
      )
      driver.tick(66000.0)->ignore
      equal(
        driver.alerts->Array.map(({messageKey, dueMs}) => (messageKey, dueMs)),
        scenario.expected,
      )
      let withheld =
        driver.records
        ->Array.flatMap(({trace}) => trace)
        ->Array.filter(
          ({ruleId, stage, reason}) =>
            ruleId == "dynamic-polarity" && stage == "resolve" && reason != "committed",
        )
      equal(
        withheld->Array.map(({reason}) => reason),
        scenario.omit->Array.includes("second-marker") ? ["insufficientEvidence"] : [],
      )
      equal(driver.failures, [])
    },
  )
)

check(
  "leveling-dungeons",
  "warns for Wrecker's knockback five seconds before the cast ends and clears it on unseal",
  () => {
    let driver = enter("ew-dungeon-vanaspati", "3CA", "FAD")
    let knockback = "StartsCasting 14:40000001:Terminus Wrecker:623C:Aether Spray:E0000000::9.40:0:0:0:0"
    driver.log(1000.0, knockback)->ignore
    equal(driver.tick(5399.0).alerts, [])
    partial(driver.tick(5400.0).alerts, [{"messageKey": "global.knockback", "dueMs": 5400.0}])
    driver.log(70000.0, knockback)->ignore
    driver.log(71000.0, "SystemLogMessage 29:80000001:7DE:0:0:0")->ignore
    equal(driver.tick(74400.0).alerts, [])
    equal(driver.failures, [])
  },
)

[true, false]->Array.forEach(playerFirst =>
  check(
    "leveling-dungeons",
    "Scrapline rejects either mark exactly ten seconds old, player first=" ++
    Bool.toString(playerFirst),
    () => {
      let run = enter("ew-dungeon-the-tower-of-babil", "3C9", "101C")
      let personal = marker("00A2", player)
      let boss = marker("0123", barnabas)
      run.log(24300.0, playerFirst ? personal : boss)->ignore
      run.log(33800.0, Input.cast("6246", barnabas, None, None))->ignore
      run.log(34000.0, playerFirst ? boss : personal)->ignore
      equal(run.tick(34300.0).alerts, [])
      run.log(55501.0, playerFirst ? personal : boss)->ignore
      run.log(65000.0, Input.cast("6246", barnabas, None, None))->ignore
      run.log(65200.0, playerFirst ? boss : personal)->ignore
      partial(run.tick(65500.0).alerts, [{"messageKey": "scraplineClose"}])
    },
  )
)
