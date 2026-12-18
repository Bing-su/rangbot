open EndwalkerDungeonScenario
type mistCase = {name: string, missCentering: bool, missLaterHead: bool, expected: array<string>}
type sourceBounds = (string, float, float, array<float>)
type sourceCase = {
  fixture: string,
  source: string,
  document: document,
  schedules: array<sourceBounds>,
}
type rotationCase = {
  document: document,
  arena: string,
  boss: string,
  abilityId: string,
  source: string,
  firstMs: float,
  repeatMs: float,
  nextDelayMs: float,
  observedId: string,
  missedId: string,
}
@module("$project/tests/fixtures/cactbot/ktisis_hyperboreia.txt?raw")
external ktisisSource: string = "default"
@module("$project/tests/fixtures/cactbot/the_aitiascope.txt?raw")
external aitiascopeSource: string = "default"
@module("$project/src/content/encounters/06-ew/dungeons/ktisis-hyperboreia/timeline.kdl?raw")
external ktisisTimeline: string = "default"
@module("$project/src/content/encounters/06-ew/dungeons/the-aitiascope/timeline.kdl?raw")
external aitiascopeTimeline: string = "default"
let ktisis = readDocument(ktisisTimeline)
let aitiascope = readDocument(aitiascopeTimeline)
let seal = (document, param1) =>
  TimelineReplay.advance(
    createTimeline(document),
    0.0,
    Some("SystemLogMessage"),
    Some(dict{"id": "7DC", "param1": param1}),
  )
let project = (frame, horizonMs) => TimelineRuntime.project(frame, {horizonMs, maxRows: 30.0})
let effect = (frame, atMs, id, source) =>
  TimelineReplay.advance(frame, atMs, Some("Ability"), Some(dict{"id": id, "source": source}))
let ladon: Input.actor = {id: "40000001", name: "Ladon Lord"}
let amon = "Amon the Undying"
(
  [
    {
      document: ktisis,
      arena: "EB6",
      boss: "lyssa",
      abilityId: "631F",
      source: "Ice Pillar",
      firstMs: 132500.0,
      repeatMs: 208600.0,
      nextDelayMs: 1300.0,
      observedId: "heavy-smash-1338",
      missedId: "heavy-smash-2099",
    },
    {
      document: ktisis,
      arena: "EB7",
      boss: "ladon",
      abilityId: "6484",
      source: ladon.name,
      firstMs: 74400.0,
      repeatMs: 158800.0,
      nextDelayMs: 3000.0,
      observedId: "pyric-sphere-10774",
      missedId: "pyric-sphere-11618",
    },
    {
      document: ktisis,
      arena: "EB8",
      boss: "hermes",
      abilityId: "6522",
      source: "Hermes",
      firstMs: 46600.0,
      repeatMs: 204900.0,
      nextDelayMs: 8100.0,
      observedId: "cosmic-kiss-20547",
      missedId: "cosmic-kiss-22130",
    },
    {
      document: aitiascope,
      arena: "F98",
      boss: "livia",
      abilityId: "644B",
      source: "Livia the Undeterred",
      firstMs: 79000.0,
      repeatMs: 240000.0,
      nextDelayMs: 4900.0,
      observedId: "ignis-amoris-10839",
      missedId: "ignis-amoris-12449",
    },
    {
      document: aitiascope,
      arena: "F99",
      boss: "rhitahtyn",
      abilityId: "6458",
      source: "Rhitahtyn the Unshakable",
      firstMs: 105600.0,
      repeatMs: 210100.0,
      nextDelayMs: 6300.0,
      observedId: "vexillatio-21119",
      missedId: "vexillatio-22164",
    },
  ]: array<rotationCase>
)->Array.forEach(scenario =>
  check(
    "late-leveling-dungeons",
    `preserves ${Driver.text(scenario.boss)}'s rotation timing with an observed or missed restart`,
    () => {
      let {boss, firstMs, repeatMs, abilityId, source, nextDelayMs} = scenario
      let opened = seal(scenario.document, scenario.arena)
      equal(
        TimelineReplay.advance(opened, firstMs -. 1.0, None, None).TimelineState.phaseId,
        Some(`${Driver.text(boss)}/opening`),
      )
      equal(
        effect(opened, firstMs -. 10.0, abilityId, "Other actor").TimelineState.phaseId,
        Some(`${Driver.text(boss)}/opening`),
      )
      equal(
        TimelineReplay.advance(opened, firstMs, None, None).TimelineState.phaseId,
        Some(`${Driver.text(boss)}/rotation`),
      )
      let rotation = effect(opened, firstMs, abilityId, source)
      let lateByMs = 100.0
      let observed = effect(rotation, repeatMs +. lateByMs, abilityId, source)
      contains(
        project(observed, 10000.0).rows,
        someObject({
          "eventId": `${Driver.text(boss)}/rotation/${Driver.text(scenario.observedId)}`,
          "remainingMs": nextDelayMs,
        }),
      )
      let missed = TimelineReplay.advance(rotation, repeatMs +. lateByMs, None, None)
      contains(
        project(missed, 10000.0).rows,
        someObject({
          "eventId": `${Driver.text(boss)}/rotation/${Driver.text(scenario.missedId)}`,
          "remainingMs": nextDelayMs -. lateByMs,
        }),
      )
    },
  )
)

check("late-leveling-dungeons", "uses the later movement as Rhitahtyn's rotation anchor", () => {
  let opened = seal(aitiascope, "F99")
  let early = effect(opened, 65700.0, "6458", "Rhitahtyn the Unshakable")
  equal(early.TimelineState.phaseId, Some("rhitahtyn/opening"))
  let rotation = effect(early, 105600.0, "6458", "Rhitahtyn the Unshakable")
  let movement = effect(rotation, 150600.0, "6458", "Rhitahtyn the Unshakable")
  contains(
    project(movement, 10000.0).rows,
    someObject({"eventId": "rhitahtyn/rotation/shrapnel-shell-21558", "remainingMs": 5200.0}),
  )
})

check(
  "late-leveling-dungeons",
  "closes Rhitahtyn's repeat window before the later movement to the center",
  () => {
    let source = "Rhitahtyn the Unshakable"
    let opened = seal(aitiascope, "F99")
    let rotation = effect(opened, 105600.0, "6458", source)
    let lastRepeat = effect(rotation, 235099.0, "6458", source)
    contains(
      project(lastRepeat, 10000.0).rows,
      someObject({"eventId": "rhitahtyn/rotation/vexillatio-21119", "remainingMs": 6300.0}),
    )
    let closed = effect(rotation, 235100.0, "6458", source)
    equal(
      project(closed, 10000.0).rows,
      [
        someObject({"eventId": "rhitahtyn/rotation/shield-skewer-22367", "remainingMs": 1600.0}),
        someObject({"eventId": "rhitahtyn/rotation/middle-22398", "remainingMs": 4700.0}),
      ],
    )
    let center = effect(rotation, 239800.0, "6458", source)
    equal(
      project(center, 10000.0).rows,
      [someObject({"eventId": "rhitahtyn/rotation/middle-22398", "remainingMs": 0.0})],
    )
  },
)

[("645D", "strophe", 3000.0), ("645A", "thundaga", 5000.0)]->Array.forEach(((
  id,
  route,
  firstDelay,
)) =>
  check(
    "late-leveling-dungeons",
    `selects Amon's ${id} order, joins at Eruption and lets the next cast choose again`,
    () => {
      let opened = seal(aitiascope, "F9A")
      equal(
        TimelineReplay.advance(
          opened,
          109000.0,
          Some("StartsUsing"),
          Some(dict{"id": id, "source": amon}),
        ).TimelineState.phaseId,
        Some("amon/opening"),
      )
      let preview = project(
        TimelineReplay.advance(opened, 111000.0, None, None),
        15000.0,
      ).alternatives
      equal(
        preview->Array.map(
          ({atMs, rows}) => (atMs, rows->Array.get(0)->Option.map(row => row.remainingMs)),
        ),
        [(119200.0, Some(11200.0)), (119200.0, Some(13200.0))],
      )
      let selected = TimelineReplay.advance(
        opened,
        119200.0,
        Some("StartsUsing"),
        Some(dict{"id": id, "source": amon}),
      )
      equal(selected.TimelineState.phaseId, Some(`amon/order/pattern/${route}`))
      equal(
        project(selected, 6000.0).rows->Array.get(0)->Option.map(row => row.remainingMs),
        Some(firstDelay),
      )
      equal(
        TimelineReplay.advance(selected, 206299.0, None, None).TimelineState.phaseId,
        Some(selected.TimelineState.phaseId),
      )
      equal(
        TimelineReplay.advance(selected, 206300.0, None, None).TimelineState.phaseId,
        Some("amon/eruption"),
      )
      let common = effect(selected, 206300.0, "6085", amon)
      let nextId = id == "645D" ? "645A" : "645D"
      let next = TimelineReplay.advance(
        common,
        267300.0,
        Some("StartsUsing"),
        Some(dict{"id": nextId, "source": amon}),
      )
      equal(
        next.TimelineState.phaseId,
        Some(id == "645D" ? "amon/order/pattern/thundaga" : "amon/order/pattern/strophe"),
      )
    },
  )
)

check(
  "late-leveling-dungeons",
  "withholds Amon's order and recovers from either shared Eruption observation",
  () => {
    let opened = seal(aitiascope, "F9A")
    equal(effect(opened, 93000.0, "6468", amon).TimelineState.phaseId, Some("amon/opening"))
    let missed = TimelineReplay.advance(opened, 180000.0, None, None)
    let forecast = project(missed, 90000.0)
    equal(missed.TimelineState.phaseId, Some("amon/order"))
    equal(forecast.rows, [])
    equal(forecast.alternatives->Array.map(({state}) => state), ["unresolved", "unresolved"])
    equal(effect(missed, 206300.0, "6085", "Other actor").TimelineState.phaseId, Some("amon/order"))
    equal(effect(missed, 206300.0, "6085", amon).TimelineState.phaseId, Some("amon/eruption"))
    let recovered = effect(missed, 210300.0, "6468", amon)
    equal(recovered.TimelineState.phaseId, Some("amon/eruption"))
    contains(
      project(recovered, 20000.0).rows,
      someObject({
        "eventId": "amon/eruption/left-firaga-forte-right-firaga-forte-42205",
        "remainingMs": 10200.0,
      }),
    )
  },
)

[("645D", 159800.0), ("645A", 162700.0)]->Array.forEach(((id, laterCastMs)) =>
  check("late-leveling-dungeons", `rejects Amon's later ${id} as an opening selector`, () => {
    let opened = seal(aitiascope, "F9A")
    equal(
      TimelineReplay.advance(
        opened,
        149199.0,
        Some("StartsUsing"),
        Some(dict{"id": id, "source": amon}),
      ).TimelineState.phaseId->Option.mapOr(
        false,
        text => text->String.includes("amon/order/pattern/"),
      ),
      true,
    )
    equal(
      TimelineReplay.advance(
        opened,
        149200.0,
        Some("StartsUsing"),
        Some(dict{"id": id, "source": amon}),
      ).TimelineState.phaseId,
      Some("amon/order"),
    )
    let missed = TimelineReplay.advance(
      opened,
      laterCastMs,
      Some("StartsUsing"),
      Some(dict{"id": id, "source": amon}),
    )
    equal(missed.TimelineState.phaseId, Some("amon/order"))
    equal(effect(missed, 206300.0, "6085", amon).TimelineState.phaseId, Some("amon/eruption"))
  })
)

let registration = id => {
  let entry = registration(id)

  entry
}
type followUp = {atMs: float, abilityId: string, source?: string}
type ktisisCase = {
  arena: string,
  source: string,
  castId: string,
  hitMs: float,
  alert: string,
  followUps: array<followUp>,
  rotation: string,
}
let ktisisSealCases: array<ktisisCase> = [
  {
    arena: "EB6",
    source: "Lyssa",
    castId: "625E",
    hitMs: 10700.0,
    alert: "global.tankBusterOnYou",
    followUps: [
      {atMs: 70600.0, abilityId: "625E"},
      {atMs: 132500.0, abilityId: "631F", source: "Ice Pillar"},
    ],
    rotation: "lyssa/rotation",
  },
  {
    arena: "EB7",
    source: "Ladon Lord",
    castId: "648F",
    hitMs: 10300.0,
    alert: "global.tankBusterOnYou",
    followUps: [
      {atMs: 45300.0, abilityId: "6484"},
      {atMs: 74400.0, abilityId: "6484"},
      {atMs: 146300.0, abilityId: "648F"},
    ],
    rotation: "ladon/rotation",
  },
  {
    arena: "EB8",
    source: "Hermes",
    castId: "651E",
    hitMs: 13100.0,
    alert: "global.aoe",
    followUps: [{atMs: 46600.0, abilityId: "6522"}, {atMs: 105000.0, abilityId: "651E"}],
    rotation: "hermes/rotation",
  },
]
type replay = {
  driver: Driver.driver,
  castAtMs: float,
  cast: SessionFrame.t,
  hit: SessionFrame.t,
  followUps: array<SessionFrame.t>,
}
let replayKtisisOpening = (scenario: ktisisCase, arenaSeal) => {
  let driver = createDriver(registration("ew-dungeon-ktisis-hyperboreia"), "ktisis", None, None)
  let player: Input.actor = {id: "10000001", name: "Player"}
  let boss: Input.actor = {id: "40000003", name: scenario.source}
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3CE", "elapsedMs": 0.0}))->ignore
  driver.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  driver.log(10.0, "260 104:0:0:0:0")->ignore
  driver.log(20.0, "260 104:0:1:0:1")->ignore
  let sealAtMs = 100.0
  arenaSeal->Option.forEach(arena =>
    driver.log(sealAtMs, `SystemLogMessage 29:80000001:7DC:0:${arena}:F`)->ignore
  )
  let castAtMs = sealAtMs +. scenario.hitMs -. 1500.0
  let cast = driver.log(castAtMs, Input.cast(scenario.castId, boss, Some(player), None))
  let hit = driver.log(sealAtMs +. scenario.hitMs, Input.action(scenario.castId, boss, None))
  let followUps = scenario.followUps->Array.map(({atMs, abilityId, ?source}) => {
    let actor = source->Option.mapOr(boss, name => {id: "40000004", name})
    driver.log(sealAtMs +. atMs, Input.action(abilityId, actor, None))
  })
  {driver, castAtMs, cast, hit, followUps}
}
ktisisSealCases->Array.forEach(scenario =>
  check(
    "late-leveling-dungeons",
    `keeps ${Driver.text(
        scenario.source,
      )}'s cast warning and withholds the forecast without a seal`,
    () => {
      let withoutSeal = replayKtisisOpening(scenario, None)
      let withSeal = replayKtisisOpening(scenario, Some(scenario.arena))
      [withoutSeal, withSeal]->Array.forEach(
        ({cast, castAtMs, hit, driver}) => {
          partial(cast.alerts, [{"messageKey": scenario.alert, "dueMs": castAtMs}])
          equal(hit.alerts, [])
          equal(driver.failures, [])
        },
      )
      [withoutSeal.cast, withoutSeal.hit]
      ->Array.concat(withoutSeal.followUps)
      ->Array.forEach(
        frame => {
          partial(timelineFrame(frame), {"running": false})
        },
      )
      equal(withoutSeal.followUps->Array.flatMap(frame => frame.alerts), [])
      equal(withoutSeal.driver.upcoming(), [])
      partial(
        timelineFrame(withSeal.driver.session),
        {"running": true, "phaseId": scenario.rotation},
      )
    },
  )
)

(
  [
    {
      name: "complete",
      missCentering: false,
      missLaterHead: false,
      expected: ["global.awayFromFront", "backRight"],
    },
    {
      name: "missing first centering",
      missCentering: true,
      missLaterHead: false,
      expected: ["backRight"],
    },
    {
      name: "missing one later head",
      missCentering: false,
      missLaterHead: true,
      expected: ["global.awayFromFront"],
    },
    {name: "both observations missing", missCentering: true, missLaterHead: true, expected: []},
  ]: array<mistCase>
)->Array.forEach(scenario =>
  check(
    "late-leveling-dungeons",
    `resolves Ladon's two breaths using current evidence with ${Driver.text(scenario.name)}`,
    () => {
      let entry = registration("ew-dungeon-ktisis-hyperboreia")
      let driver = createDriver(entry, "ktisis", None, None)
      driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3CE", "elapsedMs": 0.0}))->ignore
      driver.log(10.0, "260 104:0:0:0:0")->ignore
      driver.log(20.0, "260 104:0:1:0:1")->ignore
      driver.log(100.0, "SystemLogMessage 29:80000001:7DC:0:EB7:F")->ignore
      driver.log(19400.0, Input.gain("AFC", ladon, ladon, None, None))->ignore
      if !scenario.missCentering {
        driver.log(
          25600.0,
          Input.action("6485", ladon, Some({targetIndex: 1.0, targetCount: 3.0})),
        )->ignore
        driver.log(
          25601.0,
          Input.action("6485", ladon, Some({targetIndex: 2.0, targetCount: 3.0})),
        )->ignore
      }
      equal(driver.tick(27599.0).alerts, [])
      equal(
        driver.tick(27600.0).alerts->Array.map(({messageKey}) => messageKey),
        scenario.missCentering ? [] : ["global.awayFromFront"],
      )
      driver.log(45399.0, Input.gain("AFC", ladon, ladon, None, None))->ignore
      driver.log(51700.0, Input.action("6485", ladon, None))->ignore
      if !scenario.missLaterHead {
        driver.log(52000.0, Input.gain("AFD", ladon, ladon, None, None))->ignore
      }
      driver.tick(53700.0)->ignore
      equal(driver.alerts->Array.map(({messageKey}) => messageKey), scenario.expected)
      equal(driver.failures, [])
    },
  )
)

check(
  "late-leveling-dungeons",
  "interprets the shared tank marker as a cleave only after Hermes is observed",
  () => {
    let entry = registration("ew-dungeon-ktisis-hyperboreia")
    let driver = createDriver(entry, "ktisis", None, None)
    driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3CE", "elapsedMs": 0.0}))->ignore
    driver.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
    let marker = "TargetIcon 1B:10000001:Player:0000:0000:00DA:0000:0000:0000"
    equal(driver.log(100.0, marker).alerts, [])
    let hermes: Input.actor = {id: "40000003", name: "Hermes"}
    driver.log(200.0, Input.cast("651E", hermes, None, None))->ignore
    partial(driver.log(300.0, marker).alerts, [{"messageKey": "global.tankCleaveOnYou"}])
  },
)

check(
  "late-leveling-dungeons",
  "recognizes Hermes's shared marker after his arena seals even without Trismegistos",
  () => {
    let driver = createDriver(registration("ew-dungeon-ktisis-hyperboreia"), "ktisis", None, None)
    driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3CE", "elapsedMs": 0.0}))->ignore
    driver.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
    let marker = "TargetIcon 1B:10000001:Player:0000:0000:00DA:0000:0000:0000"
    driver.log(100.0, "SystemLogMessage 29:80000001:7DC:0:EB7:F")->ignore
    equal(driver.log(200.0, marker).alerts, [])
    driver.log(1000.0, "SystemLogMessage 29:80000001:7DC:0:EB8:F")->ignore
    partial(driver.log(38900.0, marker).alerts, [{"messageKey": "global.tankCleaveOnYou"}])
  },
)

check(
  "late-leveling-dungeons",
  "accepts either Dreams of Ice log family and warns only once for one action",
  () => {
    let entry = registration("ew-dungeon-the-aitiascope")
    let driver = createDriver(entry, "aitiascope", None, None)
    driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3D2", "elapsedMs": 0.0}))->ignore
    let ysayle: Input.actor = {id: "40000001", name: "Ysayle's Spirit"}
    driver.log(100.0, Input.action("6C6C", ysayle, None))->ignore
    driver.log(
      2100.0,
      Input.action("6C6C", ysayle, Some({targetIndex: 1.0, targetCount: 3.0})),
    )->ignore
    driver.log(
      2101.0,
      Input.action("6C6C", ysayle, Some({targetIndex: 2.0, targetCount: 3.0})),
    )->ignore
    equal(
      driver.alerts->Array.map(({messageKey, dueMs}) => (messageKey, dueMs)),
      [("hideBehindIce", 100.0), ("hideBehindIce", 2100.0)],
    )
  },
)

[
  ("Pyric Breath #2", "ew-dungeon-ktisis-hyperboreia", "Pyric Breath #2", "연소 숨결 #2"),
  (
    "Thundaga Forte (proximity)",
    "ew-dungeon-the-aitiascope",
    "Thundaga Forte (proximity)",
    "포르테 선더가 (중앙)",
  ),
  (
    "Left Firaga Forte/Right Firaga Forte",
    "ew-dungeon-the-aitiascope",
    "Left/Right Firaga Forte",
    "왼쪽 포르테 파이가/오른쪽 포르테 파이가",
  ),
  (
    "Left Firaga Forte",
    "ew-dungeon-the-aitiascope",
    "Left Firaga Forte",
    "왼쪽 포르테 파이가",
  ),
  (
    "Right Firaga Forte",
    "ew-dungeon-the-aitiascope",
    "Right Firaga Forte",
    "오른쪽 포르테 파이가",
  ),
]->Array.forEach(((label, id, english, korean)) =>
  checkAsync("late-leveling-dungeons", `renders ${label} in both languages`, async () => {
    let locale = await ContentRuntime.createI18n("en", registration(id).catalogs)
    equal(translatedTimeline(locale, label, Some({language: "en"})), Some(english))
    equal(translatedTimeline(locale, label, Some({language: "ko"})), Some(korean))
  })
)

let ktisisSchedules: array<sourceBounds> = [
  ("lyssa/opening", 0.0, 132500.0, [0.0]),
  ("lyssa/rotation", 132500.0, 1000000.0, [132500.0, 208600.0]),
  ("ladon/first", 1000000.0, 1045300.0, [1000000.0]),
  ("ladon/opening", 1045300.0, 1074400.0, [1045300.0]),
  ("ladon/rotation", 1074400.0, 2000000.0, [1074400.0, 1158800.0]),
  ("hermes/opening", 2000000.0, 2046600.0, [2000000.0]),
  ("hermes/rotation", 2046600.0, Float.Constants.positiveInfinity, [2046600.0, 2204900.0]),
]
let aitiascopeSchedules: array<sourceBounds> = [
  ("livia/opening", 1000000.0, 1079000.0, [1000000.0]),
  ("livia/rotation", 1079000.0, 2000000.0, [1079000.0, 1240000.0]),
  ("rhitahtyn/opening", 2000000.0, 2105600.0, [2000000.0]),
  ("rhitahtyn/rotation", 2105600.0, 3000000.0, [2105600.0, 2210100.0]),
  ("amon/opening", 3000000.0, 3111001.0, [3000000.0, 3111000.0]),
  ("amon/order/pattern/strophe", 4119200.0, 4206300.0, [4119200.0]),
  ("amon/order/pattern/thundaga", 5119200.0, 5206300.0, [5119200.0]),
  ("amon/eruption", 4206300.0, 4267300.0, [4206300.0]),
  ("amon/eruption", 5206300.0, 5267300.0, [5206300.0]),
]
let literalIds = dict{"644[23]": ["6442", "6443"], "646[01]": ["6460", "6461"]}
(
  [
    {
      fixture: "ktisis_hyperboreia.txt",
      source: ktisisSource,
      document: ktisis,
      schedules: ktisisSchedules,
    },
    {
      fixture: "the_aitiascope.txt",
      source: aitiascopeSource,
      document: aitiascope,
      schedules: aitiascopeSchedules,
    },
  ]: array<sourceCase>
)->Array.forEach(({fixture, source, document, schedules}) =>
  check("late-leveling-dungeons", `preserves the scheduled rows of ${Driver.text(fixture)}`, () => {
    let parsed = TimelineSourceParity.parse({path: fixture, source})
    equal(parsed.diagnostics, [])
    schedules->Array.forEach(
      ((step, start, end, controls)) => {
        let phase = document.phases->Array.find(({id}) => id == step)
        let rows =
          parsed.rows
          ->Array.filter(row => row.kind == "event" && row.atMs >= start && row.atMs < end)
          ->Array.map(
            row => {
              let signal = if controls->Array.includes(row.atMs) {
                None
              } else {
                row.signal->Option.map(
                  signal => {
                    let literals =
                      signal.fields
                      ->Dict.get("id")
                      ->Option.flatMap(ids => ids->Array.get(0))
                      ->Option.flatMap(pattern => literalIds->Dict.get(pattern))
                    switch literals {
                    | None => signal
                    | Some(ids) =>
                      let fields = signal.fields->Dict.toArray->Dict.fromArray
                      fields->Dict.set("id", ids)
                      {...signal, fields}
                    }
                  },
                )
              }
              let beforeMs =
                row.beforeMs > 2500.0 ? min(row.beforeMs, row.atMs -. start) : row.beforeMs
              {...row, signal, beforeMs}
            },
          )
        scheduleMatches(rows, phase, start)->ignore
      },
    )
  })
)
