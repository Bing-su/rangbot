open EncounterTimelineScenario
let entry = registration("dt-alliance-cloud-of-darkness-chaotic")
let registration = entry
let boss: Input.actor = {id: "40000001", name: "Cloud of Darkness"}
let player: Input.actor = {id: "10000001", name: "Player"}
let wipe = "Director 21:80034E6C:4000000F:B5D:00:00:00"
let driver = (~logLanguage="en", ~job=24.0, ()) => {
  let run = createDriver(registration, "cloud-of-darkness-chaotic", Some(logLanguage), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4D9")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": job,
    }),
  )->ignore
  run
}
let startFight = (run: Driver.driver) => {
  run.log(100.0, "260 104:0:0:1:0")->ignore
  timelineFrame(run.log(200.0, "260 104:0:1:0:1"))->Option.getOrThrow
}
check(
  "cloud-of-darkness-chaotic",
  "projects all three paths while the first diamond is unresolved",
  () => {
    let frame = startFight(driver())

    equal(frame.TimelineState.phaseId, Some("diamond-one/opening"))
    let {alternatives} = TimelineRuntime.project(frame, {horizonMs: 90000.0, maxRows: 30.0})
    equal(alternatives->Array.length, 3)
    let impacts = alternatives->Array.flatMap(({rows}) => rows->Array.map(({eventId}) => eventId))
    equal(impacts->Array.includes("diamond-one/opening/pattern/death/vortex-3060"), true)
    equal(impacts->Array.includes("diamond-one/opening/pattern/aero/aero-iv-4060"), true)
  },
)

["diamond-one", "diamond-two"]->Array.forEach(diamond =>
  check(
    "cloud-of-darkness-chaotic",
    `forecasts four common beams before the ${diamond} selector`,
    () => {
      let run = driver()
      let first = diamond == "diamond-one"
      if first {
        startFight(run)->ignore
      } else {
        run.log(200.0, Input.action("9E07", boss, None))->ignore
      }
      let castAt = first ? 71400.0 : 48600.0
      let beams = () => run.upcoming()->Array.filter(({id}) => id->String.includes("razing-volley"))
      run.tick(castAt -. 1000.0)->ignore
      equal(beams()->Array.map(({remainingMs}) => remainingMs), [2800.0, 4800.0, 6800.0, 8800.0])
      run.log(castAt, Input.cast("9E58", boss, None, None))->ignore
      equal(
        beams()
        ->Array.slice(~start=0, ~end=4)
        ->Array.map(({id}) => id->String.split("/")->Array.at(-2)),
        ["flare", "flare", "flare", "flare"],
      )
    },
  )
)

[
  (
    "en",
    "Cloud of Darkness",
    "9E58",
    "flare",
    71200.0,
    105500.0,
    "diamond-one/opening/pattern/flare",
    [],
  ),
  (
    "ko",
    "어둠의 구름",
    "9E43",
    "death",
    76200.0,
    100700.0,
    "diamond-one/death-aero",
    [6000.0],
  ),
  (
    "en",
    "Cloud of Darkness",
    "9E4C",
    "aero",
    76200.0,
    100700.0,
    "diamond-one/death-aero",
    [6000.0],
  ),
]->Array.forEach(((
  language,
  name,
  ability,
  branch,
  at,
  untilTiles,
  afterSixSeconds,
  impactTimes,
)) =>
  check(
    "cloud-of-darkness-chaotic",
    `selects the first diamond from ${language} logs for ${name} ${ability}`,
    () => {
      let run = driver(~logLanguage=language, ())
      let actor: Input.actor = {...boss, name}
      startFight(run)->ignore
      let firstCast = at +. 200.0
      let selected = run.log(firstCast, Input.cast(ability, actor, None, None))
      let impacts =
        run.upcoming()->Array.filter(
          ({id}) => id->String.endsWith("vortex-3060") || id->String.endsWith("aero-iv-4060"),
        )
      equal(impacts->Array.map(({remainingMs}) => remainingMs), impactTimes)
      let beforeJump =
        timelineFrame(run.tick(firstCast +. 5999.0))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        )
      let afterJump =
        timelineFrame(run.tick(firstCast +. 6000.0))->Option.flatMap(
          frame => frame.TimelineState.phaseId,
        )
      equal(
        [
          timelineFrame(selected)->Option.flatMap(frame => frame.TimelineState.phaseId),
          beforeJump,
          afterJump,
        ],
        [
          "diamond-one/opening/pattern/" ++ branch,
          "diamond-one/opening/pattern/" ++ branch,
          afterSixSeconds,
        ],
      )
      let tiles = run.tick(firstCast +. untilTiles)
      equal(
        timelineFrame(tiles)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("tiles/arena"),
      )
      equal(remaining(run, "/flood-of-darkness-6069"), Some(6900.0))
    },
  )
)

[
  ("9E58", "flare", 48400.0, 104000.0, None, "diamond-two/opening/pattern/flare"),
  ("9E43", "death", 53400.0, 99000.0, Some("9E44"), "diamond-two/death-aero"),
  ("9E4C", "aero", 53400.0, 99000.0, Some("9E4A"), "diamond-two/death-aero"),
]->Array.forEach(((ability, branch, offset, enrageOffset, hit, afterHit)) =>
  check(
    "cloud-of-darkness-chaotic",
    `recovers at the second diamond and exits the ${ability} ${branch} route`,
    () => {
      let run = driver()
      let secondOpening = 100000.0
      let flood = run.log(secondOpening, Input.action("9E07", boss, None))
      equal(
        timelineFrame(flood)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("diamond-two/opening"),
      )
      let secondCast = secondOpening +. offset
      let selected = run.log(secondCast, Input.cast(ability, boss, None, None))
      equal(
        timelineFrame(selected)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("diamond-two/opening/pattern/" ++ branch),
      )
      let followup = switch hit {
      | None => run.tick(secondCast +. 5500.0)
      | Some(id) => run.log(secondCast +. 5500.0, Input.action(id, boss, None))
      }
      equal(
        timelineFrame(followup)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some(afterHit),
      )
      let enrage = run.log(secondCast +. enrageOffset, Input.cast("9E55", boss, None, None))
      equal(
        timelineFrame(enrage)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("enrage/finish"),
      )
      equal(remaining(run, "/deluge-of-darkness-enrage-16120"), Some(12000.0))
    },
  )
)

check(
  "cloud-of-darkness-chaotic",
  "continues into the second diamond at the source time when the Flood hit is missed",
  () => {
    let run = driver()
    run.log(1000.0, Input.cast("9E3E", boss, None, None))->ignore
    equal(
      timelineFrame(run.tick(336199.0))->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("tiles/arena"),
    )
    equal(
      timelineFrame(run.tick(336200.0))->Option.flatMap(frame => frame.TimelineState.phaseId),
      Some("diamond-two/opening"),
    )
  },
)

[false, true]->Array.forEach(started =>
  check(
    "cloud-of-darkness-chaotic",
    `recovers on Looming Chaos when the pull was observed ${Driver.text(started)}`,
    () => {
      let run = driver()
      if started {
        startFight(run)->ignore
      }
      let recovered = run.log(501000.0, Input.action("A2CB", boss, None))
      equal(
        timelineFrame(recovered)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("tiles/arena"),
      )
      equal(remaining(run, "/the-third-art-of-darkness-8644"), Some(56200.0))
      run.log(504000.0, Input.action("A2CB", boss, None))->ignore
      equal(remaining(run, "/the-third-art-of-darkness-8644"), Some(53200.0))
      run.log(505000.0, wipe)->ignore
      equal(run.upcoming(), [])
    },
  )
)

check(
  "cloud-of-darkness-chaotic",
  "uses the direction stored for each hand effect at its original expiry lead",
  () => {
    let run = driver()
    run.log(100.0, Input.cast("9E39", boss, None, None))->ignore
    run.log(200.0, Input.gain("1055", boss, player, Some("00"), Some(12.0)))->ignore
    run.log(300.0, Input.cast("9E3A", boss, None, None))->ignore
    run.log(400.0, Input.gain("1055", boss, player, Some("00"), Some(12.0)))->ignore
    equal(run.tick(5199.0).alerts, [])
    partial(
      run.tick(5200.0).alerts,
      [{"messageKey": "embrace.back", "durationMs": 7000.0, "severity": "info", "dueMs": 5200.0}],
    )
    partial(
      run.tick(5400.0).alerts,
      [{"messageKey": "embrace.front", "durationMs": 7000.0, "severity": "info", "dueMs": 5400.0}],
    )
  },
)

check(
  "cloud-of-darkness-chaotic",
  "uses local party membership for Doom and does not conflate alliance IDs",
  () => {
    let run = driver()
    let member: Input.actor = {id: "10000002", name: "Member"}
    let alliance: Input.actor = {id: "10000003", name: "Alliance"}
    run.next(
      Driver.wire({
        "kind": "overlayEvent",
        "elapsedMs": 1.0,
        "payload": Driver.json({
          "type": "PartyChanged",
          "party": [(member, true, "Party"), (alliance, false, "AllianceA")]->Array.map(((
            actor,
            inParty,
            partyType,
          )) =>
            {
              "id": actor.id,
              "name": actor.name,
              "worldId": 0.0,
              "job": 24.0,
              "level": 100.0,
              "flags": 1.0,
              "inParty": inParty,
              "contentId": 0.0,
              "objectId": Float.parseInt(actor.id, ~radix=16),
              "territoryType": 1241.0,
              "partyType": partyType,
            }
          ),
          "partyInfo": {
            "allianceFlags": 1.0,
            "currentPartyFlags": 0.0,
            "memberCount": 1.0,
            "partyId": 0.0,
            "partyId_2": 0.0,
            "partyLeaderIndex": 0.0,
          },
        }),
      }),
    )->ignore
    equal(run.log(100.0, Input.gain("D24", boss, alliance, None, None)).alerts, [])
    partial(
      run.log(200.0, Input.gain("D24", boss, member, None, None)).alerts,
      [{"messageKey": "cleanseDoom", "dueMs": 200.0}],
    )
    equal(run.log(300.0, Input.gain("D24", boss, player, None, None)).alerts, [])
  },
)

type tileSetup = {
  run: Driver.driver,
  cloud: Input.actor,
  west: Input.actor,
  east: Input.actor,
  cast: (Input.actor, float) => string,
  mark: (Input.actor, string) => string,
  replyWest: unit => SessionFrame.t,
}
let tileDriver = (~run=driver(~logLanguage="ko", ()), ()): tileSetup => {
  let cloud: Input.actor = {...boss, name: "어둠의 구름"}
  let west: Input.actor = {id: "40000002", name: "어둠에서 나타난 자"}
  let east: Input.actor = {id: "40000003", name: west.name}
  let cast = (actor: Input.actor, x) =>
    Input.cast("9E20", actor, None, None)->String.replace(
      ":1.50:0:0:0:0",
      Driver.text(":8.00:" ++ Driver.text(x)) ++ ":100:0:0",
    )
  let mark = (actor: Input.actor, id) =>
    `TargetIcon 1B:${actor.id}:${actor.name}:0000:A9B9:${id}:0000:0000:0000`
  run.log(100.0, Input.gain("1052", cloud, player, None, None))->ignore
  let request = run.request(Some(run.log(200.0, Input.action("9E08", cloud, None))))
  partial(request, {"actorIds": [player.id]})
  let replyWest = () =>
    run.reply(
      220.0,
      request,
      PositionQuery.Positions({
        positions: [{actorId: player.id, sampledAtMs: 210.0, x: 90.0, y: 100.0}],
      }),
    )
  {run, cloud, west, east, cast, mark, replyWest}
}
check(
  "cloud-of-darkness-chaotic",
  "reads ordered marks for the casting Shadow and retains both warning times",
  () => {
    let {run, west, east, cast, mark, replyWest} = tileDriver()
    replyWest()->ignore
    run.log(300.0, cast(west, 90.0))->ignore
    run.log(350.0, cast(east, 110.0))->ignore
    run.log(400.0, mark(east, "00F0"))->ignore
    run.log(500.0, mark(west, "00EF"))->ignore
    partial(
      [run.tick(2299.0).alerts, run.tick(2300.0).alerts, run.tick(2350.0).alerts],
      [[], [{"messageKey": "thirdArtStart", "dueMs": 2300.0, "values": {"first": "right"}}], []],
    )
    run.log(3000.0, mark(west, "00F1"))->ignore
    run.log(5000.0, mark(west, "00F2"))->ignore
    equal(run.tick(7799.0).alerts, [])
    let order = EncounterScenario.at(run.tick(7800.0).alerts, 0)
    partial(
      order,
      {
        "messageKey": "thirdArtOrder",
        "dueMs": 7800.0,
        "values": {"first": "right", "second": "stacks", "third": "protean"},
      },
    )
  },
)

check(
  "cloud-of-darkness-chaotic",
  "requires explicit party membership for a non-self Doom target",
  () => {
    let run = driver()
    let other: Input.actor = {id: "10000002", name: "Alliance"}
    run.log(10.0, "PartyList 0B:2:10000001:10000002")->ignore
    equal(run.log(100.0, Input.gain("D24", boss, other, None, None)).alerts, [])
    partial(
      run.log(200.0, Input.gain("D24", boss, player, None, None)).alerts,
      [{"messageKey": "cleanseDoom", "dueMs": 200.0}],
    )
  },
)

[
  ("en", "Right => Stacks => Protean"),
  ("ko", "오른쪽 => 쉐어 => 8방향 산개"),
]->Array.forEach(((language, expected)) =>
  checkAsync("cloud-of-darkness-chaotic", `translates the sequence into ${language}`, async () => {
    let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
    equal(
      translatedMessage(
        i18n,
        "thirdArtOrder",
        Some({
          values: dict{
            "first": ContentRuntime.Text("right"),
            "second": Text("stacks"),
            "third": Text("protean"),
          },
        }),
      ),
      Some(expected),
    )
  })
)

check(
  "cloud-of-darkness-chaotic",
  "invalidates the old side when Looming Chaos moves players",
  () => {
    let {run, cloud, west, cast, replyWest} = tileDriver()
    replyWest()->ignore
    run.log(8100.0, Input.cast("A2CB", cloud, None, None))->ignore
    equal(run.log(8200.0, cast(west, 90.0)).positionRequests, [])
    equal(run.tick(10200.0).alerts, [])
  },
)

check(
  "cloud-of-darkness-chaotic",
  "waits for a new side observation when the player actor ID is reused",
  () => {
    let {run, cloud, west, cast, mark, replyWest} = tileDriver()
    replyWest()->ignore
    let addPlayer = `261 105:Add:${Driver.text(player.id)}`
    run.log(1250.0, addPlayer)->ignore
    let oldRequest = run.request(Some(run.log(1300.0, Input.action("9E08", cloud, None))))
    run.log(1315.0, `261 105:Remove:${Driver.text(player.id)}`)->ignore
    run.log(1317.0, addPlayer)->ignore
    run.reply(
      1320.0,
      oldRequest,
      PositionQuery.Positions({
        positions: [{actorId: player.id, sampledAtMs: 1310.0, x: 90.0, y: 100.0}],
      }),
    )->ignore
    run.log(1400.0, cast(west, 90.0))->ignore
    run.log(1500.0, mark(west, "00EF"))->ignore
    equal(run.tick(3400.0).alerts, [])
    let newRequest = run.request(Some(run.log(3500.0, Input.action("9E08", cloud, None))))
    run.reply(
      3520.0,
      newRequest,
      PositionQuery.Positions({
        positions: [{actorId: player.id, sampledAtMs: 3510.0, x: 90.0, y: 100.0}],
      }),
    )->ignore
    run.log(3600.0, cast(west, 90.0))->ignore
    partial(
      run.tick(5600.0).alerts,
      [{"messageKey": "thirdArtStart", "dueMs": 5600.0, "values": {"first": "right"}}],
    )
    equal(run.failures, [])
  },
)

check(
  "cloud-of-darkness-chaotic",
  "accepts a position reply when the same player gains their first job observation",
  () => {
    let run = createDriver(registration, "cloud-without-initial-job", Some("ko"), None)
    run.next(Driver.wire(Input.zone(1.0, 0.0, "4D9")))->ignore
    run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
    let {west, cast, mark, replyWest} = tileDriver(~run, ())
    run.next(
      Driver.wire({
        "kind": "playerSnapshot",
        "elapsedMs": 205.0,
        "playerId": player.id,
        "job": 24.0,
      }),
    )->ignore
    replyWest()->ignore
    run.log(300.0, cast(west, 90.0))->ignore
    run.log(400.0, mark(west, "00EF"))->ignore
    equal(run.tick(2299.0).alerts, [])
    partial(
      run.tick(2300.0).alerts,
      [{"messageKey": "thirdArtStart", "dueMs": 2300.0, "values": {"first": "right"}}],
    )
  },
)

["before", "after"]->Array.forEach(replacement =>
  check(
    "cloud-of-darkness-chaotic",
    `drops old side guidance when the player is replaced ${replacement} the cast`,
    () => {
      let {run, west, cast, mark, replyWest} = tileDriver()
      let replacePlayer = atMs => {
        run.log(atMs, `261 105:Remove:${Driver.text(player.id)}`)->ignore
        run.log(atMs +. 1.0, `261 105:Add:${Driver.text(player.id)}`)->ignore
      }
      replyWest()->ignore
      if replacement == "before" {
        replacePlayer(250.0)->ignore
      }
      run.log(300.0, cast(west, 90.0))->ignore
      run.log(400.0, mark(west, "00EF"))->ignore
      if replacement == "after" {
        replacePlayer(450.0)->ignore
      }
      equal([run.tick(2300.0).alerts, run.tick(7800.0).alerts], [[], []])
    },
  )
)

[("9E13", "rotateClockwise"), ("9E15", "rotateCounterclockwise")]->Array.forEach(((
  ability,
  messageKey,
)) =>
  check(
    "cloud-of-darkness-chaotic",
    `warns immediately for Active-pivot Particle Beam ${ability}`,
    () => {
      let run = driver()
      partial(
        run.log(100.0, Input.cast(ability, boss, None, None)).alerts,
        [{"messageKey": messageKey, "dueMs": 100.0, "severity": "info"}],
      )
    },
  )
)

check("cloud-of-darkness-chaotic", "accepts a new side sampled exactly at Looming Chaos", () => {
  let {run, cloud, west, cast, mark, replyWest} = tileDriver()
  replyWest()->ignore
  run.log(8100.0, Input.cast("A2CB", cloud, None, None))->ignore
  run.log(8100.0, `271 10F:${player.id}:0:00:00:90:100:0`)->ignore
  run.log(8200.0, Input.action("9E08", cloud, None))->ignore
  run.log(8300.0, cast(west, 90.0))->ignore
  run.log(8400.0, mark(west, "00EF"))->ignore
  partial(run.tick(10300.0).alerts, [{"messageKey": "thirdArtStart", "values": {"first": "right"}}])
})

check("cloud-of-darkness-chaotic", "only an admitted Blade spends the last boss follow-up", () => {
  let run = driver()
  let cast = id => Input.cast(id, boss, None, None)
  run.log(100.0, cast("9E53"))->ignore
  run.log(200.0, cast("9E54"))->ignore
  partial(
    run.log(300.0, cast("9DFD")).alerts,
    [
      {
        "messageKey": "bladeCombo",
        "dueMs": 300.0,
        "durationMs": 7000.0,
        "values": {"direction": "left", "followup": "aero"},
      },
    ],
  )
  run.log(500.0, cast("9E53"))->ignore
  equal(run.log(2299.0, cast("9DFB")).alerts, [])
  partial(
    run.log(2300.0, cast("9DFF")).alerts,
    [{"messageKey": "bladeCombo", "values": {"direction": "out", "followup": "death"}}],
  )
  run.log(2400.0, Input.cast("9E54", {id: "40000002", name: "Other"}, None, None))->ignore
  partial(run.log(4300.0, cast("9DFB")).alerts, [{"messageKey": "blade.right"}])
  run.log(4400.0, cast("9E54"))->ignore
  run.log(4500.0, wipe)->ignore
  partial(run.log(4600.0, cast("9DFD")).alerts, [{"messageKey": "blade.left"}])
})
