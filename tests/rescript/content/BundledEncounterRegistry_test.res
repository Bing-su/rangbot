module Registry = EncounterRegistry
module Router = EncounterRouter
module Input = CombatInputFixture
module Chat = ChatRules
module Runtime = ContentRuntime
type sample = {code: string, matches: bool, text: string}
type bowFixture = {rule: ChatRuleCodecs.hostRule, samples: array<sample>}
type job = {id: int, name: string}
type jobs = {rows: array<job>}
@module("$project/tests/fixtures/summerford-bow.json") external bow: bowFixture = "default"
@module("#src/resources/ffxiv/game-data/jobs/global-en.json") external englishJobs: jobs = "default"
@module("#src/resources/ffxiv/game-data/jobs/kr-ko.json") external koreanJobs: jobs = "default"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@send external contains: (Vitest.matcher, 'value) => unit = "toContainEqual"
@module("vite-plus/test") @scope("expect")
external containing: 'value => unknown = "objectContaining"
@val @scope("Object") external assign: (dict<unit>, 'current, 'patch) => unknown = "assign"
external timeline: SessionTimelineCues.frame => TimelineState.frame = "%identity"
let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let merge = (current, patch) => assign(dict{}, current, patch)
let title = name => "bundled encounter registration " ++ name
let test = (name, run) => Vitest.verify(title(name), run)
let testAsync = (name, run) => Vitest.verifyAsync(title(name), run)
let registration = id => Registry.registry->Array.find(entry => entry.id == id)->Option.getOrThrow
let summerford = () => registration("summerford")
let route = (entry: Registry.registration): Router.route => {
  id: entry.id,
  zoneIds: entry.zoneIds,
  encounter: Replay.raw(entry.encounter),
}
let routes = () => Registry.registry->Array.map(route)
let selectedTimeline = (state: SessionFrame.t) =>
  state.structured->Option.map(state => timeline(state.frame))
let running = state => selectedTimeline(state)->Option.map(frame => frame.running)
let keys = alerts => alerts->Array.map((alert: SessionFrame.alert) => alert.messageKey)
let alertValues = alerts => alerts->Array.map((alert: SessionFrame.alert) => alert.values)
let keyValues = alerts =>
  alerts->Array.map((alert: SessionFrame.alert) => (alert.messageKey, alert.values))
let chat = text => "ChatLog 00:0038::" ++ text
let actLine = text => "[12:00:00.000] " ++ text
let zone = () => Input.zone(1.0, 0.0, "86")->Replay.raw
let ticks = (sequence, elapsedMs) => Input.tick(sequence, elapsedMs)->Replay.raw
let log = (sequence, elapsedMs, line) =>
  Replay.raw({"kind": "log", "elapsedMs": elapsedMs, "sequence": sequence, "line": line})
let logs = (lines, fromIndex, timing) =>
  lines->Array.mapWithIndex((line, index) =>
    log(Int.toFloat(index + fromIndex), timing(index), actLine(line))
  )
let live = (sourceId, input) => merge(input, {"sourceId": sourceId})
let liveLog = (sourceId, input) => merge(input, {"sourceId": sourceId, "imported": false})
let step = (state, input) => Router.router.step(state, input).state
let replay = (encounter, inputs) => Replay.run(encounter, Replay.raw(inputs), None)
let summerReplay = inputs => replay(Replay.raw(summerford().encounter), inputs)
let rules = () => Chat.fromEncounters([Replay.raw(summerford().encounter)])
let times = index => Int.toFloat(index)
let statFields = "5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:DEADBEEF"

[0, 5000, 60000]->Array.forEach(wait =>
  test(
    "starts Summerford on the first bow after " ++ Int.toString(wait) ++ " ms of idle input",
    () => {
      let sourceId = "first-bow"
      let initial = Router.create(routes(), sourceId, None)
      let entered = step(initial, live(sourceId, zone()))
      let idle = step(entered, live(sourceId, ticks(2.0, Int.toFloat(wait))))
      let state = step(
        idle,
        liveLog(
          sourceId,
          log(
            3.0,
            Int.toFloat(wait + 1),
            actLine(
              "ChatLog 00:001D::테스트 참가자가 나무인형에게 공손하게 인사합니다.",
            ),
          ),
        ),
      )
      equal(running(state.session), Some(true))
      let upcoming = Router.router.timeline(state, None).upcoming
      equal(
        upcoming->Array.some((row: RoutedTimeline.upcomingRow) => row.id == "centerGather"),
        true,
      )
    },
  )
)

[
  ("rangbot watch", "Striking Dummy"),
  ("여름여울 근접 감시", "나무인형"),
]->Array.forEach(((command, targetName)) =>
  test("watches the exact game-world name for " ++ command, () => {
    let sourceId = "summerford-watch"
    let {current} = Replay.runOrdered(
      Replay.raw(summerford().encounter),
      sourceId,
      [
        live(sourceId, zone()),
        liveLog(sourceId, log(2.0, 1.0, actLine(chat("rangbot start")))),
        liveLog(sourceId, log(3.0, 2.0, "[12:00:00.001] " ++ chat(command))),
        live(sourceId, ticks(4.0, 1002.0)),
      ],
      None,
    )
    Vitest.expect(rules())->contains({"code": "0038", "mode": "exact", "text": command})
    let request = at(current.session.positionRequests, 0)
    partial(request, {"targetName": targetName})
    let answer = (sequence, elapsedMs, sampledAtMs) =>
      Replay.raw({
        "kind": "positionQueryResult",
        "sourceId": sourceId,
        "elapsedMs": elapsedMs,
        "sequence": sequence,
        "requestId": request.requestId,
        "result": {"kind": "distance", "distance": 4.9, "sampledAtMs": sampledAtMs},
      })
    let {state} = InputAdapter.step(current, answer(5, 1003, 1002))
    partial(state.session.alerts, [{"messageKey": "dummyNearby"}])
    let expired = InputAdapter.step(current, live(sourceId, ticks(5.0, 10002.0))).state
    let late = InputAdapter.step(expired, answer(6, 10003, 10002)).state
    equal(expired.session.logRuleTasks, [])
    Vitest.expect(expired.session.alerts)->contains(
      containing({
        "messageKey": "dummyWatchExpired",
        "dueMs": 10002.0,
      }),
    )
    equal(late.session.alerts, [])
  })
)

test("rejects log text missing from either language catalog", () => {
  let source = `timeline 2 "Example" {
    start "GameLog" code="0038" {
        field "line" "@logText:start"
    }
}
`
  Vitest.expect(() =>
    TimelineTranslations.resolveTimelineTranslations(
      source,
      [ContentCatalog.read("[logText]\nstart=\"start\""), ContentCatalog.read("")],
    )
  )->throws("Missing timeline log text: start")
})

["rangbot hp", "여름여울 HP 확인"]->Array.forEach(command =>
  test("reports a live HP sample or missing evidence for " ++ command, () => {
    let sourceId = "summerford-hp"
    let inputs =
      [
        "Territory 01:86:Summerford",
        "ChangePrimaryPlayer 02:10000001:Player",
        chat("rangbot start"),
        chat(command),
      ]
      ->logs(1, times)
      ->Array.map(liveLog(sourceId, _))
    let {current} = Replay.runOrdered(Replay.raw(summerford().encounter), sourceId, inputs, None)
    let request = at(current.session.positionRequests, 0)
    let sample = {"actorId": "10000001", "sampledAtMs": 3, "x": 1, "y": 2}
    let answer = positions =>
      Replay.raw({
        "kind": "positionQueryResult",
        "sourceId": sourceId,
        "elapsedMs": 4,
        "sequence": 5,
        "requestId": request.requestId,
        "result": {"kind": "positions", "positions": positions},
      })
    let available = InputAdapter.step(
      current,
      answer([merge(sample, {"health": {"current": 0, "maximum": 100}})]),
    )
    let missing = InputAdapter.step(current, answer([sample]))
    partial(request, {"actorIds": ["10000001"]})
    partial(
      available.state.session.alerts,
      [
        {
          "messageKey": "playerHp",
          "values": {"current": 0, "maximum": 100},
        },
      ],
    )
    partial(missing.state.session.alerts, [{"messageKey": "playerHpUnavailable"}])
  })
)

testAsync(
  "resolves each role cue against current player evidence in either content language",
  async () => {
    let probe = chat("rangbot role")
    let commands = [
      chat("rangbot start"),
      probe,
      "PlayerStats 0C:21:" ++ statFields,
      probe,
      "PlayerStats 0C:24:" ++ statFields,
      chat("여름여울 역할"),
      "PlayerStats 0C:8:" ++ statFields,
      probe,
      "ChangePrimaryPlayer 02:E0000000:",
      chat("rangbot start"),
      probe,
    ]
    let {frames} = summerReplay(
      [zone()]->Array.concat(logs(commands, 2, index => Int.toFloat(index + 1))),
    )
    let observed = frames->Array.flatMap(frame => frame.alerts)->alertValues
    equal(
      observed,
      [
        Replay.raw({"job": "unknown", "role": "unknown"}),
        Replay.raw({"job": 21, "role": "tank"}),
        Replay.raw({"job": 24, "role": "healer"}),
        Replay.raw({"job": 8, "role": "unknown"}),
        Replay.raw({"job": "unknown", "role": "unknown"}),
      ],
    )
    let i18n = await Runtime.createI18n("en", summerford().catalogs)
    let rows = (roles, jobs) =>
      [(Runtime.Text("unknown"), at(roles, 0))]->Array.concat(
        jobs.rows->Array.filterMap(job =>
          job.name == "" ? None : Some((Runtime.Number(Int.toFloat(job.id)), job.name))
        ),
      )
    [
      ("en", "Job: ", " · Role: ", ["Unknown", "Tank", "Healer", "DPS"], englishJobs),
      (
        "ko",
        "직업 ",
        " · 역할 ",
        ["알 수 없음", "방어", "회복", "공격"],
        koreanJobs,
      ),
    ]->Array.forEach(((language, jobLabel, separator, labels, jobs)) =>
      ["unknown", "tank", "healer", "dps"]->Array.forEachWithIndex(
        (role, index) =>
          rows(labels, jobs)->Array.forEach(
            ((id, name)) => {
              let translation = Runtime.translate(
                i18n,
                "playerRole",
                Some({
                  language,
                  values: dict{"job": id, "role": Runtime.Text(role)},
                }),
              )
              partial(translation, {"text": jobLabel ++ name ++ separator ++ at(labels, index)})
            },
          ),
      )
    )
  },
)

test("does not expose a later PlayerStats observation to a crossed cue deadline", () => {
  let encounter = {
    "zoneId": "86",
    "timeline": `timeline 2 "Sparse" {
    start "GameLog" code="0038" {
        field "line" "start"
    }
    event "check" 1 name="Check"
}
`,
    "timelineTriggers": [
      {
        "entryId": "check",
        "beforeMs": 0.0,
        "messageKey": "check",
        "resolve": (view: WorldState.queries) => {
          let job = switch view.player.job(Some(0.0)) {
          | ActorView.Available({observation}) => Runtime.Number(Int.toFloat(observation.job))
          | _ => Runtime.Text("unknown")
          }
          {"messageKey": "check", "values": {"job": job}}
        },
      },
    ],
  }
  let {frames} = replay(
    Replay.raw(encounter),
    [
      zone(),
      log(2.0, 0.0, actLine(chat("start"))),
      log(3.0, 1500.0, "[12:00:01.500] PlayerStats 0C:21:" ++ statFields),
    ],
  )
  partial(at(frames, 2).alerts, [{"dueMs": 1000, "values": {"job": "unknown"}}])
})

test("routes Summerford log rules through the ordered live adapter with fight reset", () => {
  let sourceId = "summerford-test"
  let registered = Registry.registry->Array.map((entry): Router.route => {
    {id: entry.id, encounter: Replay.raw(entry.encounter)}
  })
  let initial = Router.create(registered, sourceId, None)
  let poke = "ChatLog 00:001D::You poke the striking dummy."
  let laugh = "ChatLog 00:001d::Player가 나무인형을 보고 폭소를 터뜨립니다."
  let zoneState = step(initial, live(sourceId, zone()))
  let lines = [
    (0.0, chat("rangbot start")),
    (10.0, poke),
    (20.0, poke),
    (30.0, laugh),
    (5029.0, laugh),
    (5030.0, laugh),
    (6000.0, chat("rangbot reset")),
    (6010.0, poke),
    (6020.0, chat("rangbot start")),
    (6030.0, poke),
  ]
  let inputs =
    lines->Array.mapWithIndex(((elapsedMs, line), index) =>
      log(Int.toFloat(index + 2), elapsedMs, actLine(line))
    )
  let hints = alerts =>
    alerts
    ->Array.filter((alert: SessionFrame.alert) =>
      alert.messageKey == "pokeDummy" || alert.messageKey == "laughDummy"
    )
    ->keyValues
  let routed = ref(zoneState)
  let received = inputs->Array.map(input => {
    routed := step(routed.contents, liveLog(sourceId, input))
    hints(routed.contents.session.alerts)
  })
  let poke = count => ("pokeDummy", Some({"count": count}))
  let laugh = ("laughDummy", None)
  equal(received, [[], [poke(1)], [poke(2)], [laugh], [], [laugh], [], [poke(1)], [], [poke(2)]])
  Vitest.expect(rules())->contains({
    "code": "001D",
    "mode": "suffix",
    "text": "나무인형을 보고 폭소를 터뜨립니다.",
  })
  let {frames} = summerReplay([zone()]->Array.concat(inputs))
  equal(frames->Array.slice(~start=1)->Array.map(frame => hints(frame.alerts)), received)
})

type counter = {count: int}
type localContext = {localState: counter}
type chatEvent = {text: string}
type chatContext = {event: chatEvent}
test("preserves mixed authored alert order and independent rule state in replay", () => {
  let on = {"eventKind": "gameLog", "match": {"code": ["0038", "001D"], "text": ["ready", "again"]}}
  let counter = {
    "on": on,
    "scope": "encounter",
    "initialLocalState": (): counter => {count: 0},
    "preRun": ({localState}: localContext): counter => {count: localState.count + 1},
    "resolve": ({localState}: localContext): counter => {count: localState.count},
  }
  let timeline = `timeline 2 "Rules" {
    start "GameLog" code="0038" {
        field "line" "ready"
    }
    event "startCue" 0 name="Start"
    phase opening {
        step main {
            enter "GameLog" code="0038" {
                field "line" "ready"
            }
        }
    }
    phase next {
        step main {
            enter "GameLog" code="0038" {
                field "line" "switch"
            }
        }
    }
}
`
  let encounter = {
    "zoneId": "86",
    "timeline": timeline,
    "timelineTriggers": [{"entryId": "startCue", "beforeMs": 0, "messageKey": "cue", "order": 1}],
    "encounterLogRules": [
      merge(
        counter,
        {
          "id": "invalid",
          "alert": {"messageKey": "invalid"},
          "resolve": () => dict{},
          "resolveParameters": ["count"],
        },
      ),
      merge(counter, {"id": "first", "alert": {"messageKey": "first"}, "order": 0}),
      merge(
        counter,
        {
          "id": "second",
          "scope": "phase",
          "alert": {"messageKey": "second"},
          "order": 2,
          "condition": ({event}: chatContext) => event.text == "again",
        },
      ),
    ],
  }
  let lines = [
    chat("ready"),
    "ChatLog 00:000A::again",
    "ChatLog 00:001D::again",
    chat("switch"),
    "ChatLog 00:001D::again",
  ]
  let {frames} = replay(
    Replay.raw(encounter),
    [zone()]->Array.concat(logs(lines, 2, index => Int.toFloat(index + 1))),
  )
  let counted = (key, count) => (key, Some({"count": count}))
  equal(
    frames->Array.map(frame => frame.alerts->keyValues),
    [
      [],
      [counted("first", 1), ("cue", None)],
      [],
      [counted("first", 2), counted("second", 1)],
      [],
      [counted("first", 3), counted("second", 1)],
    ],
  )
  let first = at(frames, 1)
  equal(
    first.contentFailures,
    [{"hook": "logRule", "messageKey": "invalid", "reason": "invalidResult"}],
  )
  equal(first.logRuleState->InstanceStore.inspect->Map.size, 1)
  let invalid = merge(
    encounter,
    {
      "encounterLogRules": [
        merge(
          counter,
          {
            "id": "bad-field",
            "alert": {"messageKey": "bad"},
            "on": {"eventKind": "gameLog", "match": {"abilityId": "123"}},
          },
        ),
      ],
    },
  )
  Vitest.expect(() => CombatSession.create(invalid, None))->throws(
    "Invalid log match field or value",
  )
})

[
  ("rangbot start", "rangbot reset"),
  ("여름여울 타임라인 시작", "여름여울 타임라인 초기화"),
]->Array.forEach(((start, reset)) =>
  test("replays Summerford with the command " ++ start, () => {
    let host = rules()
    [start, reset]->Array.forEach(
      command => Vitest.expect(host)->contains({"code": "0038", "mode": "exact", "text": command}),
    )
    let {frames, current} = summerReplay([
      zone(),
      log(2.0, 1.0, "[12:00:00.001] " ++ chat(start)),
      ticks(3.0, 1001.0),
      ticks(4.0, 6001.0),
      ticks(5.0, 7001.0),
      ticks(6.0, 9001.0),
      ticks(7.0, 13001.0),
      log(8.0, 14001.0, "[12:00:14.001] " ++ chat(reset)),
    ])
    equal(
      frames->Array.map(frame => frame.alerts->keys),
      [
        [],
        [],
        ["gatherAtCenter"],
        ["spreadInstruction"],
        ["castWarning"],
        ["raidwideWarning"],
        ["audioCheckpoint"],
        [],
      ],
    )
    partial(at(at(frames, 4).alerts, 0), {"display": false, "speechKey": "castWarning"})
    equal(current.cleared, true)
    equal(CombatSession.upcoming(current, None), [])
  })
)

test("matches the same bow samples as the ACT filter", () => {
  Vitest.expect(rules())->contains(bow.rule)
  bow.samples->Array.forEach(({code, matches, text}) => {
    let {current} = summerReplay([zone(), log(2.0, 1.0, actLine(`ChatLog 00:${code}::${text}`))])
    equal(running(current), Some(matches))
  })
})

[
  (
    "ChatLog 00:001D::You bow courteously to the striking dummy.",
    "ChatLog 00:001D::You bid farewell to the striking dummy.",
  ),
  (
    "ChatLog 00:001D::나무인형에게 공손하게 인사합니다.",
    "ChatLog 00:001D::나무인형에게 작별 인사를 합니다.",
  ),
  (
    "ChatLog 00:001D::테스트 참가자가 나무인형에게 공손하게 인사합니다.",
    "ChatLog 00:001D::테스트 참가자가 나무인형에게 작별 인사를 합니다.",
  ),
  ("268 10C:10ff0001:0036:5:00:Player", "269 10D:10ff0001:0036:Player"),
]->Array.forEach(((start, stop)) =>
  test("runs the Summerford audio and spread probes after " ++ start, () => {
    let inputs = logs(
      [start, chat("rangbot audio"), chat("여름여울 산개"), stop],
      2,
      index => Int.toFloat(100 * (index + 1)),
    )
    let {frames, current} = summerReplay([zone()]->Array.concat(inputs))
    equal(
      at(frames, 1)->selectedTimeline->Option.flatMap(frame => frame.phaseId),
      Some("opening/main"),
    )
    partial(
      at(frames, 2).alerts,
      [{"display": false, "sound": "powerUp", "speechKey": "audioReady"}],
    )
    partial(
      at(frames, 3).alerts,
      [
        {
          "messageKey": "spreadInstruction",
          "severity": "alert",
          "speechKey": "spreadSpeech",
        },
      ],
    )
    equal(running(current), Some(false))
  })
)

["left", "right"]->Array.forEach(route =>
  test("runs the sixteen-second Summerford tour via " ++ route, () => {
    let tour = [
      (0.0, Some("rangbot start")),
      (1800.0, Some("rangbot sync")),
      (3000.0, Some("rangbot reaction")),
      (3500.0, None),
      (4200.0, Some("rangbot " ++ route)),
      (4700.0, None),
      (6200.0, Some("rangbot merge")),
      (9200.0, Some("rangbot cycle")),
      (9700.0, None),
      (11700.0, None),
      (13200.0, Some("rangbot exit")),
      (13700.0, None),
      (14500.0, Some("rangbot complete")),
      (16000.0, Some("rangbot finish")),
    ]
    let inputs = tour->Array.mapWithIndex(
      ((elapsedMs, echo), index) => {
        let sequence = Int.toFloat(index + 2)
        switch echo {
        | None => ticks(sequence, elapsedMs)
        | Some(command) => log(sequence, elapsedMs, actLine(chat(command)))
        }
      },
    )
    let {frames} = summerReplay([zone()]->Array.concat(inputs))
    let framesAt = frames->Array.slice(~start=1)->Array.map(selectedTimeline)
    let cues = framesAt->Array.flatMap(frame => frame->Option.mapOr([], frame => frame.cues))
    let due = id => cues->Array.filterMap(cue => cue.eventId == id ? Some(cue.dueMs) : None)
    equal(due("opening/main/openingSync"), [1800.0])
    equal(
      at(framesAt, 1)->Option.map(frame => frame.clocks->Array.map(clock => clock.originMs)),
      Some([0.0, -200.0]),
    )
    let ids = cues->Array.map(cue => cue.eventId)
    [
      "opening/main/reaction/reaction/reactionPulse",
      `opening/main/route/${route}/${route}Route`,
      "opening/main/route/merge/convergence",
    ]->Array.forEach(id => equal(ids->Array.includes(id), true))
    equal(due("cycle/main/loop/repeat/cyclePulse"), [9700.0, 11700.0])
    equal(at(framesAt, 7)->Option.flatMap(frame => frame.phaseId), Some("cycle/main"))
    partial(at(framesAt, 12), {"phaseId": None, "running": true})
    equal(at(framesAt, 13)->Option.map(frame => frame.running), Some(false))
  })
)

test("can track host territory when no content is registered", () => {
  let sourceId = "empty-registry"
  let state = step(Router.create([], sourceId, None), live(sourceId, zone()))
  equal(state.session.zoneId, Some("86"))
  equal(state.selectedId, None)
})

testAsync("routes each registered territory to its encounter with complete catalogs", async () => {
  let sourceId = "registry-test"
  let initial = Router.create(routes(), sourceId, None)
  let checks = Registry.registry->Array.map(async entry => {
    let route =
      initial.entries->Array.find(candidate => candidate.id == entry.id)->Option.getOrThrow
    let zone = Input.zone(1.0, 0.0, at(route.zoneIds, 0))
    let state = step(initial, live(sourceId, zone))
    equal(state.sessions->Array.some(selected => selected.id == entry.id), true)
    let missing = await VerifyContent.inspect(Replay.raw(entry.encounter), entry.catalogs)
    equal(missing, {"en": [], "ko": []})
    equal(ContentMessages.inspectParameters(entry.catalogs), [])
  })
  await Promise.all(checks)->Promise.thenResolve(_ => ())
})

["dt-raid-r9s", "dt-raid-r10s", "dt-raid-r11s", "dt-raid-r12s"]->Array.forEach(id =>
  test("covers every timeline label in both catalogs for " ++ id, () => {
    let entry = registration(id)
    equal(
      VerifyContent.inspectTimeline(Replay.raw(entry.encounter), entry.catalogs),
      {"en": [], "ko": []},
    )
  })
)
