open EncounterTimelineScenario
let boss: Input.actor = {id: "40000001", name: "Hephaistos"}
let suneater: Input.actor = {id: "40000002", name: "Suneater"}
type torch = {actorId: string, x: float, y: float}
let torches: array<torch> = [
  {actorId: "40000002", x: 85.0, y: 85.0},
  {actorId: "40000003", x: 95.0, y: 95.0},
  {actorId: "40000004", x: 105.0, y: 105.0},
]
let entry = registration("ew-raid-p8n")
let registration = entry
let enter = () => {
  let driver = createDriver(registration, "p8n", None, None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "43F", "elapsedMs": 0.0}))->ignore
  driver
}
let ventAdd = id => {
  `AddCombatant 03:${id}:Suneater:00:90:0000:0::11404:1:100:100:0:0:0:0:0:0:0:0`
}
let removeActor = (id, name) => {
  `RemoveCombatant 04:${id}:${name}:00:90:0000:0::0:0:1:1:0:0:0:0:100:100:0:0`
}
check("p8n", "reuses the live pair on the next Vent wave and drops references on removal", () => {
  let driver = enter()
  driver.log(100.0, ventAdd("40000002"))->ignore
  driver.log(200.0, ventAdd("40000003"))->ignore
  let frame = driver.log(300.0, Input.cast("78F5", suneater, None, None))
  let request = driver.request(Some(frame))
  partial(request, {"actorIds": ["40000002", "40000003"], "notBeforeMs": 300.0})
  partial(
    driver.reply(
      320.0,
      request,
      PositionQuery.Positions({
        positions: [
          {actorId: "40000002", x: 115.0, y: 85.0, sampledAtMs: 310.0},
          {actorId: "40000003", x: 85.0, y: 85.0, sampledAtMs: 310.0},
        ],
      }),
    ).alerts,
    [{"messageKey": "direction.S", "dueMs": 320.0}],
  )
  driver.log(4000.0, Input.action("78F6", suneater, None))->ignore
  let nextWave = driver.log(4500.0, Input.cast("78F5", suneater, None, None))
  partial(driver.request(Some(nextWave)), {"actorIds": ["40000002", "40000003"]})
  driver.log(5000.0, removeActor("40000002", suneater.name))->ignore
  driver.log(5100.0, removeActor("40000003", suneater.name))->ignore
  driver.log(5200.0, ventAdd("40000004"))->ignore
  let incomplete = driver.log(5500.0, Input.cast("78F5", {...suneater, id: "40000004"}, None, None))
  equal(incomplete.positionRequests, [])
  equal(incomplete.alerts, [])
})

check("p8n", "cancels an in-flight Vent lookup on the final hit reported as an area effect", () => {
  let driver = enter()
  let secondVent = "40000003"
  driver.log(100.0, ventAdd(suneater.id))->ignore
  driver.log(200.0, ventAdd(secondVent))->ignore
  let request = driver.request(Some(driver.log(300.0, Input.cast("78F5", suneater, None, None))))
  driver.log(
    311.0,
    Input.action("78F6", suneater, Some({targetIndex: 1.0, targetCount: 2.0})),
  )->ignore
  equal(
    driver.reply(
      320.0,
      request,
      PositionQuery.Positions({
        positions: [
          {actorId: suneater.id, x: 115.0, y: 85.0, sampledAtMs: 310.0},
          {actorId: secondVent, x: 85.0, y: 85.0, sampledAtMs: 310.0},
        ],
      }),
    ).alerts,
    [],
  )
  equal(driver.session.logRuleTasks, [])
})

[false, true]->Array.forEach(reuse =>
  check("p8n", `discards a vent reply after removal, with reuse=${Driver.text(reuse)}`, () => {
    let driver = enter()
    let secondVent = "40000003"
    driver.log(100.0, ventAdd(suneater.id))->ignore
    driver.log(200.0, ventAdd(secondVent))->ignore
    let request = driver.request(Some(driver.log(300.0, Input.cast("78F5", suneater, None, None))))
    driver.log(311.0, removeActor(secondVent, suneater.name))->ignore
    if reuse {
      driver.log(315.0, ventAdd(secondVent))->ignore
    }
    equal(
      driver.reply(
        320.0,
        request,
        PositionQuery.Positions({
          positions: [
            {actorId: suneater.id, x: 115.0, y: 85.0, sampledAtMs: 310.0},
            {actorId: secondVent, x: 85.0, y: 85.0, sampledAtMs: 310.0},
          ],
        }),
      ).alerts,
      [],
    )
  })
)

checkAsync("p8n", "waits for the torch batch and localizes the two open lanes", async () => {
  let driver = enter()
  driver.log(100.0, Input.cast("78F7", boss, None, None))->ignore
  torches->Array.forEachWithIndex((torch, ordinal) => {
    let index = Int.toFloat(ordinal)
    let actorId = torch.actorId
    driver.log(
      1000.0 +. index *. 50.0,
      Input.cast("78F8", {...boss, id: actorId}, None, None),
    )->ignore
  })
  equal(driver.tick(1499.0).positionRequests, [])
  let request = driver.request(Some(driver.tick(1500.0)))
  partial(request, {"actorIds": ["40000002", "40000003", "40000004"], "notBeforeMs": 100.0})
  let {alerts} = driver.reply(
    1520.0,
    request,
    PositionQuery.Positions({
      positions: torches->Array.map(({actorId, x, y}): PositionQueryFields.sample => {
        actorId,
        x,
        y,
        sampledAtMs: 1499.0,
      }),
    }),
  )
  let values = dict{
    "first": ContentRuntime.Text("outsideEast"),
    "second": ContentRuntime.Text("outsideSouth"),
  }
  partial(
    alerts,
    [{"messageKey": "torchPair", "speechKey": "torchPair", "dueMs": 1520.0, "values": values}],
  )
  let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
  equal(
    translatedMessage(i18n, "torchPair", Some({language: "en", values})),
    Some("Outside East / Outside South"),
  )
  equal(
    translatedMessage(i18n, "torchPair", Some({language: "ko", values})),
    Some("동쪽 바깥 / 남쪽 바깥"),
  )
})

type torchQuery = {
  driver: Driver.driver,
  request: Driver.request,
  originalSamples: PositionQuery.reply,
}
let startTorchQuery = (): torchQuery => {
  let driver = enter()
  torches->Array.forEach(({actorId}) => {
    driver.log(1000.0, Input.cast("78F8", {...boss, id: actorId}, None, None))->ignore
  })
  let request = driver.request(Some(driver.tick(1500.0)))
  let originalSamples = PositionQuery.Positions({
    positions: torches->Array.map(({actorId, x, y}): PositionQueryFields.sample => {
      actorId,
      x,
      y,
      sampledAtMs: 1505.0,
    }),
  })
  {driver, request, originalSamples}
}
check("p8n", "retries the larger Torch Flame batch within the original deadline", () => {
  let {driver, request, originalSamples} = startTorchQuery()
  let lateTorch: torch = {actorId: "40000005", x: 115.0, y: 95.0}
  driver.log(1510.0, Input.cast("78F8", {...boss, id: lateTorch.actorId}, None, None))->ignore
  equal(driver.reply(1520.0, request, originalSamples).alerts, [])
  let currentRequest = driver.request(Some(driver.tick(1620.0)))
  partial(
    currentRequest,
    {"actorIds": ["40000002", "40000003", "40000004", "40000005"], "expiresAtMs": 2000.0},
  )
  let positions =
    torches
    ->Array.concat([lateTorch])
    ->Array.map(({actorId, x, y}): PositionQueryFields.sample => {
      actorId,
      x,
      y,
      sampledAtMs: 1630.0,
    })
  partial(
    driver.reply(1640.0, currentRequest, PositionQuery.Positions({positions: positions})).alerts,
    [{"messageKey": "lane.outsideSouth", "dueMs": 1640.0}],
  )
})

check("p8n", "discards the Torch Flame reply when a batch member is removed", () => {
  let {driver, request, originalSamples} = startTorchQuery()
  driver.log(1510.0, "261 105:Remove:40000004")->ignore
  equal(driver.reply(1520.0, request, originalSamples).alerts, [])
  equal(driver.tick(1620.0).positionRequests, [])
})

check("p8n", "cancels a pending Torch Flame position lookup when a new torch wave starts", () => {
  let driver = enter()
  driver.log(100.0, Input.cast("78F7", boss, None, None))->ignore
  driver.log(1000.0, Input.cast("78F8", boss, None, None))->ignore
  let request = driver.request(Some(driver.tick(1500.0)))
  driver.log(1510.0, Input.cast("71DE", boss, None, None))->ignore
  equal(
    driver.reply(
      1520.0,
      request,
      PositionQuery.Positions({
        positions: [{actorId: boss.id, x: 85.0, y: 85.0, sampledAtMs: 1500.0}],
      }),
    ).alerts,
    [],
  )
})
