open EncounterTimelineScenario
let boss: Input.actor = {id: "40000001", name: "Hippokampos"}
let hippo: PositionQueryFields.sample = {
  actorId: "40000002",
  bnpcId: 13721.0,
  x: 100.0,
  y: 100.0,
  sampledAtMs: 0.0,
}
let entry = registration("ew-raid-p2n")
let registration = entry
let enter = () => {
  let driver = createDriver(registration, "p2n", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3EC", "elapsedMs": 0.0}))->ignore
  driver.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  driver
}
[
  ("67F8", CompassGeometry.pi, "corners.N", "North Corners", "북쪽 모서리"),
  ("67F8", CompassGeometry.pi /. 2.0, "corners.E", "East Corners", "동쪽 모서리"),
  ("67F8", 0.0, "corners.S", "South Corners", "남쪽 모서리"),
  ("67F8", -.CompassGeometry.pi /. 2.0, "corners.W", "West Corners", "서쪽 모서리"),
  ("67F7", CompassGeometry.pi, "direction.W", "West", "서쪽"),
  ("67F9", CompassGeometry.pi, "direction.E", "East", "동쪽"),
]->Array.forEach(((id, heading, key, en, ko)) =>
  checkAsync(
    "p2n",
    `uses a fresh body heading for Cataract ${id} at ${Driver.text(heading)}`,
    async () => {
      let driver = enter()
      driver.log(100.0, Input.cast(id, boss, None, None))->ignore
      equal(driver.tick(1099.0).positionRequests, [])
      let request = driver.request(Some(driver.tick(1100.0)))
      partial(request, {"bnpcId": 13721.0, "notBeforeMs": 1100.0, "required": ["heading"]})
      let frame = driver.reply(
        1120.0,
        request,
        PositionQuery.Positions({positions: [{...hippo, heading, sampledAtMs: 1100.0}]}),
      )
      partial(frame.alerts, [{"messageKey": key, "speechKey": key, "dueMs": 1120.0}])
      let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
      equal(translatedMessage(i18n, key, Some({language: "en"})), Some(en))
      equal(translatedMessage(i18n, key, Some({language: "ko"})), Some(ko))
    },
  )
)

check("p2n", "keeps quiet if Cataract's current boss cannot be uniquely identified", () => {
  let driver = enter()
  driver.log(100.0, Input.cast("67F7", boss, None, None))->ignore
  let request = driver.request(Some(driver.tick(1100.0)))
  let sample = {...hippo, heading: 0.0, sampledAtMs: 1100.0}
  let frame = driver.reply(
    1120.0,
    request,
    PositionQuery.Positions({positions: [sample, {...sample, actorId: "40000003"}]}),
  )
  equal(frame.alerts, [])
  contains(frame.ruleTrace, someObject({"stage": "resolve", "reason": "insufficientEvidence"}))
})

[("99", ["direction.E"]), ("101", ["direction.W"]), ("", [])]->Array.forEach(((x, expected)) =>
  check("p2n", `uses Dissociation's cast position ${x}`, () => {
    let driver = enter()
    let cast = `20|2026-11-27T00:00:00.0000000+00:00|40000001|Hippokampos|6806|Dissociation|E0000000||5.000|${x}|100|0|0|0123456789abcdef`
    equal(driver.log(100.0, cast).alerts->Array.map(({messageKey}) => messageKey), expected)
  })
)

check("p2n", "calls Predatory Sight three seconds after the cast and never after a wipe", () => {
  let driver = enter()
  driver.log(100.0, Input.cast("680A", boss, None, None))->ignore
  equal(driver.tick(3099.0).alerts, [])
  partial(driver.tick(3100.0).alerts, [{"messageKey": "global.doritoStack", "dueMs": 3100.0}])
  driver.log(4000.0, Input.cast("680A", boss, None, None))->ignore
  driver.log(5000.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
  equal(driver.tick(7000.0).alerts, [])
})

let coherenceStack = (actionSequence, targetIndex) => {
  Input.action(
    "6D14",
    boss,
    Some({
      actionSequence,
      target: {id: "10000002", name: "Other Player"},
      targetIndex,
      targetCount: 2.0,
    }),
  )
}
check(
  "p2n",
  "consumes a personal flare once across the target lines of its Coherence stack",
  () => {
    let driver = enter()
    partial(
      driver.log(100.0, "TargetIcon 1B:10000001:Player:0000:0000:0057:0000:0000:0000").alerts,
      [{"messageKey": "flareOnYou"}],
    )
    equal(driver.log(200.0, coherenceStack("A1", 0.0)).alerts, [])
    equal(driver.log(201.0, coherenceStack("A1", 1.0)).alerts, [])
    partial(
      driver.log(300.0, coherenceStack("A2", 0.0)).alerts,
      [{"messageKey": "lineStackOn", "values": {"player": "Other Player"}}],
    )
  },
)

check("p2n", "a missing primary row consumes the flare but never names a secondary target", () => {
  let driver = enter()
  driver.log(100.0, "TargetIcon 1B:10000001:Player:0000:0000:0057:0000:0000:0000")->ignore
  equal(driver.log(200.0, coherenceStack("A1", 1.0)).alerts, [])
  equal(driver.log(300.0, coherenceStack("A2", 1.0)).alerts, [])
  equal(driver.log(310.0, coherenceStack("A1", 0.0)).alerts, [])
  partial(driver.log(320.0, coherenceStack("A2", 0.0)).alerts, [{"messageKey": "lineStackOn"}])
  equal(driver.log(330.0, coherenceStack("A2", 0.0)).alerts, [])
})

check("p2n", "a lost primary row does not carry the flare to the next stack", () => {
  let driver = enter()
  driver.log(100.0, "TargetIcon 1B:10000001:Player:0000:0000:0057:0000:0000:0000")->ignore
  equal(driver.log(200.0, coherenceStack("A1", 1.0)).alerts, [])
  partial(driver.log(300.0, coherenceStack("A2", 0.0)).alerts, [{"messageKey": "lineStackOn"}])
})
