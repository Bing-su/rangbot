open EndwalkerDungeonScenario
@module("$project/tests/fixtures/cactbot/alzadaals_legacy.txt?raw")
external original: string = "default"
@module("$project/src/content/encounters/06-ew/dungeons/alzadaals-legacy/timeline.kdl?raw")
external timeline: string = "default"
let registration = registration("ew-dungeon-alzadaals-legacy")
let document = readDocument(timeline)
let parsed = TimelineSourceParity.parse({path: "alzadaals_legacy.txt", source: original})
let rows = parsed.rows->Array.filter(row => row.kind == "event")
let fresh = createTimeline(document)
let project = frame => TimelineRuntime.project(frame, {horizonMs: 30000.0, maxRows: 30.0}).rows
type rotation = {
  boss: string,
  arena: string,
  abilityId: string,
  nextId: string,
  tailId: string,
  source: string,
  delayMs: float,
  origin: float,
  start: float,
  repeat: float,
  end: float,
  window: float,
}
let rotations: array<rotation> = [
  {
    boss: "ambujam",
    arena: "103E",
    source: "Ambujam",
    abilityId: "6F59",
    origin: 0.0,
    start: 47600.0,
    repeat: 113800.0,
    end: 1000000.0,
    window: 30000.0,
    nextId: "corrosive-venom-toxin-shower-602",
    tailId: "corrosive-venom-toxin-shower-1264",
    delayMs: 12600.0,
  },
  {
    boss: "chariot",
    arena: "103F",
    source: "Armored Chariot",
    abilityId: "6F25",
    origin: 1000000.0,
    start: 1135000.0,
    repeat: 1246500.0,
    end: 2000000.0,
    window: 10000.0,
    nextId: "diffusion-ray-11451",
    tailId: "diffusion-ray-12566",
    delayMs: 10100.0,
  },
  {
    boss: "kapikulu",
    arena: "1040",
    source: "Kapikulu",
    abilityId: "6F72",
    origin: 2000000.0,
    start: 2151100.0,
    repeat: 2199400.0,
    end: Float.Constants.positiveInfinity,
    window: 2500.0,
    nextId: "billowing-bolts-21582",
    tailId: "billowing-bolts-22065",
    delayMs: 7100.0,
  },
]
let sourceSchedule = (origin, start, end, ~enters=[], ()) =>
  rows
  ->Array.filter(({atMs}) => atMs >= start && atMs < end)
  ->Array.map(row => {
    let signal = enters->Array.includes(row.atMs) ? None : row.signal
    let beforeMs = row.beforeMs > 2500.0 ? min(row.beforeMs, row.atMs -. origin) : row.beforeMs
    {...row, signal, beforeMs}
  })
rotations->Array.forEach(scenario =>
  check("alzadaals-legacy", `preserves the source schedule for ${scenario.boss}`, () => {
    equal(parsed.diagnostics, [])
    let {boss, origin, start, repeat, end} = scenario
    let opening = document.phases->Array.find(({id}) => id == `${boss}/opening`)
    let rotation = document.phases->Array.find(({id}) => id == `${boss}/rotation`)
    if opening == None || rotation == None {
      JsError.throwWithMessage("Missing schedule for " ++ boss)
    }
    scheduleMatches(sourceSchedule(origin, origin +. 1.0, start, ()), opening, origin)->ignore
    scheduleMatches(
      sourceSchedule(start, start, end, ~enters=[start, repeat], ()),
      rotation,
      start,
    )->ignore
  })
)

rotations->Array.forEach(scenario =>
  check(
    "alzadaals-legacy",
    `checks ${scenario.boss} repeat boundaries and omitted observations`,
    () => {
      let {
        boss,
        arena,
        source,
        abilityId,
        origin,
        start,
        repeat,
        nextId,
        tailId,
        delayMs,
        window,
      } = scenario
      let firstAtMs = start -. origin
      let seal = dict{"id": "7DC", "param1": arena}
      let effect = dict{"id": abilityId, "source": source}
      let opening = TimelineReplay.advance(fresh, 0.0, Some("SystemLogMessage"), Some(seal))
      equal(
        TimelineReplay.advance(opening, firstAtMs -. 1.0, None, None).TimelineState.phaseId,
        Some(`${boss}/opening`),
      )
      equal(
        TimelineReplay.advance(opening, firstAtMs, None, None).TimelineState.phaseId,
        Some(`${boss}/rotation`),
      )
      let observed = TimelineReplay.advance(
        opening,
        firstAtMs -. 200.0,
        Some("Ability"),
        Some(effect),
      )
      let repeatAtMs = repeat -. origin -. 200.0
      let expected = {"eventId": `${boss}/rotation/${nextId}`, "remainingMs": delayMs}
      [repeatAtMs -. window, repeatAtMs +. window -. 1.0]->Array.forEach(
        atMs => {
          contains(
            project(TimelineReplay.advance(observed, atMs, Some("Ability"), Some(effect))),
            someObject(expected),
          )
        },
      )
      [repeatAtMs -. window -. 1.0, repeatAtMs +. window]->Array.forEach(
        atMs => {
          excludes(
            project(TimelineReplay.advance(observed, atMs, Some("Ability"), Some(effect))),
            someObject(expected),
          )
        },
      )
      let missing = TimelineReplay.advance(
        observed,
        repeatAtMs,
        Some("Ability"),
        Some(withSource(effect, "Other actor")),
      )
      contains(
        project(missing),
        someObject({"eventId": `${boss}/rotation/${tailId}`, "remainingMs": delayMs}),
      )
      let retry = TimelineReplay.advance(
        opening,
        firstAtMs -. 1.0,
        Some("SystemLogMessage"),
        Some(seal),
      )
      equal(
        TimelineReplay.advance(retry, firstAtMs, None, None).TimelineState.phaseId,
        Some(`${boss}/opening`),
      )
      let lateRetry = TimelineReplay.advance(
        observed,
        repeatAtMs,
        Some("SystemLogMessage"),
        Some(seal),
      )
      equal(lateRetry.TimelineState.phaseId, Some(`${boss}/opening`))
    },
  )
)

check(
  "alzadaals-legacy",
  "uses the correct Chariot block for both switch IDs and keeps earlier 6F24 as a sync",
  () => {
    equal(
      rows
      ->Array.find(({atMs}) => atMs == 1246500.0)
      ->Option.flatMap(row => row.TimelineSourceParity.jump),
      Some({"kind": "jump", "target": 2135000.0}),
    )
    let opening = TimelineReplay.advance(
      fresh,
      0.0,
      Some("SystemLogMessage"),
      Some(dict{"id": "7DC", "param1": "103F"}),
    )
    let effect = dict{"id": "6F24", "source": "Armored Chariot"}
    let active = TimelineReplay.advance(opening, 135000.0, Some("Ability"), Some(effect))
    let earlier = TimelineReplay.advance(active, 220100.0, Some("Ability"), Some(effect))
    contains(
      project(earlier),
      someObject({"eventId": "chariot/rotation/articulated-bits-12293", "remainingMs": 9200.0}),
    )
    let repeated = TimelineReplay.advance(earlier, 246500.0, Some("Ability"), Some(effect))
    contains(
      project(repeated),
      someObject({"eventId": "chariot/rotation/rail-cannon-11552", "remainingMs": 20200.0}),
    )
  },
)

check(
  "alzadaals-legacy",
  "recovers only from the distinct first Tentacle Dig when the seal is missing",
  () => {
    let source = "Ambujam"
    equal(
      TimelineReplay.advance(
        fresh,
        47600.0,
        Some("Ability"),
        Some(dict{"id": "6F59", "source": source}),
      ).TimelineState.running,
      false,
    )
    let recovered = TimelineReplay.advance(
      fresh,
      20800.0,
      Some("Ability"),
      Some(dict{"id": "6F55", "source": source}),
    )
    equal(recovered.TimelineState.phaseId, Some("ambujam/opening"))
    contains(
      project(recovered),
      someObject({"eventId": "ambujam/opening/toxin-shower-334", "remainingMs": 12600.0}),
    )
  },
)

let ambujam: Input.actor = {id: "40000001", name: "Ambujam"}
let chariot: Input.actor = {id: "40000002", name: "Armored Chariot"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other Player"}
let arenaSeal = "SystemLogMessage 29:80000001:7DC:0:103E:F"
let arenaWipe = "SystemLogMessage 29:80000001:7DE:0:103E:F"
let combatExit = "260 104:1:0:1:0"
let map = (location, flags) => `257 101:800375A9:${flags}:${location}:00:0000`
let startDriver = (~logLanguage="en", ()) => {
  let driver = createDriver(registration, "alzadaal", Some(logLanguage), None)
  driver.next(Driver.wire(Input.zone(1.0, 0.0, "41A")))->ignore
  driver.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 1.0,
      "playerId": player.id,
      "job": JobIds.jobIds.whm->Int.toFloat,
    }),
  )->ignore
  driver.log(10.0, "260 104:0:0:0:0")->ignore
  driver.log(20.0, "260 104:0:1:0:1")->ignore
  driver
}
check(
  "alzadaals-legacy",
  "reads MapEffect at the Dig deadline and handles interleaved effect rows once",
  () => {
    let driver = startDriver(~logLanguage="ko", ())
    let source: Input.actor = {...ambujam, name: "암부잠"}
    driver.log(30.0, arenaSeal)->ignore
    driver.log(20830.0, Input.action("6F55", source, Some({actionSequence: "71"})))->ignore
    driver.log(21830.0, map("11", "00080004"))->ignore
    equal(driver.tick(23129.0).alerts, [])
    let single = driver.tick(23130.0).alerts
    partial(
      single,
      [{"messageKey": "safeDirection", "severity": "info", "values": {"direction": "SE"}}],
    )
    driver.log(47300.0, map("10", "00800004"))->ignore
    driver.log(47500.0, map("11", "02000004"))->ignore
    driver.log(
      47630.0,
      Input.action(
        "6F59",
        source,
        Some({actionSequence: "ABCD", targetIndex: 1.0, targetCount: 4.0}),
      ),
    )->ignore
    driver.log(
      47640.0,
      Input.action(
        "6F59",
        source,
        Some({actionSequence: "0000abcd", targetIndex: 2.0, targetCount: 4.0}),
      ),
    )->ignore
    driver.log(
      47650.0,
      Input.action(
        "6F55",
        source,
        Some({actionSequence: "71", targetIndex: 1.0, targetCount: 4.0}),
      ),
    )->ignore
    let double = driver.tick(49930.0).alerts
    partial(
      double,
      [
        {
          "messageKey": "safeWedge",
          "severity": "info",
          "speechKey": "safeWedge",
          "values": {"direction": "E", "otherDirection": "SE"},
        },
      ],
    )
    equal(driver.tick(49940.0).alerts, [])
    equal(driver.tick(49950.0).alerts, [])
    equal(driver.failures, [])
  },
)

[
  ("safeDirection", dict{"direction": ContentRuntime.Text("SE")}, "Go SE", "남동쪽으로"),
  (
    "safeWedge",
    dict{"direction": ContentRuntime.Text("E"), "otherDirection": ContentRuntime.Text("SE")},
    "Go E / SE",
    "동/남동쪽으로",
  ),
]->Array.forEach(((messageKey, values, en, ko)) =>
  checkAsync(
    "alzadaals-legacy",
    `renders the ${messageKey} callout in both languages`,
    async () => {
      let locale = await ContentRuntime.createI18n("en", registration.catalogs)
      equal(translatedMessage(locale, messageKey, Some({language: "en", values})), Some(en))
      equal(translatedMessage(locale, messageKey, Some({language: "ko", values})), Some(ko))
    },
  )
)

["10", "11"]->Array.forEach(missing =>
  check(
    "alzadaals-legacy",
    `withholds a direction when the newer ${missing} tentacle row is missing`,
    () => {
      let driver = startDriver()
      driver.log(21830.0, map("11", "02000004"))->ignore
      if missing == "10" {
        driver.log(47500.0, map("11", "02000004"))->ignore
      } else {
        driver.log(47500.0, map("10", "00800004"))->ignore
      }
      driver.log(47630.0, Input.action("6F59", ambujam, Some({actionSequence: "72"})))->ignore
      partial(driver.tick(49930.0).alerts, [{"messageKey": "avoidTentacleExplosions"}])
    },
  )
)

check("alzadaals-legacy", "does not treat cyan evidence as the single scarlet tentacle", () => {
  let driver = startDriver()
  driver.log(20600.0, map("10", "00080004"))->ignore
  driver.log(20830.0, Input.action("6F55", ambujam, Some({actionSequence: "71"})))->ignore
  partial(driver.tick(23130.0).alerts, [{"messageKey": "avoidTentacleExplosions"}])
})

[arenaSeal, arenaWipe, combatExit]->Array.forEach(reset =>
  check("alzadaals-legacy", `cancels an old pending Dig on ${Driver.text(reset)}`, () => {
    let driver = startDriver()
    driver.log(30.0, arenaSeal)->ignore
    driver.log(20830.0, Input.action("6F55", ambujam, Some({actionSequence: "71"})))->ignore
    driver.log(21700.0, map("11", "02000004"))->ignore
    driver.log(22000.0, reset)->ignore
    equal(driver.tick(23130.0).alerts, [])
  })
)

check("alzadaals-legacy", "warns the Graviton Cannon target four seconds before impact", () => {
  let driver = startDriver()
  let cast = (target: Input.actor) =>
    Input.cast("7373", chariot, Some(target), None)->String.replace(":1.50:", ":10.00:")
  driver.log(100.0, cast(player))->ignore
  driver.log(200.0, cast(other))->ignore
  equal(driver.tick(6099.0).alerts, [])
  partial(driver.tick(6100.0).alerts, [{"messageKey": "global.spread"}])
  equal(driver.tick(6200.0).alerts, [])
})

check("alzadaals-legacy", "targets stack and spread markers independently of the timeline", () => {
  let driver = startDriver()
  let marker = (id, target: Input.actor) =>
    `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`
  partial(
    driver.log(100.0, marker("00A1", other)).alerts,
    [{"messageKey": "global.stackOnPlayer", "values": {"player": other.name}}],
  )
  equal(driver.log(200.0, marker("0060", other)).alerts, [])
  partial(driver.log(300.0, marker("0060", player)).alerts, [{"messageKey": "global.spread"}])
})
