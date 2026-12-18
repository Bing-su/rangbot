open FieldContentScenario
let log = HuntFixture.log
let boss: Input.actor = {id: "4000000A", name: "토크로네"}
let cast = (sequence, time, ability) => log(sequence, time, Input.cast(ability, boss, None, None))
let topLeft = (52.0, -826.0)
let topRight = (54.0, -826.0)
let bottomLeft = (52.0, -824.0)
let bottomRight = (54.0, -824.0)
let castTime = "2026-07-01T12:00:09.000+09:00"
let tempest = (sequence, ability, ~pose="0|0|0|0", ~targetId=boss.id, ()) =>
  log(
    sequence,
    9000.0,
    `20|${castTime}|${Driver.text(boss.id)}|${Driver.text(
        boss.name,
      )}|${ability}|Tempest|${Driver.text(targetId)}||7.00|${Driver.text(
        pose,
      )}|0123456789abcdef0123456789abcdef`,
  )
let tempestExtra = (sequence, time, source, id, ~timestamp=castTime, ()) =>
  log(
    sequence,
    time,
    `263|${Driver.text(timestamp)}|${source}|${id}|53|-825|0|${Driver.text(
        CompassGeometry.pi /. 2.0,
      )}|0123456789abcdef0123456789abcdef`,
  )
let spheres = (sequence, time, first, second, ~count=7.0, ()) => {
  Array.fromInitializer(~length=Int.fromFloat(count), ordinal => {
    let index = Int.toFloat(ordinal)

    let actor = hex(1073742080.0 +. sequence +. index)
    let (x, y) = mod(ordinal, 2) == 0 ? first : second
    log(
      sequence +. index,
      time +. index,
      `263 107:${Driver.text(actor)}:96F7:${Driver.text(x)}:${Driver.text(y)}:0:0`,
    )
  })
}
let rotatedOrbWave = () =>
  [cast(2.0, 100.0, "91DB")]
  ->Array.concat(spheres(3.0, 200.0, topLeft, bottomRight, ()))
  ->Array.concat(spheres(10.0, 1800.0, topLeft, topRight, ()))
  ->Array.concat([cast(17.0, 2000.0, "91C3")])
["994D", "0994D", "0000994E"]->Array.forEach(id =>
  check("ttokrrone", `keeps Ttokrrone as the root actor after sphere cast ${id}`, () => {
    let sphere: Input.actor = {id: "40000002", name: "모래 구체"}
    let {current} = runHunt(
      "dt-hunt-ttokrrone",
      [
        Replay.raw(cast(2.0, 100.0, "91DB")),
        Replay.raw(log(3.0, 200.0, Input.cast(id, sphere, None, None))),
      ],
    )
    equal(current.rootActorId, boss.id)
    equal(current.encounterReset, None)
  })
)

[
  (topLeft, topRight, "front", "Get Under + Front", "대상 아래로 + 앞"),
  (bottomLeft, bottomRight, "back", "Get Under + Back", "대상 아래로 + 뒤"),
  (topLeft, bottomRight, "back", "Get Under + Left + Back", "대상 아래로 + 왼쪽 + 뒤"),
  (topRight, bottomLeft, "back", "Get Under + Right + Back", "대상 아래로 + 오른쪽 + 뒤"),
]->Array.forEach(((first, second, end, en, ko)) =>
  checkAsync("ttokrrone", `combines the observed orb wave with Tempest for ${en}`, async () => {
    let {current, registration} = runHunt(
      "dt-hunt-ttokrrone",
      [cast(2.0, 100.0, "91DB")]
      ->Array.concat(spheres(3.0, 200.0, first, second, ()))
      ->Array.concat([cast(10.0, 1000.0, "91D4")]),
    )
    let alert = at(current.alerts, 0)
    partial(alert, {"durationMs": 7000.0, "dueMs": 1000.0, "values": {"range": "in", "end": end}})
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    let key = alert.messageKey
    let values = renderValues(alert)->Option.getOr(Dict.make())
    equal(translatedMessage(i18n, key, Some({language: "en", values})), Some(en))
    equal(translatedMessage(i18n, key, Some({language: "ko", values})), Some(ko))
  })
)

check(
  "ttokrrone",
  "uses an orb corner for Sandspout and skips the subsequent orb overlay after rotation",
  () => {
    let {current, frames} = runHunt(
      "dt-hunt-ttokrrone",
      rotatedOrbWave()->Array.concat([
        cast(18.0, 9000.0, "91D5"),
        cast(19.0, 18000.0, "91DB"),
        cast(20.0, 19000.0, "91D5"),
      ]),
    )
    partial(
      at(frames, 16).SessionFrame.alerts,
      [
        {
          "messageKey": "sandspoutCorner",
          "dueMs": 2000.0,
          "durationMs": 6000.0,
          "values": {"end": "back", "flank": "left"},
        },
      ],
    )
    partial(
      at(frames, 17).SessionFrame.alerts,
      [
        {
          "messageKey": "tempestFlank",
          "dueMs": 9000.0,
          "values": {"range": "in", "flank": "right"},
        },
      ],
    )
    partial(
      current.alerts,
      [
        {
          "messageKey": "tempestFlank",
          "dueMs": 19000.0,
          "values": {"range": "in", "flank": "right"},
        },
      ],
    )
  },
)

[("91D5", "right"), ("91D6", "left")]->Array.forEach(((id, flank)) =>
  check(
    "ttokrrone",
    `keeps the safe side of ${id} when joining without any sphere evidence`,
    () => {
      let {current} = runHunt("dt-hunt-ttokrrone", [Replay.raw(cast(2.0, 100.0, id))])
      partial(
        current.alerts,
        [{"messageKey": "tempestFlank", "dueMs": 100.0, "values": {"range": "in", "flank": flank}}],
      )
    },
  )
)

[
  (CompassGeometry.pi, "91D4", "tempestEnd", someObject({"range": "in", "end": "back"})),
  (0.0, "91D4", "tempestEnd", someObject({"range": "in", "end": "front"})),
  (
    CompassGeometry.pi /. 2.0,
    "91D5",
    "tempestCorner",
    someObject({"range": "in", "flank": "right", "end": "back"}),
  ),
  (
    -.CompassGeometry.pi /. 2.0,
    "91D5",
    "tempestCorner",
    someObject({"range": "out", "flank": "left", "end": "back"}),
  ),
]->Array.forEach(((heading, id, key, values)) =>
  check(
    "ttokrrone",
    `rotates the sphere safe area into the observed cast heading ${Driver.text(heading)} (${id})`,
    () => {
      let {current} = runHunt(
        "dt-hunt-ttokrrone",
        rotatedOrbWave()->Array.concat([
          tempest(18.0, id, ~pose=`53|-825|0|${Driver.text(heading)}`, ()),
        ]),
      )
      partial(
        current.alerts,
        [{"messageKey": key, "dueMs": 9000.0, "durationMs": 7000.0, "values": values}],
      )
    },
  )
)

["off-centre", "diagonal"]->Array.forEach(pose =>
  check("ttokrrone", `keeps the immediate Tempest fallback for an ${pose} cast`, () => {
    let coordinates = pose == "off-centre" ? "57|-825|0|1.5708" : "53|-825|0|0.7854"
    let {current} = runHunt(
      "dt-hunt-ttokrrone",
      rotatedOrbWave()->Array.concat([tempest(18.0, "91D5", ~pose=coordinates, ())]),
    )
    partial(
      current.alerts,
      [
        {
          "messageKey": "tempestFlank",
          "dueMs": 9000.0,
          "values": {"range": "in", "flank": "right"},
        },
      ],
    )
  })
)

checkAsync(
  "ttokrrone",
  "uses a same-cast extra already received at the Tempest deadline",
  async () => {
    let {current, frames, registration} = runHunt(
      "dt-hunt-ttokrrone",
      rotatedOrbWave()
      ->Array.map(Replay.raw)
      ->Array.concat([
        Replay.raw({
          "kind": "log",
          "sequence": 18.0,
          "elapsedMs": 8999.0,
          "line": `[12:00:09.000] 263 107:${Driver.text(
              boss.id->String.toLowerCase,
            )}:91D5:53:-825:0:1.571`,
        }),
        Replay.raw(tempest(19.0, "91D5", ())),
      ]),
    )
    equal(at(frames, 17).SessionFrame.alerts, [])
    partial(
      current.alerts,
      [
        {
          "messageKey": "tempestCorner",
          "dueMs": 9000.0,
          "values": {"range": "in", "flank": "right", "end": "back"},
        },
      ],
    )
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    let values = alertValues(current.alerts->Array.get(0))->Option.getOr({})
    equal(
      translatedMessage(i18n, "tempestCorner", Some({language: "en", values})),
      Some("Get Under + Right + Back"),
    )
    equal(
      translatedMessage(i18n, "tempestCorner", Some({language: "ko", values})),
      Some("대상 아래로 + 오른쪽 + 뒤"),
    )
  },
)

check("ttokrrone", "uses the observed Tempest heading after joining during the orb wave", () => {
  let {current} = runHunt(
    "dt-hunt-ttokrrone",
    spheres(2.0, 1800.0, topLeft, topRight, ())->Array.concat([
      tempest(9.0, "91D4", ~pose=`53|-825|0|${Driver.text(CompassGeometry.pi)}`, ()),
    ]),
  )
  partial(
    current.alerts,
    [{"messageKey": "tempestEnd", "dueMs": 9000.0, "values": {"range": "in", "end": "back"}}],
  )
})

[
  ("actor", "40000002", "91D5", castTime, boss.id),
  ("action", boss.id, "91D6", castTime, boss.id),
  ("timestamp", boss.id, "91D5", "2026-07-01T12:00:08.990+09:00", boss.id),
  ("target", boss.id, "91D5", castTime, "10000001"),
]->Array.forEach(((_field, source, id, time, target)) =>
  check("ttokrrone", `ignores the extra on a mismatched Tempest ${_field}`, () => {
    let {current} = runHunt(
      "dt-hunt-ttokrrone",
      rotatedOrbWave()->Array.concat([
        tempestExtra(18.0, 8999.0, source, id, ~timestamp=time, ()),
        tempest(19.0, "91D5", ~targetId=target, ()),
      ]),
    )
    partial(
      current.alerts,
      [
        {
          "messageKey": "tempestFlank",
          "dueMs": 9000.0,
          "values": {"range": "in", "flank": "right"},
        },
      ],
    )
  })
)

check("ttokrrone", "does not wait for an extra that arrives after the cast", () => {
  let {current, frames} = runHunt(
    "dt-hunt-ttokrrone",
    rotatedOrbWave()->Array.concat([
      tempest(18.0, "91D5", ()),
      tempestExtra(19.0, 9001.0, boss.id, "91D5", ()),
    ]),
  )
  partial(at(frames, 17).SessionFrame.alerts, [{"messageKey": "tempestFlank", "dueMs": 9000.0}])
  equal(current.alerts, [])
})

check("ttokrrone", "keeps the generic Sandspout advice for an incomplete orb wave", () => {
  let {current} = runHunt(
    "dt-hunt-ttokrrone",
    spheres(2.0, 100.0, topLeft, bottomRight, ~count=6.0, ())->Array.concat([
      cast(8.0, 200.0, "91C4"),
    ]),
  )
  partial(
    current.alerts,
    [
      {
        "messageKey": "sandspout",
        "dueMs": 200.0,
        "severity": "info",
        "values": {"away": "leftFlank"},
      },
    ],
  )
})

check("ttokrrone", "does not use the next orb pattern for an earlier incomplete wave", () => {
  let {current, frames} = runHunt(
    "dt-hunt-ttokrrone",
    [cast(2.0, 100.0, "91DB")]
    ->Array.concat(spheres(3.0, 200.0, topLeft, bottomRight, ~count=6.0, ()))
    ->Array.concat(spheres(9.0, 1800.0, bottomLeft, bottomRight, ()))
    ->Array.concat([cast(16.0, 2500.0, "91D4"), cast(17.0, 10000.0, "91D4")]),
  )
  partial(at(frames, 15).SessionFrame.alerts, [{"messageKey": "range.in", "dueMs": 2500.0}])
  partial(
    current.alerts,
    [{"messageKey": "tempestEnd", "dueMs": 10000.0, "values": {"range": "in", "end": "back"}}],
  )
})

[("994D", 2100.0), ("994E", 100.0)]->Array.forEach(((ability, dueMs)) =>
  check("ttokrrone", `keeps the Sandburst deadline for ${ability}`, () => {
    let sphere: Input.actor = {id: "40000002", name: "모래 구체"}
    let {frames} = runHunt(
      "dt-hunt-ttokrrone",
      [
        Replay.raw(log(2.0, 100.0, Input.cast(ability, sphere, None, None))),
        Replay.raw(Driver.wire(Input.tick(3.0, 2100.0))),
      ],
    )
    partial(
      frames->Array.flatMap(({alerts}) => alerts),
      [{"messageKey": "avoidSpheres", "dueMs": dueMs, "durationMs": 5000.0, "severity": "info"}],
    )
  })
)

check("ttokrrone", "keeps the new hunt's Sandburst when a defeated boss casts late", () => {
  let next = {...boss, id: "4000000B"}
  let sphere: Input.actor = {id: "40000002", name: "모래 구체"}
  let {current} = runHunt(
    "dt-hunt-ttokrrone",
    [
      Replay.raw(cast(2.0, 100.0, "91DB")),
      Replay.raw(log(3.0, 200.0, "Death 19:4000000A:토크로네:10FF0001:Player")),
      Replay.raw(log(4.0, 300.0, Input.cast("91DB", next, None, None))),
      Replay.raw(log(5.0, 400.0, Input.cast("994D", sphere, None, None))),
      Replay.raw(cast(6.0, 2400.0, "91DB")),
      Replay.raw(Driver.wire(Input.tick(7.0, 2400.0))),
    ],
  )
  equal(current.rootActorId, next.id)
  partial(current.alerts, [{"messageKey": "avoidSpheres", "dueMs": 2400.0}])
})
