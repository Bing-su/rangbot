open EndwalkerDungeonScenario
@module("$project/tests/fixtures/cactbot/lapis_manalis.txt?raw")
external upstream: string = "default"
@module("$project/src/content/encounters/06-ew/dungeons/lapis-manalis/timeline.kdl?raw")
external timeline: string = "default"
let entry = registration("ew-dungeon-lapis-manalis")
let registration = entry
let document = readDocument(timeline)
let fresh = createTimeline(document)
let upcoming = frame => TimelineRuntime.project(frame, {horizonMs: 20000.0, maxRows: 25.0}).rows
type sourceSchedule = {step: string, start: float, end: float, omit?: array<float>}
let schedules: array<sourceSchedule> = [
  {step: "albion/opening", start: 0.0, end: 90200.0},
  {step: "albion/rotation", start: 90200.0, end: 1000000.0, omit: [90200.0, 175800.0]},
  {step: "galatea-magna/opening", start: 1000000.0, end: 1174300.0},
  {step: "galatea-magna/rotation", start: 1174300.0, end: 2000000.0, omit: [1174300.0, 1256000.0]},
  {step: "cagnazzo/opening", start: 2000000.0, end: 2500000.0},
  {step: "cagnazzo/surge", start: 2500000.0, end: 2574300.0},
  {
    step: "cagnazzo/rotation",
    start: 2574300.0,
    end: Float.Constants.positiveInfinity,
    omit: [2574300.0, 2686600.0],
  },
]
schedules->Array.forEach(({end, start: origin, step, ?omit}) =>
  check("lapis-manalis", `preserves the source schedule for ${step}`, () => {
    let parsed = TimelineSourceParity.parse({path: "lapis_manalis.txt", source: upstream})
    equal(parsed.diagnostics, [])
    let rows =
      parsed.rows->Array.filter(
        row =>
          row.kind == "event" &&
          row.atMs >= origin &&
          row.atMs < end &&
          row.signal->Option.map(signal => signal.TimelineSourceParity.kind) !=
            Some("SystemLogMessage") &&
          row.signal->Option.map(signal => signal.TimelineSourceParity.kind) != Some("GameLog"),
      )
    let phase = document.phases->Array.find(({id}) => id == step)
    if phase == None {
      JsError.throwWithMessage("Missing Lapis Manalis step " ++ Driver.text(step))
    }
    let rows =
      rows->Array.map(
        row =>
          omit->Option.mapOr(false, values => values->Array.includes(row.atMs))
            ? {...row, signal: None}
            : row,
      )
    scheduleMatches(rows, phase, origin)->ignore
  })
)

type rotation = {
  boss: string,
  arena: string,
  actor: string,
  ability: string,
  earlier?: float,
  first: float,
  repeat: float,
  nextId: string,
  tailId: string,
  delay: float,
}
let rotations: array<rotation> = [
  {
    boss: "albion",
    arena: "10B2",
    actor: "Albion",
    ability: "7A84",
    first: 90200.0,
    repeat: 175800.0,
    nextId: "call-of-the-mountain-1033",
    tailId: "call-of-the-mountain-1889",
    delay: 13100.0,
  },
  {
    boss: "galatea-magna",
    arena: "10B3",
    actor: "Galatea Magna",
    ability: "7A9A",
    earlier: 103100.0,
    first: 174300.0,
    repeat: 256000.0,
    nextId: "soul-nebula-11823",
    tailId: "soul-nebula-12640",
    delay: 8000.0,
  },
  {
    boss: "cagnazzo",
    arena: "10B4",
    actor: "Cagnazzo",
    ability: "7FB4",
    earlier: 60900.0,
    first: 274300.0,
    repeat: 386600.0,
    nextId: "hydraulic-ram-25762",
    tailId: "hydraulic-ram-26885",
    delay: 1900.0,
  },
]
let rotationPredecessor = (opening, boss) => {
  boss == "cagnazzo"
    ? TimelineReplay.advance(
        opening,
        213000.0,
        Some("Ability"),
        Some(dict{"id": "79A1", "source": "Cagnazzo"}),
      )
    : opening
}
rotations->Array.forEach(item =>
  check("lapis-manalis", `replays ${item.boss}'s guarded opening transition`, () => {
    let {boss, arena, actor, ability, first, ?earlier, nextId, delay} = item
    let opening = TimelineReplay.advance(
      fresh,
      0.0,
      Some("SystemLogMessage"),
      Some(dict{"id": "7DC", "param1": arena}),
    )
    let fields = dict{"id": ability, "source": actor}
    equal(
      TimelineReplay.advance(fresh, first, Some("Ability"), Some(fields)).TimelineState.running,
      false,
    )
    equal(
      TimelineReplay.advance(
        opening,
        earlier->Option.getOr(1000.0),
        Some("Ability"),
        Some(fields),
      ).TimelineState.phaseId,
      Some(`${boss}/opening`),
    )
    let predecessor = rotationPredecessor(opening, boss)
    equal(
      TimelineReplay.advance(
        predecessor,
        first -. 2501.0,
        Some("Ability"),
        Some(fields),
      ).TimelineState.phaseId,
      Some(predecessor.TimelineState.phaseId),
    )
    equal(
      TimelineReplay.advance(predecessor, first -. 1.0, None, None).TimelineState.phaseId,
      Some(predecessor.TimelineState.phaseId),
    )
    let projected = {"eventId": `${boss}/rotation/${nextId}`, "remainingMs": delay}
    contains(
      upcoming(TimelineReplay.advance(predecessor, first -. 2500.0, Some("Ability"), Some(fields))),
      someObject(projected),
    )
    let rotation = TimelineReplay.advance(predecessor, first, None, None)
    equal(rotation.TimelineState.phaseId, Some(`${boss}/rotation`))
    contains(
      upcoming(TimelineReplay.advance(rotation, first +. 2499.0, Some("Ability"), Some(fields))),
      someObject(projected),
    )
    equal(
      upcoming(TimelineReplay.advance(rotation, first +. 2500.0, Some("Ability"), Some(fields))),
      upcoming(TimelineReplay.advance(rotation, first +. 2500.0, None, None)),
    )
  })
)

rotations->Array.forEach(item =>
  check("lapis-manalis", `replays ${item.boss}'s repeat under observed or omitted effects`, () => {
    let {boss, arena, actor, ability, first, repeat, nextId, tailId, delay} = item
    let opening = TimelineReplay.advance(
      fresh,
      0.0,
      Some("SystemLogMessage"),
      Some(dict{"id": "7DC", "param1": arena}),
    )
    let rotation = TimelineReplay.advance(rotationPredecessor(opening, boss), first, None, None)
    let fields = dict{"id": ability, "source": actor}
    [repeat -. 30000.0, repeat, repeat +. 29999.0]->Array.forEach(
      at => {
        contains(
          upcoming(TimelineReplay.advance(rotation, at, Some("Ability"), Some(fields))),
          someObject({"eventId": `${boss}/rotation/${nextId}`, "remainingMs": delay}),
        )
      },
    )
    [repeat -. 30001.0, repeat +. 30000.0]->Array.forEach(
      at => {
        equal(
          TimelineReplay.advance(rotation, at, Some("Ability"), Some(fields)).scopes->Array.map(
            ({id}) => id,
          ),
          rotation.scopes->Array.map(({id}) => id),
        )
      },
    )
    let tail = {"eventId": `${boss}/rotation/${tailId}`, "remainingMs": delay -. 100.0}
    contains(
      upcoming(TimelineReplay.advance(rotation, repeat +. 100.0, None, None)),
      someObject(tail),
    )
    contains(
      upcoming(
        TimelineReplay.advance(
          rotation,
          repeat +. 100.0,
          Some("Ability"),
          Some(dict{"id": ability, "source": "Other"}),
        ),
      ),
      someObject(tail),
    )
  })
)

rotations->Array.forEach(item =>
  check("lapis-manalis", `reanchors ${item.boss} on a new seal from either prior step`, () => {
    let {boss, arena, first, repeat} = item
    let arenaSeal = dict{"id": "7DC", "param1": arena}
    let opening = TimelineReplay.advance(fresh, 0.0, Some("SystemLogMessage"), Some(arenaSeal))
    let rotation = TimelineReplay.advance(rotationPredecessor(opening, boss), first, None, None)
    [opening, rotation]->Array.forEach(
      frame => {
        let retryAt = frame == opening ? 10000.0 : repeat +. 2000.0
        let retry = TimelineReplay.advance(
          frame,
          retryAt,
          Some("SystemLogMessage"),
          Some(arenaSeal),
        )
        equal(retry.TimelineState.phaseId, Some(`${boss}/opening`))
        different(retry.scopes->Array.map(({id}) => id), frame.scopes->Array.map(({id}) => id))
      },
    )
  })
)

let player: Input.actor = {id: "10000001", name: "Player"}
let ally: Input.actor = {id: "10000002", name: "Ally"}
let albion: Input.actor = {id: "40000001", name: "Albion"}
let galatea: Input.actor = {id: "40000002", name: "Galatea Magna"}
let cagnazzo: Input.actor = {id: "40000003", name: "Cagnazzo"}
let environment: Input.actor = {id: "E0000000", name: ""}
let cagnazzoSeal = "SystemLogMessage 29:80000001:7DC:0:10B4:F"
let galateaSeal = "SystemLogMessage 29:80000001:7DC:0:10B3:F"
let start = (~logLanguage="en", ~job=JobIds.jobIds.whm->Int.toFloat, ()) => {
  let run = createDriver(registration, "lapis", Some(logLanguage), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "449")))->ignore
  run.next(
    Driver.wire({"kind": "playerSnapshot", "elapsedMs": 1.0, "playerId": player.id, "job": job}),
  )->ignore
  run.log(10.0, "260 104:0:0:0:0")->ignore
  run.log(20.0, "260 104:0:1:0:1")->ignore
  run
}
[
  ("en", "ChatLog 00:0044:Cagnazzo:No more games!"),
  ("ko", "ChatLog 00:0044:카냐초:내 진짜 실력을…… 받아라!!"),
]->Array.forEach(((locale, line)) =>
  check(
    "lapis-manalis",
    `anchors the ${locale} Tsunami lead to observed dialogue after a variable add phase`,
    () => {
      let run = start(~logLanguage=locale, ())
      run.log(100.0, cagnazzoSeal)->ignore
      run.tick(150000.0)->ignore
      equal(run.upcoming(), [])
      equal(observedPhase(run.log(211000.0, line)), Some("cagnazzo/surge"))
      contains(
        run.upcoming(),
        someObject({"id": "cagnazzo/surge/tsunami-25130", "remainingMs": 13000.0}),
      )
      equal(run.tick(218999.0).alerts, [])
      partial(
        run.tick(219000.0).alerts,
        [
          {
            "messageKey": "global.bigAoe",
            "speechKey": "global.bigAoe",
            "severity": "info",
            "dueMs": 219000.0,
          },
        ],
      )
      equal(run.failures, [])
    },
  )
)

check("lapis-manalis", "retains the add-phase boundary when the phase signals are absent", () => {
  let run = start()
  run.log(100.0, cagnazzoSeal)->ignore
  run.log(102600.0, Input.action("799C", cagnazzo, None))->ignore
  run.log(180000.0, "ChatLog 00:0839:Cagnazzo:No more games!")->ignore
  run.log(200000.0, "ChatLog 00:0044:Cagnazzo:No more games?")->ignore
  partial(
    run.log(460000.0, Input.cast("7986", cagnazzo, None, None)).alerts,
    [{"messageKey": "global.aoe"}],
  )
  run.log(470000.0, Input.action("7FB4", cagnazzo, None))->ignore
  equal(observedPhase(run.session), Some("cagnazzo/opening"))
  equal(run.upcoming(), [])
  equal(run.alerts->Array.map(({messageKey}) => messageKey), ["global.aoe"])
})

["no seal", "cagnazzo seal", "stale galatea"]->Array.forEach(setup =>
  check(
    "lapis-manalis",
    `resumes from the later Tsunami target row with ${setup} and no dialogue`,
    () => {
      let run = start()
      if setup == "cagnazzo seal" {
        run.log(100.0, cagnazzoSeal)->ignore
      }
      if setup == "stale galatea" {
        run.log(100.0, galateaSeal)->ignore
      }
      let effect = Input.action(
        "79A1",
        cagnazzo,
        Some({actionSequence: "1234", targetIndex: 1.0, targetCount: 4.0}),
      )
      let result = run.log(200000.0, effect)
      equal(observedPhase(result), Some("cagnazzo/surge"))
      equal(result.alerts, [])
      contains(
        run.upcoming(),
        someObject({"id": "cagnazzo/surge/targetable-25169", "remainingMs": 3900.0}),
      )
      run.log(
        201000.0,
        Input.action(
          "79A1",
          cagnazzo,
          Some({actionSequence: "1234", targetIndex: 2.0, targetCount: 4.0}),
        ),
      )->ignore
      contains(
        run.upcoming(),
        someObject({"id": "cagnazzo/surge/targetable-25169", "remainingMs": 2900.0}),
      )
      equal(run.failures, [])
    },
  )
)

[true, false]->Array.forEach(firstPresent =>
  check(
    "lapis-manalis",
    `warns once for Tenebrism with first target present=${Driver.text(firstPresent)}`,
    () => {
      let run = start()
      if firstPresent {
        run.log(1000.0, Input.action("7A96", galatea, None))->ignore
      }
      let laterHit = () => Input.action("7A96", galatea, Some({targetIndex: 2.0, targetCount: 4.0}))
      let row = laterHit()
      run.log(1001.0, row)->ignore
      run.log(1002.0, row)->ignore
      partial(
        run.alerts,
        [{"messageKey": "getTowers", "severity": "alert", "dueMs": firstPresent ? 1000.0 : 1001.0}],
      )
      equal(run.log(77799.0, row).alerts, [])
      partial(run.log(77800.0, laterHit()).alerts, [{"messageKey": "getTowers"}])
    },
  )
)

check(
  "lapis-manalis",
  "only announces the observed stampede lane and preserves cast direction and target",
  () => {
    let run = start()
    equal(run.log(1000.0, "257 101:800375A9:00020001:20:F3:0000").alerts, [])
    partial(
      run.log(1200.0, "257 101:800375A9:00020001:22:F3:0000").alerts,
      [
        {
          "messageKey": "stampede",
          "severity": "info",
          "durationMs": 8000.0,
          "values": {"side": "west", "row": "middleNorth"},
        },
      ],
    )
    partial(
      run.log(1300.0, "257 101:800375A9:00020001:27:F3:0000").alerts,
      [{"messageKey": "stampede", "values": {"side": "east", "row": "middleSouth"}}],
    )
    partial(
      run.log(2000.0, Input.cast("802D", albion, None, None)).alerts,
      [{"messageKey": "global.goLeft"}],
    )
    partial(
      run.log(3000.0, Input.cast("802E", albion, None, None)).alerts,
      [{"messageKey": "global.goRight"}],
    )
    equal(run.log(4000.0, Input.cast("7A83", albion, Some(ally), None)).alerts, [])
    partial(
      run.log(5000.0, Input.cast("7A83", albion, Some(player), None)).alerts,
      [{"messageKey": "global.spread"}],
    )
  },
)

checkAsync(
  "lapis-manalis",
  "renders directional alternatives and stampede lanes in both languages",
  async () => {
    let locale = await ContentRuntime.createI18n("en", registration.catalogs)
    equal(
      translatedTimeline(locale, "Left Slam/Right Slam", Some({language: "en"})),
      Some("Left/Right Slam"),
    )
    equal(
      translatedTimeline(locale, "Waxing Cycle/Waning Cycle", Some({language: "ko"})),
      Some("연속 회전베기/회전 연속베기"),
    )
    let values = dict{
      "side": ContentRuntime.Text("west"),
      "row": ContentRuntime.Text("middleNorth"),
    }
    equal(
      translatedMessage(locale, "stampede", Some({values, language: "en"})),
      Some("Stampede from West (Middle-North Row)"),
    )
    equal(
      translatedMessage(locale, "stampede", Some({values, language: "ko"})),
      Some("서쪽에서 돌진 (중앙-북쪽 줄)"),
    )
  },
)

check(
  "lapis-manalis",
  "keeps cleanse capability and receipt-relative gaze and tide timings",
  () => {
    let run = start()
    partial(
      run.log(1000.0, Input.gain("D24", galatea, ally, None, None)).alerts,
      [{"messageKey": "global.esunaPlayer", "severity": "alert", "values": {"player": "Ally"}}],
    )
    let tank = start(~logLanguage="en", ~job=JobIds.jobIds.pld->Int.toFloat, ())
    equal(tank.log(1000.0, Input.gain("D24", galatea, ally, None, None)).alerts, [])
    run.log(2000.0, Input.gain("DB7", galatea, ally, Some("00"), Some(15.0)))->ignore
    run.log(2001.0, Input.gain("DB7", galatea, player, Some("00"), Some(15.0)))->ignore
    run.log(3000.0, Input.gain("D01", environment, ally, Some("00"), Some(15.0)))->ignore
    run.log(3001.0, Input.gain("D01", environment, player, Some("00"), Some(15.0)))->ignore
    run.log(3002.0, Input.gain("D00", environment, ally, Some("00"), Some(15.0)))->ignore
    equal(run.tick(13000.0).alerts, [])
    partial(run.tick(13001.0).alerts, [{"messageKey": "global.spread", "dueMs": 13001.0}])
    partial(
      run.tick(13002.0).alerts,
      [{"messageKey": "global.stackOnPlayer", "dueMs": 13002.0, "values": {"player": "Ally"}}],
    )
    equal(run.tick(13999.0).alerts, [])
    partial(run.tick(14000.0).alerts, [{"messageKey": "global.lookAway", "dueMs": 14000.0}])
    equal(run.tick(14001.0).alerts, [])
  },
)

check("lapis-manalis", "warns five seconds before the knockback cast completes", () => {
  let run = start()
  let cast = Input.cast("7992", cagnazzo, None, None)->String.replace(":1.50:", ":8.00:")
  equal(run.log(1000.0, cast).alerts, [])
  equal(run.tick(3999.0).alerts, [])
  partial(run.tick(4000.0).alerts, [{"messageKey": "global.knockback", "dueMs": 4000.0}])
  equal(run.log(5000.0, Input.cast("7993", cagnazzo, None, None)).alerts, [])
})

[
  ("combat exit", "260 104:0:0:0:0"),
  ("wipe", "SystemLogMessage 29:80000001:7DE:0:10B3:F"),
  ("fresh seal after missed wipe and exit", galateaSeal),
]->Array.forEach(((_name, line)) =>
  check("lapis-manalis", `cancels pending gaze and tide advice on ${_name}`, () => {
    let run = start()
    run.log(100.0, galateaSeal)->ignore
    run.log(2000.0, Input.gain("DB7", galatea, ally, Some("00"), Some(15.0)))->ignore
    run.log(2001.0, Input.gain("D01", environment, player, Some("00"), Some(15.0)))->ignore
    run.log(9000.0, line)->ignore
    equal(run.tick(16000.0).alerts, [])
    equal(run.failures, [])
  })
)

check("lapis-manalis", "reschedules a refreshed spread and skips a removed ally stack", () => {
  let run = start()
  let spread = Input.gain("D01", environment, player, Some("00"), Some(15.0))
  run.log(1000.0, spread)->ignore
  run.log(2000.0, Input.gain("D00", environment, ally, Some("00"), Some(15.0)))->ignore
  run.log(3000.0, spread)->ignore
  run.log(4000.0, "StatusRemove 1E:D00:Effect:0.00:E0000000::10000002:Ally:00:50000:50000")->ignore
  equal(run.tick(12000.0).alerts, [])
  partial(run.tick(13000.0).alerts, [{"messageKey": "global.spread", "dueMs": 13000.0}])
  equal(run.failures, [])
})
