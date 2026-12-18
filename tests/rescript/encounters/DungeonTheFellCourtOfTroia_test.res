open EndwalkerDungeonScenario
type sourceBounds = {
  step: string,
  origin: float,
  end: float,
  omit?: array<float>,
  unsync?: array<float>,
}
@module("$project/tests/fixtures/cactbot/the_fell_court_of_troia.txt?raw")
external original: string = "default"
@module("$project/src/content/encounters/06-ew/dungeons/the-fell-court-of-troia/timeline.kdl?raw")
external timeline: string = "default"
let registration = {
  let entry = registration("ew-dungeon-the-fell-court-of-troia")

  entry
}
let document = readDocument(timeline)
let parsed = TimelineSourceParity.parse({path: "the_fell_court_of_troia.txt", source: original})
let rows = parsed.rows->Array.filter(row => row.kind == "event")
let fresh = createTimeline(document)
let seal = (frame, atMs, arena) =>
  TimelineReplay.advance(
    frame,
    atMs,
    Some("SystemLogMessage"),
    Some(dict{"id": "7DC", "param1": arena}),
  )
let cast = (frame, atMs, id, source) =>
  TimelineReplay.advance(frame, atMs, Some("StartsUsing"), Some(dict{"id": id, "source": source}))
let effect = (frame, atMs, id, source) =>
  TimelineReplay.advance(frame, atMs, Some("Ability"), Some(dict{"id": id, "source": source}))
let upcoming = frame => TimelineRuntime.project(frame, {horizonMs: 30000.0, maxRows: 30.0}).rows
let nextEvent = (frame, eventId, remainingMs) => {
  contains(upcoming(frame), someObject({"eventId": eventId, "remainingMs": remainingMs}))
}
(
  [
    {step: "dreamers/dark-vision", origin: 1200000.0, end: 1400000.0, omit: [1200000.0]},
    {step: "dreamers/unite-mare", origin: 1600000.0, end: 1800000.0, omit: [1600000.0]},
    {step: "dreamers/nightmare", origin: 1800000.0, end: 2000000.0, omit: [1800000.0]},
    {step: "beatrice/opening", origin: 2000000.0, end: 2074000.0, omit: [2000000.0]},
    {step: "beatrice/rotation", origin: 2074000.0, end: 3000000.0, unsync: [2074000.0, 2164200.0]},
    {step: "scarmiglione/opening", origin: 3000000.0, end: 3098400.0, omit: [3000000.0]},
    {step: "scarmiglione/adds", origin: 3098400.0, end: 3206400.0, unsync: [3098400.0]},
    {
      step: "scarmiglione/rotation",
      origin: 3222700.0,
      end: Float.Constants.positiveInfinity,
      unsync: [3222700.0, 3318900.0],
    },
  ]: array<sourceBounds>
)->Array.forEach(({step, origin, end, ?omit, ?unsync}) =>
  check("the-fell-court-of-troia", `preserves the source schedule for ${Driver.text(step)}`, () => {
    equal(parsed.diagnostics, [])
    let actual = document.phases->Array.find(({id}) => id == step)
    if actual == None {
      JsError.throwWithMessage("Missing schedule for " ++ Driver.text(step))
    }
    let omitted = omit->Option.getOr([])
    let withoutSync = unsync->Option.getOr([])
    let body =
      rows
      ->Array.filter(({atMs}) => atMs >= origin && atMs < end && !(omitted->Array.includes(atMs)))
      ->Array.map(
        row => {
          let signal = withoutSync->Array.includes(row.atMs) ? None : row.signal
          let beforeMs =
            row.beforeMs > 2500.0 ? min(row.beforeMs, row.atMs -. origin) : row.beforeMs
          {...row, signal, beforeMs}
        },
      )
    scheduleMatches(body, actual, origin)->ignore
  })
)

let dreamer = "Evil Dreamer"
check(
  "the-fell-court-of-troia",
  "keeps early waves observation-driven when their shared cast has no ordinal",
  () => {
    let opening = seal(fresh, 0.0, "1058")
    equal(upcoming(TimelineReplay.advance(opening, 190000.0, None, None)), [])
    let first = cast(opening, 10000.0, "73B8", dreamer)
    nextEvent(first, "dreamers/dark-vision/dark-vision-12080", 8000.0)->ignore
    let sameWave = cast(first, 10001.0, "73B8", dreamer)
    nextEvent(sameWave, "dreamers/dark-vision/dark-vision-12080", 7999.0)->ignore
    let second = cast(sameWave, 250000.0, "73B8", dreamer)
    nextEvent(second, "dreamers/dark-vision/dark-vision-12080", 8000.0)->ignore
    equal(
      upcoming(second)->Array.some(({eventId}) => eventId->String.includes("void-gravity")),
      false,
    )
    let gravity = effect(second, 258000.0, "73BA", dreamer)
    equal(
      gravity.cues,
      someArray([
        someObject({"eventId": "dreamers/dark-vision/reaction/void-gravity/void-gravity-14080"}),
      ]),
    )
    let third = cast(opening, 38000.0, "73BB", dreamer)
    nextEvent(third, "dreamers/unite-mare/unite-mare-16080", 8000.0)->ignore
  },
)

[
  (17000.0, "unite-mare-18280", 11000.0),
  (28000.0, "unite-mare-18390", 11000.0),
  (39000.0, "unite-mare-18500", 11000.0),
  (50000.0, "endless-nightmare-enrage-18600", 10000.0),
]->Array.forEach(((delay, next, remaining)) =>
  check(
    "the-fell-court-of-troia",
    `confirms the final wave at a surviving Unite Mare effect ${Driver.text(
        delay,
      )}ms from its cast`,
    () => {
      let third = cast(fresh, 38000.0, "73BB", dreamer)
      let pending = cast(third, 65000.0, "73BE", dreamer)
      equal(pending.TimelineState.phaseId, Some("dreamers/nightmare-pending"))
      equal(upcoming(TimelineReplay.advance(pending, 65000.0 +. delay, None, None)), [])
      let confirmed = effect(pending, 65000.0 +. delay, "73B6", dreamer)
      equal(confirmed.TimelineState.phaseId, Some("dreamers/nightmare"))
      nextEvent(confirmed, "dreamers/nightmare/" ++ next, remaining)->ignore
      equal(
        cast(confirmed, 125000.0, "73BE", dreamer).TimelineState.phaseId,
        Some("dreamers/nightmare"),
      )
    },
  )
)

check(
  "the-fell-court-of-troia",
  "keeps an isolated enrage cast uncommitted and ignores out-of-window or wrong-source effects",
  () => {
    let opening = seal(fresh, 0.0, "1058")
    let pending = cast(opening, 125000.0, "73BE", dreamer)
    equal(upcoming(pending), [])
    [
      effect(pending, 139499.0, "73B6", dreamer),
      effect(pending, 142000.0, "73B6", "Other Source"),
      effect(pending, 144500.0, "73B6", dreamer),
    ]->Array.forEach(trial => {
      equal(trial.TimelineState.phaseId, Some("dreamers/nightmare-pending"))
      equal(upcoming(trial), [])
    })
  },
)

check(
  "the-fell-court-of-troia",
  "uses Beatrice's Voidshaker only inside the current loop's repeat window",
  () => {
    let opening = seal(fresh, 0.0, "1059")
    equal(
      TimelineReplay.advance(opening, 73999.0, None, None).TimelineState.phaseId,
      Some("beatrice/opening"),
    )
    equal(
      TimelineReplay.advance(opening, 74000.0, None, None).TimelineState.phaseId,
      Some("beatrice/rotation"),
    )
    let rotation = effect(opening, 73700.0, "747E", "Beatrice")
    [83900.0, 243899.0]->Array.forEach(atMs => {
      nextEvent(
        effect(rotation, atMs, "747E", "Beatrice"),
        "beatrice/rotation/void-nail-20770",
        3000.0,
      )->ignore
    })
    [83899.0, 243900.0]->Array.forEach(atMs => {
      excludes(
        upcoming(effect(rotation, atMs, "747E", "Beatrice")),
        someObject({"eventId": "beatrice/rotation/void-nail-20770", "remainingMs": 3000.0}),
      )
    })
    nextEvent(
      TimelineReplay.advance(rotation, 163900.0, None, None),
      "beatrice/rotation/void-nail-21672",
      3000.0,
    )->ignore
    let retry = seal(opening, 73999.0, "1059")
    equal(
      TimelineReplay.advance(retry, 74000.0, None, None).TimelineState.phaseId,
      Some("beatrice/opening"),
    )
    nextEvent(retry, "beatrice/opening/middle-20113", 11300.0)->ignore
    let laterRetry = seal(rotation, 130000.0, "1059")
    nextEvent(laterRetry, "beatrice/opening/middle-20113", 11300.0)->ignore
  },
)

let scarmiglione = "Scarmiglione"
check(
  "the-fell-court-of-troia",
  "keeps the post-add clock unresolved until a rotation action identifies it",
  () => {
    let opening = seal(fresh, 0.0, "105A")
    let movement = effect(opening, 88900.0, "761D", scarmiglione)
    equal(movement.TimelineState.phaseId, Some("scarmiglione/opening"))
    equal(
      TimelineReplay.advance(movement, 98399.0, None, None).TimelineState.phaseId,
      Some("scarmiglione/opening"),
    )
    let adds = TimelineReplay.advance(movement, 98400.0, None, None)
    equal(adds.TimelineState.phaseId, Some("scarmiglione/adds"))
    nextEvent(adds, "scarmiglione/adds/nox-31155", 17100.0)->ignore
    equal(upcoming(TimelineReplay.advance(adds, 206400.0, None, None)), [])
    let unknown = effect(adds, 190000.0, "761D", scarmiglione)
    equal(unknown.TimelineState.phaseId, Some("scarmiglione/adds"))
    equal(
      upcoming(unknown)->Array.some(({eventId}) => eventId->String.includes("/rotation/")),
      false,
    )
    let returned = effect(unknown, 200200.0, "7617", scarmiglione)
    nextEvent(returned, "scarmiglione/rotation/blighted-bedevilment-32372", 14500.0)->ignore
    [246400.0, 346399.0]->Array.forEach(atMs => {
      nextEvent(
        effect(returned, atMs, "7617", scarmiglione),
        "scarmiglione/rotation/blighted-bedevilment-32372",
        14500.0,
      )->ignore
    })
    nextEvent(
      TimelineReplay.advance(returned, 296400.0, None, None),
      "scarmiglione/rotation/blighted-bedevilment-33334",
      14500.0,
    )->ignore
    equal(effect(fresh, 200200.0, "7617", scarmiglione).TimelineState.running, false)
    [fresh, adds]->Array.forEach(start => {
      let recovered = effect(start, 219400.0, "762D", scarmiglione)
      nextEvent(recovered, "scarmiglione/rotation/void-vortex-32469", 5000.0)->ignore
    })
  },
)

let startDriver = (~logLanguage="en", ()) => {
  let driver = createDriver(registration, "troia", Some(logLanguage), None)
  driver.next(Driver.wire(Input.zone(1.0, 0.0, "42E")))->ignore
  driver.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 1.0,
      "playerId": "10000001",
      "job": JobIds.jobIds.whm->Int.toFloat,
    }),
  )->ignore
  driver.log(10.0, "260 104:0:0:0:0")->ignore
  driver.log(20.0, "260 104:0:1:0:1")->ignore
  driver
}
check(
  "the-fell-court-of-troia",
  "keeps warnings without the seal and limits repeated gaze calls",
  () => {
    let driver = startDriver(~logLanguage="ko", ())
    let eyes: Input.actor = {id: "40000001", name: "몽마"}
    let boss: Input.actor = {id: "40000002", name: "베아트리체"}
    let player: Input.actor = {id: "10000001", name: "Player"}
    partial(
      driver.log(100.0, Input.cast("73B8", eyes, None, None)).alerts,
      [{"messageKey": "avoidEyeLasers", "severity": "info"}],
    )
    equal(driver.log(101.0, Input.cast("73B8", {...eyes, id: "40000003"}, None, None)).alerts, [])
    partial(
      driver.log(150.0, Input.cast("73BA", eyes, Some(player), None)).alerts,
      [{"messageKey": "global.spread", "severity": "info"}],
    )
    partial(
      driver.log(200.0, Input.cast("7484", boss, None, None)).alerts,
      [{"messageKey": "lookAwayFromRings", "severity": "alert"}],
    )
    equal(driver.log(4200.0, Input.cast("7484", boss, None, None)).alerts, [])
    partial(
      driver.log(10200.0, Input.cast("7484", boss, None, None)).alerts,
      [{"messageKey": "lookAwayFromRings", "severity": "alert"}],
    )
    equal(driver.failures, [])
  },
)

check("the-fell-court-of-troia", "keeps Scarmiglione's effect and warned cast IDs distinct", () => {
  let driver = startDriver()
  let boss: Input.actor = {id: "40000003", name: scarmiglione}
  let player: Input.actor = {id: "10000001", name: "Player"}
  ["7617", "7636"]->Array.forEach(abilityId => {
    equal(driver.log(100.0, Input.cast(abilityId, boss, Some(player), None)).alerts, [])
  })
  partial(
    driver.log(200.0, Input.cast("7619", boss, Some(player), None)).alerts,
    [{"messageKey": "global.spread", "severity": "info"}],
  )
  partial(
    driver.log(300.0, Input.cast("7637", boss, Some(player), None)).alerts,
    [{"messageKey": "global.tankCleaveOnYou", "severity": "info"}],
  )
})

checkAsync(
  "the-fell-court-of-troia",
  "renders observed mechanic text in both languages",
  async () => {
    let locale = await ContentRuntime.createI18n("en", registration.catalogs)
    equal(translatedTimeline(locale, "Firedamp", Some({language: "en"})), Some("Firedamp"))
    equal(translatedTimeline(locale, "Firedamp", Some({language: "ko"})), Some("폭발 가스"))
    equal(
      translatedMessage(locale, "knockbackIntoWall", Some({language: "en"})),
      Some("Knockback Into Wall"),
    )
    equal(
      translatedMessage(locale, "knockbackIntoWall", Some({language: "ko"})),
      Some("벽으로 넉백되기"),
    )
  },
)
