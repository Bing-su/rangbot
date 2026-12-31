open EncounterTimelineScenario
let boss: Input.actor = {id: "40000001", name: "Zodiark"}
let timestamp = "2026-11-27T00:00:00.0000000+00:00"
let checksum = "0123456789abcdef"
let cast = (ability, ~source=boss, ~x=100.0, ~y=100.0, ()) => {
  `20|${timestamp}|${Driver.text(source.id)}|${Driver.text(
      source.name,
    )}|${ability}|Action|E0000000||5.000|${Driver.text(x)}|${Driver.text(y)}|0|0|${checksum}`
}
let mapEffect = (location, ~flags="00200010", ()) => {
  `257|${timestamp}|800375A9|${Driver.text(flags)}|${location}|F3|0000|${checksum}`
}
let tether = (id, portalId) => {
  `35|${timestamp}|${Driver.text(boss.id)}|${Driver.text(
      boss.name,
    )}|${portalId}|Arcane Sigil|0000|0000|${Driver.text(id)}|0000|0000|0000|${checksum}`
}
let sigil = (id): Input.actor => {
  {id, name: "Arcane Sigil"}
}
let westSigil = sigil("40000002")
let eastSigil = sigil("40000003")
let middleSigil = sigil("40000004")
let registered = () => {
  let encounter = registration("ew-trial-zodiark-ex")

  encounter
}
let driver = (~observedPull=true, ()) => {
  let run = createDriver(registered(), "zodiark-ex", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "3E1")))->ignore
  if observedPull {
    run.log(0.0, "260 104:0:0:1:0")->ignore
  }
  run
}
check(
  "zodiark-ex",
  "keeps the current Paradeigma animals when an earlier target row arrives",
  () => {
    let run = driver()
    run.log(1000.0, Input.action("67BF", boss, Some({actionSequence: "A1"})))->ignore
    run.log(2000.0, Input.action("67BF", boss, Some({actionSequence: "A2"})))->ignore
    run.log(2001.0, mapEffect("09", ()))->ignore
    let trailing = Input.action(
      "67BF",
      boss,
      Some({actionSequence: "0000a1", targetIndex: 1.0, targetCount: 2.0}),
    )
    partial(
      run.log(2002.0, trailing).sharedState,
      {"paradeigmaNumber": 2.0, "animalLocations": ["09"]},
    )
  },
)

type replayCase = {
  name: string,
  observedPull: bool,
  inputs: array<(float, option<string>)>,
  expected: array<(float, string, string, string, float)>,
}
let cases: array<replayCase> = [
  {
    name: "rotates the third Paradeigma immediately and waits for the fifth Paradeigma firebar",
    observedPull: true,
    inputs: [
      (21000.0, Some(Input.action("67BF", boss, None))),
      (81800.0, Some(Input.action("67BF", boss, None))),
      (116300.0, Some(Input.action("67BF", boss, None))),
      (116400.0, Some(mapEffect("0D", ()))),
      (116500.0, Some(mapEffect("0F", ()))),
      (130000.0, Some(cast("6662", ()))),
      (155900.0, Some(Input.action("67BF", boss, None))),
      (390900.0, Some(Input.action("67BF", boss, None))),
      (391000.0, Some(mapEffect("15", ()))),
      (391050.0, Some(mapEffect("18", ()))),
      (391100.0, Some(mapEffect("0A", ()))),
      (391150.0, Some(mapEffect("0B", ()))),
      (400400.0, Some(cast("6662", ()))),
      (401100.0, Some(mapEffect("05", ~flags="00400020", ()))),
      (401399.0, None),
      (401400.0, None),
    ],
    expected: [
      (21000.0, "Under NW Quetzalcoatl", "북동쪽 새 밑으로", "alert", 3000.0),
      (130000.0, "Inside North", "북쪽 안", "alert", 3000.0),
      (401400.0, "NE bird (lean SE)", "북동쪽 새, (약간 남동쪽으로)", "alert", 3000.0),
    ],
  },
  {
    name: "batches front lasers and switches direction only at the first impact",
    observedPull: true,
    inputs: [
      (369300.0, Some(cast("67E4", ~source=westSigil, ~x=80.0, ~y=90.0, ()))),
      (369350.0, Some(cast("67E4", ~source=eastSigil, ~x=120.0, ~y=90.0, ()))),
      (369370.0, Some(cast("67E4", ~source=middleSigil, ~x=100.0, ~y=120.0, ()))),
      (369499.0, None),
      (369500.0, None),
      (374100.0, Some(cast("67E4", ~source=middleSigil, ~x=100.0, ~y=90.0, ()))),
      (374300.0, None),
      (374900.0, Some(Input.action("67E4", westSigil, None))),
      (374950.0, Some(Input.action("67E4", eastSigil, None))),
      (377900.0, Some(Input.action("67E4", middleSigil, None))),
    ],
    expected: [
      (369500.0, "middle (for laser)", "중앙 (레이저 피하기)", "alert", 4000.0),
      (374900.0, "sides (for laser)", "양옆 (레이저 피하기)", "alert", 3000.0),
    ],
  },
  {
    name: "recovers the fifth Paradeigma and seven-hit Styx after joining at the adds clear",
    observedPull: false,
    inputs: [
      (214400.0, Some(Input.action("67E9", boss, None))),
      (290900.0, Some(Input.action("67BF", boss, None))),
      (291000.0, Some(mapEffect("15", ()))),
      (291050.0, Some(mapEffect("18", ()))),
      (291100.0, Some(mapEffect("0A", ()))),
      (291150.0, Some(mapEffect("0B", ()))),
      (300400.0, Some(cast("6662", ()))),
      (301100.0, Some(mapEffect("05", ~flags="00400020", ()))),
      (301399.0, None),
      (301400.0, None),
      (381900.0, Some(cast("67F3", ()))),
      (415500.0, Some(cast("63A9", ()))),
    ],
    expected: [
      (301400.0, "NE bird (lean SE)", "북동쪽 새, (약간 남동쪽으로)", "alert", 3000.0),
      (381900.0, "Stack x7", "쉐어 7번", "alert", 3000.0),
      (415500.0, "Double fists", "양 옆 큰 원형 장판", "alert", 3000.0),
    ],
  },
  {
    name: "predicts two different Eclipse routes and advances once per explosion",
    observedPull: true,
    inputs: [
      (340000.0, Some(cast("67C3", ()))),
      (350000.0, Some(mapEffect("06", ~flags="00020001", ()))),
      (351000.0, Some(mapEffect("07", ~flags="00200010", ()))),
      (352000.0, Some(mapEffect("08", ~flags="00800040", ()))),
      (364700.0, Some(Input.action("67E7", boss, Some({actionSequence: "42"})))),
      (364710.0, Some(Input.action("67E7", boss, None))),
      (367000.0, Some(Input.action("67E7", boss, Some({actionSequence: "42"})))),
      (368700.0, Some(Input.action("67E7", boss, None))),
      (372700.0, Some(Input.action("67E7", boss, None))),
      (530000.0, Some(cast("67C3", ()))),
      (540000.0, Some(mapEffect("06", ~flags="10000800", ()))),
      (541000.0, Some(mapEffect("07", ~flags="00800040", ()))),
      (552800.0, Some(Input.action("67E7", boss, None))),
      (556800.0, Some(Input.action("67E7", boss, None))),
      (560800.0, Some(Input.action("67E7", boss, None))),
    ],
    expected: [
      (350000.0, "West", "서쪽", "alert", 3000.0),
      (351000.0, "West > Middle > Northeast", "서쪽 > 중앙 > 북동쪽", "info", 19000.0),
      (364700.0, "Middle", "중앙", "alert", 3000.0),
      (368700.0, "Northeast", "북동쪽", "alert", 3000.0),
      (540000.0, "Northwest", "북서쪽", "alert", 3000.0),
      (541000.0, "Northwest > West > North", "북서쪽 > 서쪽 > 북쪽", "info", 19000.0),
      (552800.0, "West", "서쪽", "alert", 3000.0),
      (556800.0, "North", "북쪽", "alert", 3000.0),
    ],
  },
]
cases->Array.forEach(({name, observedPull, inputs, expected}) =>
  checkAsync("zodiark-ex", name, async () => {
    let run = driver(~observedPull, ())
    inputs->Array.forEach(
      ((atMs, line)) => {
        switch line {
        | None => run.tick(atMs)->ignore
        | Some(line) => run.log(atMs, line)->ignore
        }
      },
    )
    equal(run.failures, [])
    let translator = await ContentRuntime.createI18n("en", registered().catalogs)
    let rendered = run.alerts->Array.map(
      alert => {
        let values = renderValues(alert)
        let speech = alert.speechKey->Option.getOrThrow(~message="Missing Zodiark speech key")
        let en: ContentRuntime.messageOptions = {language: "en", ?values}
        let ko: ContentRuntime.messageOptions = {language: "ko", ?values}
        let english = translatedMessage(translator, alert.messageKey, Some(en))->Option.getOrThrow
        let korean = translatedMessage(translator, alert.messageKey, Some(ko))->Option.getOrThrow
        equal(translatedMessage(translator, speech, Some(en)), Some(english))
        equal(translatedMessage(translator, speech, Some(ko)), Some(korean))
        (alert.dueMs, english, korean, severity(alert), duration(alert))
      },
    )
    equal(rendered, expected)
  })
)
checkAsync(
  "zodiark-ex",
  "does not reuse the previous portal's direction when the tether target is unavailable",
  async () => {
    let run = driver()
    let first = run.log(1000.0, tether("00A4", westSigil.id))
    run.reply(
      1000.0,
      run.request(Some(first)),
      PositionQuery.Positions({
        positions: [{actorId: westSigil.id, sampledAtMs: 1000.0, x: 80.0, y: 100.0}],
      }),
    )->ignore
    equal(run.alerts->Array.length, 1)
    let alert = at(run.alerts, 0)
    let translator = await ContentRuntime.createI18n("en", registered().catalogs)
    equal(
      translatedMessage(translator, alert.messageKey, Some({values: ?renderValues(alert)})),
      Some("West Cone"),
    )
    let second = run.log(2000.0, tether("00AB", eastSigil.id))
    equal(second.alerts, [])
    run.reply(2000.0, run.request(Some(second)), PositionQuery.UnavailableReply({}))->ignore
    equal(run.alerts->Array.length, 1)
    equal(run.failures, [])
  },
)

[westSigil, eastSigil]->Array.forEach(outer =>
  check(
    "zodiark-ex",
    `keeps the early center cast separate when only the outside ray from ${Driver.text(
        outer.id,
      )} is observed`,
    () => {
      let run = driver()
      run.log(
        369300.0,
        cast("67E4", ~source=outer, ~x=outer == westSigil ? 80.0 : 120.0, ~y=90.0, ()),
      )->ignore
      equal(run.tick(369500.0).alerts, [])
      run.log(374100.0, cast("67E4", ~source=middleSigil, ~x=100.0, ~y=90.0, ()))->ignore
      equal(run.tick(374300.0).alerts, [])
      equal(run.log(374900.0, Input.action("67E4", outer, None)).alerts, [])
      equal(run.log(377900.0, Input.action("67E4", middleSigil, None)).alerts, [])
      run.log(643000.0, cast("67E4", ~source=middleSigil, ~x=100.0, ~y=90.0, ()))->ignore
      partial(run.tick(643200.0).alerts, [{"messageKey": "laserSides"}])
      run.log(647700.0, cast("67E4", ~source=westSigil, ~x=80.0, ~y=90.0, ()))->ignore
      run.log(647720.0, cast("67E4", ~source=eastSigil, ~x=120.0, ~y=90.0, ()))->ignore
      equal(run.tick(647900.0).alerts, [])
      partial(
        run.log(648500.0, Input.action("67E4", middleSigil, None)).alerts,
        [{"messageKey": "laserMiddle"}],
      )
      equal(run.failures, [])
    },
  )
)

check("zodiark-ex", "advances Styx once per cast regardless of target rows", () => {
  let run = driver()
  let styx = cast("67F3", ())
  partial(run.log(100.0, styx).alerts, [{"messageKey": "styx", "values": {"count": 6}}])
  [0.0, 1.0, 1.0]->Array.forEachWithIndex((targetIndex, index) => {
    let row = Input.action(
      "67F3",
      boss,
      Some({actionSequence: "A1", targetIndex, targetCount: 2.0}),
    )
    equal(run.log(5100.0 +. Int.toFloat(index), row).alerts, [])
  })
  partial(run.log(20100.0, styx).alerts, [{"messageKey": "styx", "values": {"count": 7}}])
})
