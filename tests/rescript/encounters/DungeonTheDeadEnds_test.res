open EndwalkerDungeonScenario
type cleaveCase = {actor: Input.actor, abilityId: string, castAtMs: float}
type retrySeal = {
  boss: string,
  arena: string,
  retryMs: float,
  rotationDelayMs: float,
  firstEventId: string,
  firstDelayMs: float,
}
type retryCase = {previousStep: string, nextSealMs: float}
type embraceInput = {input: string, atMs: float, line: string, keys: array<string>}
type embraceCase = {
  run: string,
  opening: bool,
  firstCast: bool,
  later: bool,
  initial: array<string>,
  last: string,
}
@module("$project/tests/fixtures/cactbot/the_dead_ends.txt?raw")
external sourceTimeline: string = "default"
@module("$project/src/content/encounters/06-ew/dungeons/the-dead-ends/timeline.kdl?raw")
external timeline: string = "default"
let entry = registration("ew-dungeon-the-dead-ends")
let document = readDocument(timeline)
let player: Input.actor = {id: "10000001", name: "Player"}
let partyMember: Input.actor = {id: "10000002", name: "Other Player"}
let grebuloff: Input.actor = {id: "40000001", name: "Caustic Grebuloff"}
let peacekeeper: Input.actor = {id: "40000002", name: "Peacekeeper"}
let rala: Input.actor = {id: "40000003", name: "Ra-la"}
let seal = id => `SystemLogMessage 29:80000001:7DC:0:${id}:F`
let start = (~job=JobIds.jobIds.whm->Int.toFloat, ~logLanguage="en", ()) => {
  let driver = createDriver(entry, "dead-ends", Some(logLanguage), None)
  driver.next(Driver.wire(Input.zone(1.0, 0.0, "3CD")))->ignore
  driver.next(
    Driver.wire({"kind": "playerSnapshot", "elapsedMs": 1.0, "playerId": player.id, "job": job}),
  )->ignore
  driver.log(10.0, "260 104:0:0:0:0")->ignore
  driver.log(20.0, "260 104:0:1:0:1")->ignore
  driver
}
type rotation = {
  boss: string,
  arena: string,
  source: string,
  abilityId: string,
  arenaMs: float,
  rotationMs: float,
  repeatMs: float,
  endMs: float,
  nextId: string,
  tailId: string,
  nextDelayMs: float,
}
let rotations: array<rotation> = [
  {
    boss: "grebuloff",
    arena: "1008",
    source: grebuloff.name,
    abilityId: "653D",
    arenaMs: 1000000.0,
    rotationMs: 1050200.0,
    repeatMs: 1150400.0,
    endMs: 2000000.0,
    nextId: "certain-solitude-10554",
    tailId: "certain-solitude-11556",
    nextDelayMs: 5200.0,
  },
  {
    boss: "peacekeeper",
    arena: "1009",
    source: peacekeeper.name,
    abilityId: "654D",
    arenaMs: 2000000.0,
    rotationMs: 2077300.0,
    repeatMs: 2203900.0,
    endMs: 3000000.0,
    nextId: "electromagnetic-repellant-20834",
    tailId: "electromagnetic-repellant-22100",
    nextDelayMs: 6100.0,
  },
  {
    boss: "ra-la",
    arena: "100A",
    source: rala.name,
    abilityId: "6554",
    arenaMs: 3000000.0,
    rotationMs: 3149400.0,
    repeatMs: 3250700.0,
    endMs: Float.Constants.positiveInfinity,
    nextId: "lamellar-light-31564",
    tailId: "lamellar-light-32577",
    nextDelayMs: 7000.0,
  },
]
rotations->Array.forEach(scenario =>
  check("the-dead-ends", `preserves ${scenario.boss}'s source schedule and synchronization`, () => {
    let {boss, arenaMs, rotationMs, repeatMs, endMs} = scenario
    let parsed = TimelineSourceParity.parse({path: "the_dead_ends.txt", source: sourceTimeline})
    equal(parsed.diagnostics, [])
    let rows = parsed.rows->Array.filter(row => row.kind == "event")
    let opening = document.phases->Array.find(({id}) => id == `${boss}/opening`)
    let rotation = document.phases->Array.find(({id}) => id == `${boss}/rotation`)
    if opening == None || rotation == None {
      JsError.throwWithMessage("Missing The Dead Ends rotation for " ++ boss)
    }
    scheduleMatches(
      rows->Array.filter(({atMs}) => atMs > arenaMs && atMs < rotationMs),
      opening,
      arenaMs,
    )->ignore
    let body = rows->Array.filter(({atMs}) => atMs >= rotationMs && atMs < endMs)
    let body =
      body->Array.map(
        row => row.atMs == rotationMs || row.atMs == repeatMs ? {...row, signal: None} : row,
      )
    scheduleMatches(body, rotation, rotationMs)->ignore
  })
)

let fresh = createTimeline(document)
let upcoming = frame => TimelineRuntime.project(frame, {horizonMs: 20000.0, maxRows: 25.0}).rows
rotations->Array.forEach(scenario =>
  check(
    "the-dead-ends",
    `starts ${scenario.boss}'s clock only on the seal and retains its timed rotation`,
    () => {
      let {boss, arena, arenaMs, rotationMs, abilityId, source} = scenario
      let rotationAtMs = rotationMs -. arenaMs
      equal(
        TimelineReplay.advance(
          fresh,
          rotationAtMs,
          Some("Ability"),
          Some(dict{"id": abilityId, "source": source}),
        ).TimelineState.running,
        false,
      )
      let opened = TimelineReplay.advance(
        fresh,
        0.0,
        Some("SystemLogMessage"),
        Some(dict{"id": "7DC", "param1": arena}),
      )
      equal(opened.TimelineState.phaseId, Some(`${boss}/opening`))
      equal(
        TimelineReplay.advance(
          opened,
          rotationAtMs -. 1.0,
          Some("Ability"),
          Some(dict{"id": abilityId, "source": "Other actor"}),
        ).TimelineState.phaseId,
        Some(`${boss}/opening`),
      )
      equal(
        TimelineReplay.advance(opened, rotationAtMs, None, None).TimelineState.phaseId,
        Some(`${boss}/rotation`),
      )
      let observed = TimelineReplay.advance(
        opened,
        rotationAtMs -. 100.0,
        Some("Ability"),
        Some(dict{"id": abilityId, "source": source}),
      )
      contains(
        upcoming(observed),
        someObject({
          "eventId": `${boss}/rotation/${Driver.text(scenario.nextId)}`,
          "remainingMs": scenario.nextDelayMs,
        }),
      )
    },
  )
)

rotations->Array.forEach(scenario =>
  check("the-dead-ends", `replays ${scenario.boss}'s observed and missed repeats`, () => {
    let {boss, arena, arenaMs, rotationMs, repeatMs, abilityId, source, nextDelayMs} = scenario
    let opened = TimelineReplay.advance(
      fresh,
      0.0,
      Some("SystemLogMessage"),
      Some(dict{"id": "7DC", "param1": arena}),
    )
    let signal = dict{"id": abilityId, "source": source}
    let rotation = TimelineReplay.advance(
      opened,
      rotationMs -. arenaMs,
      Some("Ability"),
      Some(signal),
    )
    let repeatAtMs = repeatMs -. arenaMs
    [repeatAtMs -. 50001.0, repeatAtMs +. 50000.0]->Array.forEach(
      atMs => {
        let outside = TimelineReplay.advance(rotation, atMs, Some("Ability"), Some(signal))
        equal(outside.scopes->Array.map(({id}) => id), rotation.scopes->Array.map(({id}) => id))
      },
    )
    [repeatAtMs -. 50000.0, repeatAtMs +. 100.0, repeatAtMs +. 49999.0]->Array.forEach(
      atMs => {
        let restarted = TimelineReplay.advance(rotation, atMs, Some("Ability"), Some(signal))
        contains(
          upcoming(restarted),
          someObject({
            "eventId": `${boss}/rotation/${Driver.text(scenario.nextId)}`,
            "remainingMs": nextDelayMs,
          }),
        )
      },
    )
    let missed = TimelineReplay.advance(rotation, repeatAtMs +. 100.0, None, None)
    contains(
      upcoming(missed),
      someObject({
        "eventId": `${boss}/rotation/${Driver.text(scenario.tailId)}`,
        "remainingMs": nextDelayMs -. 100.0,
      }),
    )
  })
)

(
  [
    {
      run: "complete",
      opening: true,
      firstCast: true,
      later: true,
      initial: ["global.goLeft"],
      last: "global.goRight",
    },
    {
      run: "first cast omitted",
      opening: true,
      firstCast: false,
      later: true,
      initial: [],
      last: "global.goRight",
    },
    {
      run: "center evidence omitted",
      opening: false,
      firstCast: true,
      later: true,
      initial: ["dodgeCleave"],
      last: "global.goRight",
    },
    {
      run: "edge evidence omitted",
      opening: true,
      firstCast: false,
      later: false,
      initial: [],
      last: "dodgeCleave",
    },
    {
      run: "confirmed center cast and missing Lifesbreath",
      opening: true,
      firstCast: true,
      later: false,
      initial: ["global.goLeft"],
      last: "global.goRight",
    },
    {
      run: "both observations omitted",
      opening: false,
      firstCast: true,
      later: false,
      initial: ["dodgeCleave"],
      last: "dodgeCleave",
    },
  ]: array<embraceCase>
)->Array.forEach(scenario =>
  check(
    "the-dead-ends",
    `uses current Loving Embrace evidence with ${Driver.text(scenario.run)}`,
    () => {
      let driver = start()
      driver.log(100.0, seal("100A"))->ignore
      driver.log(67900.0, Input.action("6554", rala, None))->ignore
      if scenario.opening {
        driver.log(
          82100.0,
          Input.action("6559", rala, Some({targetIndex: 1.0, targetCount: 3.0})),
        )->ignore
      }
      if scenario.firstCast {
        driver.log(90300.0, Input.cast("6557", rala, None, None))->ignore
      }
      equal(driver.alerts->Array.map(({messageKey}) => messageKey), scenario.initial)
      if scenario.later {
        driver.log(149500.0, Input.action("6554", rala, None))->ignore
      }
      partial(
        driver.log(155700.0, Input.cast("6557", rala, None, None)).alerts,
        [{"messageKey": scenario.last, "dueMs": 155700.0}],
      )
      equal(driver.failures, [])
    },
  )
)

check("the-dead-ends", "uses the opening Benevolence cast even when its effect is missing", () => {
  let driver = start()
  driver.log(100.0, seal("100A"))->ignore
  partial(
    driver.log(80600.0, Input.cast("655A", rala, Some(player), None)).alerts,
    [{"messageKey": "global.stackOnYou"}],
  )
  partial(
    driver.log(90300.0, Input.cast("6557", rala, None, None)).alerts,
    [{"messageKey": "global.goLeft"}],
  )
  equal(driver.failures, [])
})

(
  [
    {
      input: "cast on another player",
      atMs: 134400.0,
      line: Input.cast("655C", rala, Some(partyMember), None),
      keys: [],
    },
    {
      input: "cast on the local player",
      atMs: 134400.0,
      line: Input.cast("655C", rala, Some(player), None),
      keys: ["global.spread"],
    },
    {
      input: "effect without a cast",
      atMs: 135900.0,
      line: Input.action("655B", rala, Some({targetIndex: 1.0, targetCount: 3.0})),
      keys: [],
    },
  ]: array<embraceInput>
)->Array.forEach(({input, atMs, line, keys}) =>
  check(
    "the-dead-ends",
    `uses Still Embrace ${Driver.text(input)} without a seal or Lifesbreath`,
    () => {
      let driver = start()
      equal(driver.log(atMs, line).alerts->Array.map(({messageKey}) => messageKey), keys)
      partial(
        driver.log(155700.0, Input.cast("6557", rala, None, None)).alerts,
        [{"messageKey": "global.goRight"}],
      )
      equal(driver.upcoming(), [])
      equal(driver.failures, [])
    },
  )
)

check(
  "the-dead-ends",
  "uses the left-cast variant and drops directional evidence after a wipe",
  () => {
    let driver = start()
    driver.log(100.0, seal("100A"))->ignore
    driver.log(82100.0, Input.action("6559", rala, None))->ignore
    partial(
      driver.log(90300.0, Input.cast("6558", rala, None, None)).alerts,
      [{"messageKey": "global.goRight"}],
    )
    driver.log(
      149500.0,
      Input.action("6554", rala, Some({targetIndex: 1.0, targetCount: 3.0})),
    )->ignore
    partial(
      driver.log(155700.0, Input.cast("6558", rala, None, None)).alerts,
      [{"messageKey": "global.goLeft"}],
    )
    driver.log(180000.0, "SystemLogMessage 29:80000001:7DE:0:100A:F")->ignore
    driver.log(180900.0, Input.action("6554", rala, None))->ignore
    partial(
      driver.log(181000.0, Input.cast("6558", rala, None, None)).alerts,
      [{"messageKey": "dodgeCleave"}],
    )
    equal(driver.upcoming(), [])
    equal(driver.failures, [])
  },
)

(
  [
    {previousStep: "opening", nextSealMs: 130000.0},
    {previousStep: "rotation", nextSealMs: 215000.0},
  ]: array<retryCase>
)->Array.forEach(({previousStep, nextSealMs}) =>
  check(
    "the-dead-ends",
    `uses the fresh pull after a seal while the old ${Driver.text(previousStep)} is active`,
    () => {
      let driver = start()
      let rightCleave = Input.cast("6557", rala, None, None)
      let benevolence = Input.action("6559", rala, None)
      driver.log(100.0, seal("100A"))->ignore
      driver.log(82100.0, benevolence)->ignore
      partial(driver.log(90300.0, rightCleave).alerts, [{"messageKey": "global.goLeft"}])
      if previousStep == "rotation" {
        driver.log(149500.0, Input.action("6554", rala, None))->ignore
      }
      driver.log(nextSealMs -. 5000.0, "260 104:0:1:0:1")->ignore
      let sealed = driver.log(nextSealMs, seal("100A"))
      equal(observedPhase(sealed), Some("ra-la/opening"))
      let earlyBreath = driver.log(nextSealMs +. 67800.0, Input.action("6554", rala, None))
      equal(observedPhase(earlyBreath), Some("ra-la/opening"))
      driver.log(nextSealMs +. 81000.0, benevolence)->ignore
      partial(driver.session.sharedState, {"embrace": Null.null})
      driver.log(nextSealMs +. 82000.0, Input.action("6559", rala, None))->ignore
      partial(
        driver.log(nextSealMs +. 90200.0, rightCleave).alerts,
        [{"messageKey": "global.goLeft", "dueMs": nextSealMs +. 90200.0}],
      )
      equal(driver.failures, [])
    },
  )
)

(
  [
    {
      boss: "grebuloff",
      arena: "1008",
      retryMs: 45000.0,
      rotationDelayMs: 50200.0,
      firstEventId: "grebuloff/opening/miasmata-10181",
      firstDelayMs: 18100.0,
    },
    {
      boss: "peacekeeper",
      arena: "1009",
      retryMs: 70000.0,
      rotationDelayMs: 77300.0,
      firstEventId: "peacekeeper/opening/decimation-20120",
      firstDelayMs: 12000.0,
    },
  ]: array<retrySeal>
)->Array.forEach(scenario =>
  check(
    "the-dead-ends",
    `restarts ${scenario.boss}'s opening clock on an observed retry seal`,
    () => {
      let {boss, arena, retryMs, rotationDelayMs, firstEventId, firstDelayMs} = scenario
      let driver = start()
      let firstSealMs = 100.0
      driver.log(firstSealMs, seal(arena))->ignore
      driver.log(retryMs -. 5000.0, "260 104:0:1:0:1")->ignore
      driver.log(retryMs, seal(arena))->ignore
      contains(driver.upcoming(), someObject({"id": firstEventId, "remainingMs": firstDelayMs}))
      equal(observedPhase(driver.tick(firstSealMs +. rotationDelayMs)), Some(`${boss}/opening`))
      equal(observedPhase(driver.tick(retryMs +. rotationDelayMs)), Some(`${boss}/rotation`))
      equal(driver.failures, [])
    },
  )
)

check("the-dead-ends", "warns the actual Certain Solitude target on line 21", () => {
  let driver = start()
  let other = Input.action("6EBD", grebuloff, Some({target: partyMember, actionSequence: "100"}))
  let local = Input.action("6EBD", grebuloff, Some({target: player, actionSequence: "101"}))
  equal(driver.log(100.0, other).alerts, [])
  partial(driver.log(200.0, local).alerts, [{"messageKey": "global.doritoStack", "dueMs": 200.0}])
  equal(driver.failures, [])
})

check(
  "the-dead-ends",
  "warns the local player on the later Certain Solitude target row of the same action",
  () => {
    let driver = start()
    let row = (target: Input.actor, targetIndex) =>
      Input.action(
        "6EBD",
        grebuloff,
        Some({actionSequence: "100", target, targetIndex, targetCount: 2.0}),
      )
    equal(driver.log(100.0, row(partyMember, 0.0)).alerts, [])
    partial(
      driver.log(100.0, row(player, 1.0)).alerts,
      [{"messageKey": "global.doritoStack", "dueMs": 100.0}],
    )
    equal(driver.failures, [])
  },
)

[
  (Some(player), "tankLaserOnYou", "alert", None),
  (
    Some(partyMember),
    "tankLaserOnPlayer",
    "alert",
    Some(dict{"player": ContentRuntime.Text(partyMember.name)}),
  ),
  (None, "tankLaser", "info", None),
]->Array.forEach(((target, key, severity, values)) =>
  check("the-dead-ends", `announces Elimination as ${key}`, () => {
    let driver = start()
    let {alerts} = driver.log(100.0, Input.cast("654F", peacekeeper, target, None))
    partial(alerts, [{"messageKey": key, "severity": severity}])
    equal(alertValues(alerts->Array.get(0)), values)
  })
)

checkAsync(
  "the-dead-ends",
  "gives a named info warning to non-healers when Elimination targets another player",
  async () => {
    let driver = start(~job=JobIds.jobIds.drg->Int.toFloat, ())
    let cast = driver.log(100.0, Input.cast("654F", peacekeeper, Some(partyMember), None))
    partial(
      cast.alerts,
      [
        {
          "messageKey": "avoidLaserOnPlayer",
          "speechKey": "avoidLaserOnPlayer",
          "severity": "info",
          "dueMs": 100.0,
          "values": {"player": partyMember.name},
        },
      ],
    )
    let locale = await ContentRuntime.createI18n("en", entry.catalogs)
    let values = alertValues(cast.alerts->Array.get(0))
    equal(
      translatedMessage(locale, "avoidLaserOnPlayer", Some({language: "en", ?values})),
      Some("Avoid Laser on Other Player"),
    )
    equal(
      translatedMessage(locale, "avoidLaserOnPlayer", Some({language: "ko", ?values})),
      Some("탱커 레이저 피하기: Other Player"),
    )
    equal(driver.failures, [])
  },
)

check("the-dead-ends", "keeps Elimination neutral while the player's identity is unknown", () => {
  let driver = createDriver(entry, "dead-ends", None, None)
  driver.next(Driver.wire(Input.zone(1.0, 0.0, "3CD")))->ignore
  let laser = Input.cast("654F", peacekeeper, Some(player), None)
  partial(driver.log(100.0, laser).alerts, [{"messageKey": "tankLaser", "severity": "info"}])
  driver.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 200.0,
      "playerId": player.id,
      "job": JobIds.jobIds.war->Int.toFloat,
    }),
  )->ignore
  partial(driver.log(300.0, laser).alerts, [{"messageKey": "tankLaserOnYou", "severity": "alert"}])
  equal(driver.failures, [])
})

check(
  "the-dead-ends",
  "keeps Elimination neutral after learning the player's ID and before learning their role",
  () => {
    let driver = createDriver(entry, "dead-ends", None, None)
    driver.next(Driver.wire(Input.zone(1.0, 0.0, "3CD")))->ignore
    driver.log(50.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
    let laser = Input.cast("654F", peacekeeper, Some(partyMember), None)
    partial(
      driver.log(100.0, laser).alerts,
      [{"messageKey": "tankLaser", "severity": "info", "dueMs": 100.0}],
    )
    driver.next(
      Driver.wire({
        "kind": "playerSnapshot",
        "elapsedMs": 200.0,
        "playerId": player.id,
        "job": JobIds.jobIds.drg->Int.toFloat,
      }),
    )->ignore
    partial(
      driver.log(300.0, laser).alerts,
      [{"messageKey": "avoidLaserOnPlayer", "severity": "info", "dueMs": 300.0}],
    )
    equal(driver.failures, [])
  },
)

(
  [
    {actor: grebuloff, abilityId: "653C", castAtMs: 13100.0},
    {actor: peacekeeper, abilityId: "6550", castAtMs: 7000.0},
    {actor: rala, abilityId: "655E", castAtMs: 8500.0},
  ]: array<cleaveCase>
)->Array.forEach(({actor, abilityId, castAtMs}) =>
  check("the-dead-ends", `announces ${actor.name}'s raidwide without a seal`, () => {
    let driver = start()
    let cast = driver.log(castAtMs, Input.cast(abilityId, actor, None, None))
    partial(cast.alerts, [{"messageKey": "global.aoe", "dueMs": castAtMs}])
    let hit = driver.log(castAtMs +. 5000.0, Input.action(abilityId, actor, None))
    equal(hit.alerts, [])
    partial(timelineFrame(hit), {"running": false})
    equal(driver.upcoming(), [])
  })
)

check(
  "the-dead-ends",
  "closes the previous arena on combat exit and recognizes Korean sources in the next arena",
  () => {
    let driver = start(~job=JobIds.jobIds.whm->Int.toFloat, ~logLanguage="ko", ())
    driver.log(100.0, seal("1008"))->ignore
    driver.log(170000.0, "260 104:0:0:0:1")->ignore
    equal(driver.upcoming(), [])
    driver.log(180000.0, "260 104:0:1:0:1")->ignore
    driver.log(190000.0, seal("1009"))->ignore
    let boss: Input.actor = {...peacekeeper, name: "평화수호자"}
    let cast = driver.log(197000.0, Input.cast("6550", boss, None, None))
    partial(cast.alerts, [{"messageKey": "global.aoe", "dueMs": 197000.0}])
    equal(observedPhase(cast), Some("peacekeeper/opening"))
    equal(driver.failures, [])
  },
)

[
  (JobIds.jobIds.whm->Int.toFloat, ["global.esunaPlayer", "healPlayerToFull"]),
  (JobIds.jobIds.drg->Int.toFloat, []),
]->Array.forEach(((job, keys)) =>
  check(
    "the-dead-ends",
    `distinguishes Esuna from full healing for job ${Driver.text(job)}`,
    () => {
      let driver = start(~job, ())
      driver.log(100.0, Input.gain("B95", grebuloff, partyMember, None, None))->ignore
      driver.log(200.0, Input.gain("6E9", rala, partyMember, None, None))->ignore
      equal(driver.alerts->Array.map(({messageKey}) => messageKey), keys)
      driver.alerts->Array.forEach(
        alert => {
          equal(
            alertValues(Some(alert)),
            Some(dict{"player": ContentRuntime.Text(partyMember.name)}),
          )
        },
      )
    },
  )
)

checkAsync(
  "the-dead-ends",
  "renders the source labels and the neutral cleave warning in both languages",
  async () => {
    let locale = await ContentRuntime.createI18n("en", entry.catalogs)
    equal(
      translatedTimeline(locale, "No Future (circles)", Some({language: "en"})),
      Some("No Future (circles)"),
    )
    equal(
      translatedTimeline(locale, "No Future (circles)", Some({language: "ko"})),
      Some("미래는 없다 (장판)"),
    )
    equal(translatedMessage(locale, "dodgeCleave", Some({language: "en"})), Some("Dodge Cleave"))
    equal(
      translatedMessage(locale, "dodgeCleave", Some({language: "ko"})),
      Some("부채꼴 공격 피하기"),
    )
  },
)
