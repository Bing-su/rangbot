open EncounterTimelineScenario
type portalCase = {portals: array<array<float>>, key: string, values: unknown}
let registration = registration("dt-trial-enuo")
let entry = registration
let boss: Input.actor = {id: "40000001", name: "Enuo"}
let shadow: Input.actor = {id: "40000010", name: "Looming Shadow"}
let uncast: Input.actor = {id: "40000011", name: "Uncast Shadow"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let driver = (~language="en", ()) => {
  let run = createDriver(entry, "enuo", Some(language), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "551")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": JobIds.jobIds.pld->Int.toFloat,
    }),
  )->ignore
  run
}
let effect = (flags, location) => {
  `257 101:800375A9:${flags}:${location}:00:0000`
}
let extra = (id, sourceId, x, y, ~heading=0.0, ()) => {
  `263 107:${sourceId}:${id}:${Driver.text(x)}:${Driver.text(y)}:0:${Driver.text(heading)}`
}
check(
  "enuo",
  "repeats the add clock, corrects it on the closing hit and advances at the beacon pulse",
  () => {
    let run = driver()
    run.log(100.0, "260 104:0:0:1:0")->ignore
    equal(
      timelineFrame(run.log(200.0, "260 104:0:1:0:1"))->Option.flatMap(frame =>
        frame.TimelineState.phaseId
      ),
      Some("fight/opening"),
    )
    equal(
      timelineFrame(run.tick(185400.0))->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("fight/add-lines"),
    )
    run.log(199900.0, Input.action("C326", uncast, None))->ignore
    equal(remaining(run, "/nothingness-1882"), Some(3000.0))
    equal(
      timelineFrame(run.log(220000.0, effect("00020001", "09")))->Option.flatMap(frame =>
        frame.TimelineState.phaseId
      ),
      Some("fight/add-lines"),
    )
    let beacon = run.log(221000.0, effect("00020001", "03"))
    equal(
      timelineFrame(beacon)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("fight/beacon"),
    )
    partial(beacon.alerts, [{"messageKey": "killBeacon", "dueMs": 221000.0}])
    equal(remaining(run, "/nothingness-3060"), Some(6400.0))
    equal(
      timelineFrame(run.tick(227400.0))->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("fight/beacon-lines"),
    )
  },
)

[true, false]->Array.forEach(portal =>
  check("enuo", `advances to Lightless World from the portal route: ${Driver.text(portal)}`, () => {
    let run = driver(~language="ko", ())
    run.log(10000.0, effect("00020001", "03"))->ignore
    let koBoss: Input.actor = {...boss, name: "에누오"}
    if portal {
      run.log(20000.0, effect("02000100", "03"))->ignore
    }
    let cast = run.log(70000.0, Input.cast("C327", koBoss, None, None))
    equal(
      timelineFrame(cast)->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("fight/second-opening"),
    )
    partial(cast.alerts, [{"messageKey": "global.bigAoe", "durationMs": 8300.0}])
    equal(remaining(run, "/lightless-world-castbar-4996"), Some(5000.0))
    equal(
      timelineFrame(run.tick(150700.0))->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("fight/second-repeat"),
    )
  })
)

check("enuo", "keeps early map pulses outside the source's phase-switch windows", () => {
  let run = driver()
  run.log(100.0, "260 104:0:0:1:0")->ignore
  run.log(200.0, "260 104:0:1:0:1")->ignore
  equal(
    timelineFrame(run.log(10000.0, effect("02000100", "03")))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("fight/opening"),
  )
  equal(
    timelineFrame(run.log(90000.0, effect("00020001", "04")))->Option.flatMap(frame =>
      frame.TimelineState.phaseId
    ),
    Some("fight/opening"),
  )
})

check(
  "enuo",
  "keeps the second-phase clock through the mid-cycle Almagest and realigns at the end",
  () => {
    let run = driver()
    run.log(1000.0, Input.cast("C327", boss, None, None))->ignore
    run.tick(81700.0)->ignore
    run.log(229700.0, Input.action("C308", boss, None))->ignore
    equal(run.upcoming()->Array.some(row => row.id == "fight/second-repeat/middle-7345"), true)
    run.log(290400.0, Input.action("C308", boss, None))->ignore
    equal(remaining(run, "/middle-5787"), Some(3400.0))
  },
)

check(
  "enuo",
  "uses the impact for timeline recovery and waits for the nameplate to announce adds",
  () => {
    let run = driver()
    let impact = Input.action("C33D", shadow, None)->String.replaceRegExp(/^21\|/, "22|")
    equal(
      timelineFrame(run.log(1000.0, impact))->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("fight/opening"),
    )
    equal(run.tick(2000.0).alerts, [])
    equal(run.log(2500.0, Input.nameToggle(shadow, "00")).alerts, [])
    equal(run.log(2700.0, Input.nameToggle(uncast, "01")).alerts, [])
    partial(
      run.log(3000.0, Input.nameToggle(shadow, "01")).alerts,
      [{"messageKey": "killAdds", "speechKey": "killAdds", "severity": "info", "dueMs": 3000.0}],
    )
    equal(run.log(3100.0, Input.nameToggle(shadow, "01")).alerts, [])
    run.log(4000.0, wipe)->ignore
    partial(
      run.log(5000.0, Input.nameToggle(shadow, "01")).alerts,
      [{"messageKey": "killAdds", "dueMs": 5000.0}],
    )
  },
)

check("enuo", "announces adds on the Korean nameplate signal after a mid-fight join", () => {
  let run = driver(~language="ko", ())
  let spawn = run.log(900.0, Input.nameToggle({...shadow, name: "공허한 큰 그림자"}, "01"))
  partial(spawn.alerts, [{"messageKey": "killAdds", "dueMs": 900.0}])
})

(
  [
    {portals: [[100.0, 90.0]], key: "awayFromPortal", values: someObject({"direction": "N"})},
    {
      portals: [[100.0, 100.0], [100.0, 90.0]],
      key: "awayFromPortalAndOut",
      values: someObject({"direction": "N"}),
    },
    {
      portals: [[100.0, 90.0], [100.0, 110.0]],
      key: "maxMeleeBetween",
      values: someObject({"first": "E", "second": "W"}),
    },
    {
      portals: [[100.0, 90.0], [110.0, 110.0]],
      key: "maxMeleeAt",
      values: someObject({"direction": "WSW"}),
    },
    {
      portals: [[110.0, 110.0], [100.0, 90.0]],
      key: "maxMeleeAt",
      values: someObject({"direction": "WSW"}),
    },
  ]: array<portalCase>
)->Array.forEach(({portals, key, values}) =>
  check("enuo", `collects ${Driver.text(portals)} through the original half-second window`, () => {
    let run = driver()
    portals->Array.forEachWithIndex(
      (point, ordinal) => {
        let index = Int.toFloat(ordinal)
        let x = point->Array.get(0)->Option.getOr(100.0)
        let y = point->Array.get(1)->Option.getOr(100.0)
        run.log(
          100.0 +. index *. 300.0,
          extra("C30D", "4000001" ++ Driver.text(index), x, y, ()),
        )->ignore
      },
    )
    equal(run.tick(599.0).alerts, [])
    partial(
      run.tick(600.0).alerts,
      [{"messageKey": key, "dueMs": 600.0, "values": values, "durationMs": 6000.0}],
    )
    equal(run.tick(900.0).alerts, [])
  })
)

checkAsync(
  "enuo",
  "rotates from the observed cone heading and preserves the bilingual endpoints",
  async () => {
    let run = driver()
    run.log(100.0, extra("C321", boss.id, 100.0, 100.0, ~heading=Math.Constants.pi, ()))->ignore
    run.log(200.0, Input.cast("C320", boss, None, None))->ignore
    equal(run.tick(299.0).alerts, [])
    let alert = at(run.tick(300.0).alerts, 0)
    partial(alert, {"messageKey": "gazePath", "durationMs": 11300.0, "dueMs": 300.0})
    let (en, ko) = await Promise.all2((
      ContentRuntime.createI18n("en", entry.catalogs),
      ContentRuntime.createI18n("ko", entry.catalogs),
    ))
    equal(
      translatedMessage(en, "gazePath", Some({values: ?renderValues(alert)})),
      Some("NE Counter-Clockwise => W"),
    )
    equal(
      translatedMessage(ko, "gazePath", Some({values: ?renderValues(alert)})),
      Some("북동 반시계방향 => 서"),
    )
  },
)

check("enuo", "requires two distinct flare targets and keeps the first cast's deadline", () => {
  let run = driver()
  run.log(100.0, Input.cast("C32E", boss, Some(player), None))->ignore
  run.log(120.0, Input.cast("C32E", boss, Some(player), None))->ignore
  equal(run.tick(200.0).alerts, [])
  run.log(300.0, Input.cast("C32E", boss, Some(player), None))->ignore
  run.log(350.0, Input.cast("C32E", boss, Some(other), None))->ignore
  equal(run.tick(399.0).alerts, [])
  partial(
    run.tick(400.0).alerts,
    [{"messageKey": "tankFlareOnYou", "dueMs": 400.0, "durationMs": 6000.0}],
  )
})

["", "00"]->Array.forEach(padding =>
  check(
    "enuo",
    `gets the stack player from data0 and the party roster (prefix "${padding}")`,
    () => {
      let run = driver()
      run.next(
        Driver.wire({
          "kind": "overlayEvent",
          "elapsedMs": 1.0,
          "payload": Driver.json({
            "type": "PartyChanged",
            "party": [
              {
                "id": `${padding}${Driver.text(other.id)}`,
                "name": "Party Member",
                "worldId": 0.0,
                "job": JobIds.jobIds.whm->Int.toFloat,
                "level": 100.0,
                "flags": 1.0,
                "inParty": true,
                "contentId": 0.0,
                "objectId": 268435458.0,
                "territoryType": 1361.0,
                "partyType": "Party",
              },
            ],
            "partyInfo": {
              "allianceFlags": 0.0,
              "currentPartyFlags": 0.0,
              "memberCount": 1.0,
              "partyId": 0.0,
              "partyId_2": 0.0,
              "partyLeaderIndex": 0.0,
            },
          }),
        }),
      )->ignore
      let prefix = "TargetIcon 1B:40000001:Enuo:0000:0000:02CF:"
      partial(
        run.log(100.0, prefix ++ `${padding}${Driver.text(other.id)}:0000:0000`).alerts,
        [
          {
            "messageKey": "global.stackOnPlayer",
            "values": {"player": "Party Member"},
            "durationMs": 7700.0,
          },
        ],
      )
      partial(
        run.log(200.0, Driver.text(prefix ++ Driver.text(player.id)) ++ ":0000:0000").alerts,
        [{"messageKey": "global.stackOnYou"}],
      )
      equal(run.log(300.0, prefix ++ "40000001:0000:0000").alerts, [])
    },
  )
)

check("enuo", "Deep Freeze needs two distinct players at the first deadline", () => {
  let run = driver()
  let flare = target => Input.cast("C32E", boss, Some(target), None)
  let partner: Input.actor = {id: "10000002", name: "Partner"}
  run.log(100.0, flare(player))->ignore
  run.log(110.0, flare(boss))->ignore
  equal(run.tick(200.0).alerts, [])
  run.log(1000.0, flare(player))->ignore
  run.log(1010.0, flare(partner))->ignore
  run.log(1020.0, flare({id: "10000003", name: "Third"}))->ignore
  partial(run.tick(1100.0).alerts, [{"messageKey": "tankFlareOnYou"}])
  run.log(2000.0, flare(partner))->ignore
  run.log(2010.0, flare(partner))->ignore
  run.log(2099.0, flare(player))->ignore
  partial(run.tick(2100.0).alerts, [{"messageKey": "tankFlareOnYou"}])
})

check("enuo", "Deep Freeze resolves identity at delivery and forgets an unknown assignment", () => {
  let run = createDriver(entry, "enuo", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "551")))->ignore
  let flare = id => Input.cast("C32E", boss, Some({id, name: "Target"}), None)
  run.log(100.0, flare(player.id))->ignore
  run.log(110.0, flare("10000002"))->ignore
  equal(run.tick(200.0).alerts, [])
  run.log(300.0, flare("10000002"))->ignore
  run.log(310.0, flare("10000003"))->ignore
  run.log(350.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  partial(run.tick(400.0).alerts, [{"messageKey": "awayFromFlares"}])
})

check("enuo", "does not count a heading correction at the same portal twice", () => {
  let run = driver()
  run.log(100.0, extra("C30D", "40000010", 100.0, 90.0, ()))->ignore
  run.log(200.0, extra("C30D", "40000010", 100.0, 90.0, ~heading=Math.Constants.pi, ()))->ignore
  partial(run.tick(600.0).alerts, [{"messageKey": "awayFromPortal", "values": {"direction": "N"}}])
})

[("0194", 13800.0), ("0195", 13300.0)]->Array.forEach(((id, durationMs)) =>
  check("enuo", `uses the personal chase deadline for tether ${id}`, () => {
    let run = driver()
    let tether = (target: Input.actor) =>
      `Tether 23:40000001:Enuo:${target.id}:${target.name}:0000:0000:${id}:0:0:0`
    equal(run.log(100.0, tether(other)).alerts, [])
    partial(
      run.log(200.0, tether(player)).alerts,
      [{"messageKey": "chasingPuddle", "durationMs": durationMs, "countdownMs": durationMs}],
    )
  })
)
