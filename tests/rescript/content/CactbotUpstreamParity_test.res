open EncounterTimelineScenario
module Upstream = CactbotTestRuntime

type alert = {
  messageKey: string,
  speechKey: option<string>,
  values: option<ContentRuntime.values>,
  dueMs: float,
  durationMs: float,
  severity: string,
}
type change = {kind: string, alert: alert}
type run = {
  upstream: Upstream.runtime,
  run: Driver.driver,
  i18n: I18nextRuntime.instance,
  observe: string => SessionFrame.t,
}
type encounter = {...Upstream.encounter, id: string}
type mock
type windurst = {
  ...run,
  combatants: array<unknown>,
  cast: (string, string, float) => SessionFrame.t,
}
type stone = {...run, errors: mock}
type fire = {...run, pending: SessionFrame.t}
type console

external alertViews: array<SessionFrame.alert> => array<alert> = "%identity"
external changeViews: array<SessionFrame.alertChange> => array<change> = "%identity"
@val external browserConsole: console = "console"
@val @scope("process") external env: dict<string> = "env"
@val @scope("Date") external now: unit => float = "now"
@send external fixed: (float, int) => string = "toFixed"
@module("node:child_process")
external git: (string, array<string>, {"encoding": string}) => string = "execFileSync"
@module("vite-plus/test") @scope("vi") external fakeTimers: unit => unit = "useFakeTimers"
@module("vite-plus/test") @scope("vi") external setTime: int => unit = "setSystemTime"
@module("vite-plus/test") @scope("vi") external restoreMocks: unit => unit = "restoreAllMocks"
@module("vite-plus/test") @scope("vi") external clearTimers: unit => unit = "clearAllTimers"
@module("vite-plus/test") @scope("vi") external realTimers: unit => unit = "useRealTimers"
@module("vite-plus/test") @scope("vi") external restoreGlobals: unit => unit = "unstubAllGlobals"
@module("vite-plus/test") @scope("vi")
external advance: float => promise<unit> = "advanceTimersByTimeAsync"
@module("vite-plus/test") @scope("vi") external spy: (console, string) => mock = "spyOn"
@send external implementation: (mock, unit => unit) => mock = "mockImplementation"
@send external calledTimes: (Vitest.matcher, int) => unit = "toHaveBeenCalledTimes"
@send
external calledOnceWith: (Vitest.matcher, 'argument) => unit = "toHaveBeenCalledExactlyOnceWith"
@module("vite-plus/test") external beforeAll: (unit => unit) => unit = "beforeAll"
@module("vite-plus/test") external afterEach: (unit => unit) => unit = "afterEach"
@module("vite-plus/test") @scope("it")
external skipIf: bool => (string, unit => promise<unit>, int) => unit = "skipIf"

let source = env->Dict.get("CACTBOT_SOURCE")
let requiredSpeech = key =>
  key->Option.getOrThrow(~message="Expected a speech key in the source comparison")
let translationKind = result =>
  switch result {
  | ContentRuntime.Translated(_) => "translated"
  | Missing(_) => "missing"
  }
let translationText = result =>
  switch result {
  | ContentRuntime.Translated({text}) => text
  | Missing(_) => JsError.throwWithMessage("Missing callout translation")
  }
let renderTranslation = (instance, key, options) =>
  ContentRuntime.translate(instance, key, options)->translationText
let silenceErrors = () => spy(browserConsole, "error")->implementation(() => ())
let verify = (title, run) => {
  let test = skipIf(source->Option.isNone)
  test(title, run, 10000)
}

beforeAll(() =>
  source->Option.forEach(path => {
    let revision = git("git", ["-C", path, "rev-parse", "HEAD"], {"encoding": "utf8"})->String.trim
    if revision != "e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b" {
      JsError.throwWithMessage("Unattributed cactbot revision: " ++ revision)
    }
    git(
      "git",
      ["-C", path, "diff", "--quiet", "HEAD", "--", "resources", "types", "ui"],
      {"encoding": "utf8"},
    )->ignore
  })
)
afterEach(() => {
  restoreMocks()
  clearTimers()
  realTimers()
  restoreGlobals()
})

let prepareEncounter = async (language, combatants, encounter: encounter): run => {
  let source =
    source->Option.getOrThrow(~message="Set CACTBOT_SOURCE to the attributed upstream checkout")
  fakeTimers()
  setTime(0)
  let upstream = await Upstream.prepare(
    source,
    language,
    combatants,
    {
      file: encounter.file,
      zoneId: encounter.zoneId,
      job: encounter.job,
      combatantDelayMs: ?encounter.combatantDelayMs,
    },
  )
  let entry = registration(encounter.id)
  let run = createDriver(entry, "source-parity", None, None)
  run.next(
    Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": hex(encounter.zoneId)}),
  )->ignore
  let i18n = await ContentRuntime.createI18n(language, entry.catalogs)
  let observe = line => {
    upstream.log(line)
    run.log(now(), line)
  }
  {upstream, run, i18n, observe}
}
let prepare = async (language, combatants) => {
  let prepared = await prepareEncounter(
    language,
    combatants,
    {
      id: "dt-raid-r8n",
      file: "ui/raidboss/data/07-dt/raid/r8n.ts",
      zoneId: 1262.0,
      job: "WHM",
    },
  )
  prepared.observe(
    "20|2026-11-13T00:00:00.0000000+00:00|40000001|Howling Blade|A96D|Wolves' Reign|10000001|Player|1.500|100|100|0|0|0123456789abcdef",
  )->ignore
  prepared
}

["en", "ko"]->Array.forEach(language =>
  verify(
    `compares P1N's personal and untargeted status callouts with the source in ${language}`,
    async () => {
      let {upstream, run, i18n, observe} = await prepareEncounter(
        language,
        [],
        {id: "ew-raid-p1n", file: "ui/raidboss/data/06-ew/raid/p1n.ts", zoneId: 1002.0, job: "WHM"},
      )
      run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
      let inputs = [
        ("AB3", "00", "10000002", "Other Player"),
        ("AB3", "00", "10000001", "Player"),
        ("AB4", "00", "10000001", "Player"),
        ("893", "14C", "10000002", "Other Player"),
        ("893", "14B", "10000002", "Other Player"),
      ]
      for index in 0 to inputs->Array.length - 1 {
        let (effect, count, id, name) = at(inputs, index)
        await advance(1000.0)
        observe(
          `26|2026-11-27T00:00:00.0000000+00:00|${Driver.text(
              effect,
            )}|Effect|10.00|40000001|Erichthonios|${Driver.text(id)}|${Driver.text(
              name,
            )}|${Driver.text(count)}|50000|50000|0123456789abcdef`,
        )->ignore
      }
      let expected =
        language == "en"
          ? ["Get hit by red", "Get hit by blue", "Stand on light", "Stand on fire"]
          : [
              "빨간색 맞기",
              "파란색 맞기",
              "흰색 바닥 위에 서기",
              "빨간색 바닥 위에 서기",
            ]
      let alerts = alertViews(run.alerts)->Array.map(
        ({dueMs, messageKey, severity, durationMs}) =>
          {
            "atMs": dueMs,
            "text": renderTranslation(i18n, messageKey, None),
            "severity": severity,
            "durationMs": durationMs,
          },
      )
      equal(upstream.display->Array.map(({text}) => text), expected)
      equal(alerts, upstream.display)
      equal(
        alertViews(run.alerts)->Array.map(
          ({dueMs, speechKey}) =>
            {"atMs": dueMs, "text": renderTranslation(i18n, speechKey->Option.getOr(""), None)},
        ),
        upstream.speech,
      )
      upstream.reset()
    },
  )
)

["en", "ko"]->Array.forEach(language =>
  verify(`compares Babil's delayed polarity calls with the source in ${language}`, async () => {
    let {upstream, run, i18n, observe} = await prepareEncounter(
      language,
      [],
      {
        id: "ew-dungeon-the-tower-of-babil",
        file: "ui/raidboss/data/06-ew/dungeon/the_tower_of_babil.ts",
        zoneId: 969.0,
        job: "WHM",
      },
    )
    let time = "2026-11-27T00:00:00.0000000+00:00"
    let playerMark = `27|${time}|10000001|Player|0000|0000|00A2|0000|0000|0000|0123456789abcdef`
    let bossMark = `27|${time}|40000001|Barnabas|0000|0000|0123|0000|0000|0000|0123456789abcdef`
    let cast = id =>
      `20|${time}|40000001|Barnabas|${id}|Dynamic|E0000000||6.700|100|100|0|0|0123456789abcdef`
    run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
    let inputs = [
      (33500.0, Some(playerMark)),
      (33800.0, Some(cast("6246"))),
      (34000.0, Some(bossMark)),
      (34300.0, None),
      (65300.0, Some(playerMark)),
      (65500.0, Some(cast("6245"))),
      (66000.0, None),
    ]
    // Advance both clocks for each observation before moving to the next one.
    for index in 0 to inputs->Array.length - 1 {
      let (atMs, line) = at(inputs, index)
      await advance(atMs -. now())
      run.tick(atMs)->ignore
      line->Option.forEach(text => observe(text)->ignore)
    }
    equal(
      upstream.display->Array.map(({text}) => text),
      language == "en"
        ? ["Close to boss", "Go sides away from Scrapline"]
        : ["보스 가까이 붙기", "장판과 멀리 떨어지기"],
    )
    equal(
      alertViews(run.alerts)->Array.map(
        ({dueMs, messageKey, severity, durationMs}) =>
          {
            "atMs": dueMs,
            "text": renderTranslation(i18n, messageKey, None),
            "severity": severity,
            "durationMs": durationMs,
          },
      ),
      upstream.display,
    )
    equal(
      alertViews(run.alerts)->Array.map(
        ({dueMs, speechKey}) =>
          {"atMs": dueMs, "text": renderTranslation(i18n, speechKey->Option.getOr(""), None)},
      ),
      upstream.speech,
    )
    upstream.reset()
  })
)

let platformChange = "26|2026-11-13T00:00:00.1000000+00:00|A12|Transfiguration|10.00|40000001|Promathia|10000001|Player|00|50000|50000|0123456789abcdef"

["en", "ko"]->Array.forEach(language =>
  verify(
    `matches Hydaelyn's marked Mantle and stays neutral without a marker in ${language}`,
    async () => {
      let {upstream, run, i18n, observe} = await prepareEncounter(
        language,
        [],
        {
          id: "ew-trial-hydaelyn",
          file: "ui/raidboss/data/06-ew/trial/hydaelyn.ts",
          zoneId: 995.0,
          job: "WHM",
        },
      )
      let hydaelyn: Input.actor = {id: "40000001", name: "Hydaelyn"}
      let mantle = "20|2026-11-27T00:00:00.0000000+00:00|40000001|Hydaelyn|6C0C|Dawn Mantle|40000001|Hydaelyn|4.900|100|100|0|0|0123456789abcdef"
      let mark = "26|2026-11-27T00:00:00.0000000+00:00|8E1|Marker|10.00|40000001|Hydaelyn|10000001|Player|1B5|50000|50000|0123456789abcdef"
      let inputs = [
        (0.0, Some(Input.action("659C", hydaelyn, None))),
        (1000.0, Some(mantle)),
        (4200.0, Some(mark)),
        (6700.0, None),
        (8400.0, None),
        (10000.0, Some(Input.action("659E", hydaelyn, None))),
        (11000.0, Some(mantle)),
        (18400.0, None),
      ]
      for index in 0 to inputs->Array.length - 1 {
        let (atMs, line) = at(inputs, index)
        await advance(atMs -. now())
        run.tick(atMs)->ignore
        line->Option.forEach(text => observe(text)->ignore)
      }
      let expected =
        language == "en"
          ? [
              "Crystallize: Spread",
              "In => Spread",
              "Crystallize: Party Stack",
              "Intercards => Party Stack",
            ]
          : [
              "크리스탈화: 산개",
              "안으로 => 산개",
              "크리스탈화: 파티 전체 쉐어",
              "대각선 쪽으로 => 파티 전체 쉐어",
            ]
      equal(upstream.display->Array.map(({text}) => text), expected)
      let display = alertViews(run.alerts)->Array.map(
        ({dueMs, durationMs, messageKey, severity, values}) =>
          {
            "atMs": dueMs,
            "durationMs": durationMs,
            "severity": severity,
            "text": renderTranslation(i18n, messageKey, Some({values: ?values})),
          },
      )
      let speech = alertViews(run.alerts)->Array.map(
        ({dueMs, speechKey, values}) =>
          {
            "atMs": dueMs,
            "text": renderTranslation(i18n, speechKey->Option.getOr(""), Some({values: ?values})),
          },
      )
      equal(display->Array.slice(~start=0, ~end=3), upstream.display->Array.slice(~start=0, ~end=3))
      equal(speech->Array.slice(~start=0, ~end=3), upstream.speech->Array.slice(~start=0, ~end=3))
      let neutral =
        language == "en"
          ? {
              "display": "Check the mantle marker => Party Stack",
              "speech": "Check the mantle marker then Party Stack",
            }
          : {
              "display": "망토 표식 확인 => 파티 전체 쉐어",
              "speech": "망토 표식 확인 그리고 파티 전체 쉐어",
            }
      equal(
        display->Array.slice(~start=3),
        [{"atMs": 18400.0, "durationMs": 6500.0, "severity": "alert", "text": neutral["display"]}],
      )
      equal(speech->Array.slice(~start=3), [{"atMs": 18400.0, "text": neutral["speech"]}])
      upstream.reset()
    },
  )
)

let ssEffect = (effect, duration) => {
  `26|2026-11-13T00:00:00.1000000+00:00|${effect}|Effect|${Driver.text(
      fixed(duration, 2),
    )}|40000001|Arch Aethereater|10000001|Player|00|50000|50000|0123456789abcdef`
}

let ssScenario = async language => {
  let prepared = await prepareEncounter(
    language,
    [],
    {
      id: "dt-hunt-arch-aethereater",
      file: "ui/raidboss/data/07-dt/hunts/ss_rank.ts",
      zoneId: 1187.0,
      job: "WHM",
    },
  )
  let {observe, run} = prepared
  let observeAt = async (atMs, line) => {
    await advance(atMs -. now())
    observe(line)->ignore
  }
  run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  let aoe = "20|2026-11-13T00:00:00.0000000+00:00|40000001|Arch Aethereater|9A57|Aetherodynamics|E0000000||5.000|0|0|0|0|0123456789abcdef"
  await observeAt(0.0, aoe)
  await observeAt(100.0, ssEffect("102D", 5.0))
  await observeAt(200.0, ssEffect("102E", 6.0))
  await observeAt(1000.0, ssEffect("102D", 1.0))
  await advance(1100.0)
  run.tick(2100.0)->ignore
  await advance(1100.0)
  run.tick(3200.0)->ignore
  prepared
}

["en", "ko"]->Array.forEach(language =>
  verify(
    `compares SS AoE and personal debuff timing, suppression and speech with the source in ${language}`,
    async () => {
      let {upstream, run, i18n} = await ssScenario(language)
      let rendered = alertViews(run.alerts)->Array.map(
        alert => {
          let result = ContentRuntime.translate(
            i18n,
            alert.messageKey,
            Some({values: ?alert.values}),
          )
          if translationKind(result) != "translated" {
            JsError.throwWithMessage("Missing SS callout translation")
          }
          {
            "atMs": alert.dueMs,
            "text": translationText(result),
            "severity": alert.severity,
            "durationMs": alert.durationMs,
          }
        },
      )
      equal(upstream.display->Array.map(({atMs}) => atMs), [0.0, 2100.0, 3200.0])
      equal(upstream.display->Array.map(({severity}) => severity), ["info", "alarm", "info"])
      equal(rendered, upstream.display)
      equal(
        alertViews(run.alerts)->Array.map(({speechKey}) => speechKey),
        ["global.aoe", "global.stopMoving", "frozen"],
      )
      let spoken =
        language == "en"
          ? ["AoE", "Stop Moving", "Frozen soon"]
          : ["전체 공격", "이동 멈추기", "곧 동결"]
      equal(
        upstream.speech,
        spoken->Array.mapWithIndex(
          (text, index) => {"atMs": at([0.0, 2100.0, 3200.0], index), "text": text},
        ),
      )
      upstream.reset()
    },
  )
)

let platformCast = (abilityId, name, x) => {
  `20|2026-11-13T00:00:00.7000000+00:00|40000002|${name}|${abilityId}|Action|E0000000||5.000|${Driver.text(
      x,
    )}|-826|0|0|0123456789abcdef`
}

let windurstScenario = async (language): windurst => {
  let combatants = [
    Replay.raw({"ID": 268435457.0, "Name": "Player", "PosX": -831.0, "PosY": -826.0}),
  ]
  let prepared = await prepareEncounter(
    language,
    combatants,
    {
      id: "dt-alliance-windurst-third-walk",
      file: "ui/raidboss/data/07-dt/alliance/windurst-third-walk.ts",
      zoneId: 1368.0,
      job: "WHM",
    },
  )
  let {observe, run} = prepared
  run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  let first = Input.action("C4A7", {id: "40000001", name: "Promathia"}, None)
  let request = run.request(Some(observe(first)))
  run.reply(
    0.0,
    request,
    PositionQuery.Positions({
      positions: [{actorId: "10000001", sampledAtMs: 0.0, x: -831.0, y: -826.0}],
    }),
  )->ignore
  await advance(100.0)
  observe(platformChange)->ignore
  let cast = (abilityId, name, x) => {
    observe(platformCast(abilityId, name, x))
  }
  {upstream: prepared.upstream, run, i18n: prepared.i18n, observe, combatants, cast}
}

["en", "ko"]->Array.forEach(language =>
  verify(
    `compares Windurst platform movement and all three callouts with the source in ${language}`,
    async () => {
      let {upstream, run, i18n, combatants, cast} = await windurstScenario(language)
      combatants
      ->Array.splice(
        ~start=0,
        ~remove=1,
        ~insert=[Replay.raw({"ID": 268435457.0, "Name": "Player", "PosX": -808.0, "PosY": -826.0})],
      )
      ->ignore
      await advance(499.0)
      equal(run.tick(599.0).positionRequests, [])
      await advance(1.0)
      let request = run.request(Some(run.tick(600.0)))
      partial(request, {"notBeforeMs": 100.0, "expiresAtMs": 1600.0})
      run.reply(
        600.0,
        request,
        PositionQuery.Positions({
          positions: [{actorId: "10000001", sampledAtMs: 600.0, x: -808.0, y: -826.0}],
        }),
      )->ignore
      await advance(100.0)
      let inputs = [("C4B1", "Empty Thinker"), ("C4B3", "Empty Weeper"), ("C4AF", "Empty Wanderer")]
      for index in 0 to inputs->Array.length - 1 {
        let (abilityId, name) = at(inputs, index)
        let inputs = [-831.0, -808.0]
        for index in 0 to inputs->Array.length - 1 {
          let x = at(inputs, index)
          cast(abilityId, name, x)->ignore
        }
      }
      await advance(0.0)
      let texts =
        language == "en"
          ? ["Counter-Clockwise", "Go To Safe Corner", "Dodge 2-1"]
          : ["반시계방향", "안전한 구석으로 이동", "2-1 피하기"]
      equal(
        upstream.display,
        texts->Array.map(
          text => {"atMs": 700.0, "text": text, "severity": "info", "durationMs": 3000.0},
        ),
      )
      equal(upstream.speech, texts->Array.map(text => {"atMs": 700.0, "text": text}))
      partial(
        alertViews(run.alerts),
        [
          {
            "messageKey": "global.counterclockwise",
            "speechKey": "global.counterclockwise",
            "dueMs": 700.0,
            "durationMs": 3000.0,
          },
          {
            "messageKey": "safeCorner",
            "speechKey": "safeCorner",
            "dueMs": 700.0,
            "durationMs": 3000.0,
          },
          {
            "messageKey": "dodgeTwoOne",
            "speechKey": "dodgeTwoOne",
            "dueMs": 700.0,
            "durationMs": 3000.0,
          },
        ],
      )
      equal(
        alertViews(run.alerts)->Array.map(alert => renderTranslation(i18n, alert.messageKey, None)),
        texts,
      )
      equal(run.failures, [])
      upstream.reset()
    },
  )
)

["en", "ko"]->Array.forEach(language =>
  verify(
    `avoids the source's stale Windurst platform advice during a failed refresh in ${language}`,
    async () => {
      let errors = silenceErrors()
      let {upstream, run, combatants, cast} = await windurstScenario(language)
      combatants->Array.splice(~start=0, ~remove=combatants->Array.length, ~insert=[])
      await advance(100.0)
      cast("C4B0", "Empty Thinker", -831.0)->ignore
      await advance(400.0)
      run.request(Some(run.tick(600.0)))->ignore
      await advance(1100.0)
      run.tick(1700.0)->ignore
      cast("C4B3", "Empty Weeper", -831.0)->ignore
      await advance(0.0)
      equal(
        upstream.display,
        [
          {
            "atMs": 200.0,
            "text": language == "en" ? "Clockwise" : "시계방향",
            "severity": "info",
            "durationMs": 3000.0,
          },
          {
            "atMs": 1700.0,
            "text": language == "en" ? "Go To Safe Corner" : "안전한 구석으로 이동",
            "severity": "info",
            "durationMs": 3000.0,
          },
        ],
      )
      Vitest.expect(errors)->calledOnceWith(
        "Windurst Later Platforms Data Error: Wrong combatants count 0",
      )
      equal(alertViews(run.alerts), [])
      partial(run.session.sharedState, {"platform": Null.null})
      equal(run.session.logRuleTasks, [])
      upstream.reset()
    },
  )
)

let replayDarkTwo = async (doomTargets, delayMs) => {
  let prepared = await prepareEncounter(
    "en",
    [Replay.raw({"ID": 268435457.0, "Name": "Player", "PosX": 110.0, "PosY": 100.0})],
    {
      id: "dt-raid-r12s",
      file: "ui/raidboss/data/07-dt/raid/r12s.ts",
      zoneId: 1327.0,
      job: "WHM",
      combatantDelayMs: 400,
    },
  )
  let {observe, run} = prepared
  run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  run.log(
    0.0,
    "PlayerStats 0C:24:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6",
  )->ignore
  observe(
    "261|2026-11-13T00:00:00.0000000+00:00|Add|40000010|BNpcID|1EBF27|PosX|82|0123456789abcdef",
  )->ignore
  await advance(100.0)
  observe(Input.action("B4F6", {id: "40000001", name: "Lindwurm"}, None))->ignore
  let inputs = doomTargets->Array.mapWithIndex((value, index) => (Int.toFloat(index), value))
  for index in 0 to inputs->Array.length - 1 {
    let (index, target) = at(inputs, index)
    observe(
      `26|2026-11-13T00:00:00.1000000+00:00|D24|Doom|10.00|40000001|Lindwurm|1000000${Driver.text(
          index +. 2.0,
        )}|${Driver.text(target)}|00|50000|50000|0123456789abcdef`,
    )->ignore
  }
  await advance(delayMs)
  let pending = run.tick(now())
  await advance(400.0)
  run.reply(
    now(),
    run.request(Some(pending)),
    PositionQuery.Positions({
      positions: [{actorId: "10000001", sampledAtMs: now(), x: 110.0, y: 100.0}],
    }),
  )->ignore
  await advance(3000.0)
  run.tick(now())->ignore
  prepared
}

[
  ([], 500.0, 1000.0, "South + In (Avoid Earth Tower)", "South + In (Avoid Earth Tower)"),
  (
    ["Alpha", "Beta"],
    100.0,
    600.0,
    "Cleanse Alpha/Beta + South + In",
    "Cleanse Alpha Beta + South + In",
  ),
]->Array.forEach(((doomTargets, delayMs, atMs, display, speech)) =>
  verify(
    `matches R12S Dark II with Doom targets ${Driver.text(
        doomTargets,
      )} after a delayed position reply`,
    async () => {
      let {upstream, run, i18n} = await replayDarkTwo(doomTargets, delayMs)
      equal(
        upstream.display,
        [{"atMs": atMs, "text": display, "severity": "info", "durationMs": 3000.0}],
      )
      equal(upstream.speech, [{"atMs": atMs, "text": speech}])
      let change = at(changeViews(run.changes), 0)
      if change.kind != "upsert" || change.alert.speechKey == None {
        JsError.throwWithMessage("Expected Dark II display and speech after position reply")
      }
      let alert = change.alert
      equal(changeViews(run.changes)->Array.length, 1)
      equal(alertViews(run.alerts), [])
      partial(alert, {"dueMs": atMs, "severity": "info", "durationMs": 3000.0})
      partial(
        ContentRuntime.translate(i18n, alert.messageKey, Some({values: ?alert.values})),
        {"kind": "translated", "text": display},
      )
      partial(
        ContentRuntime.translate(
          i18n,
          requiredSpeech(change.alert.speechKey),
          Some({values: ?alert.values}),
        ),
        {"kind": "translated", "text": speech},
      )
      equal(run.failures, [])
      upstream.reset()
    },
  )
)

let stoneScenario = async (language, available): stone => {
  let errors = silenceErrors()
  let prepared = await prepareEncounter(
    language,
    available
      ? [Replay.raw({"ID": 268435457.0, "Name": "Player", "PosX": 110.0, "PosY": 100.0})]
      : [],
    {
      id: "dt-raid-r12s",
      file: "ui/raidboss/data/07-dt/raid/r12s.ts",
      zoneId: 1327.0,
      job: "MNK",
      combatantDelayMs: available ? 400 : 0,
    },
  )
  let {observe, run} = prepared
  run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  run.log(
    0.0,
    "PlayerStats 0C:20:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6",
  )->ignore
  let pattern = "261|2026-11-13T00:00:00.0000000+00:00|Add|40000010|BNpcID|1EBF27|PosX|82|0123456789abcdef"
  observe(pattern)->ignore
  await advance(100.0)
  let cast = "20|2026-11-13T00:00:00.1000000+00:00|40000001|Lindwurm|B4F7|Lindwurm's Stone III|E0000000||5.000|100|100|0|0|0123456789abcdef"
  observe(cast)->ignore
  let request = run.request(None)
  await advance(available ? 400.0 : 0.0)
  if available {
    run.reply(
      500.0,
      request,
      PositionQuery.Positions({
        positions: [{actorId: "10000001", sampledAtMs: 500.0, x: 110.0, y: 100.0}],
      }),
    )->ignore
  } else {
    run.tick(1100.0)->ignore
  }
  {upstream: prepared.upstream, run, i18n: prepared.i18n, observe, errors}
}

[("en", true), ("ko", true), ("en", false), ("ko", false)]->Array.forEach(((language, available)) =>
  verify(
    `compares R12S Stone III in ${Driver.text(language)} with positions=${Driver.text(available)}`,
    async () => {
      let {upstream, run, i18n, errors} = await stoneScenario(language, available)
      let sourceDirection = available ? "South + In" : "South"
      let sourceKorean = available ? "남쪽 + 안으로" : "남쪽"
      let sourceText =
        language == "en"
          ? `${Driver.text(sourceDirection)} (Avoid Earth Tower)`
          : `${Driver.text(sourceKorean)} (땅 탑 피하기)`
      equal(
        upstream.display,
        [
          {
            "atMs": available ? 500.0 : 100.0,
            "text": sourceText,
            "severity": "info",
            "durationMs": 5000.0,
          },
        ],
      )
      equal(upstream.speech, [{"atMs": available ? 500.0 : 100.0, "text": sourceText}])
      Vitest.expect(errors)->calledTimes(available ? 0 : 1)
      let render = (key, values) => {
        let translated = ContentRuntime.translate(i18n, key, Some({values: ?values}))
        if translationKind(translated) != "translated" {
          JsError.throwWithMessage(`Missing translation: ${key}`)
        }
        translationText(translated)
      }
      let updates =
        changeViews(run.changes)->Array.flatMap(
          change => change.kind == "upsert" ? [change.alert] : [],
        )
      let fallbackText = language == "en" ? "Avoid Earth Tower" : "땅 탑 피하기"
      let directionalText =
        language == "en" ? "South + In (Avoid Earth Tower)" : "남쪽 + 안쪽 (땅 탑 피하기)"
      let text = available ? directionalText : fallbackText
      let atMs = available ? 500.0 : 1100.0
      let durationMs = available ? 5000.0 : 4000.0
      equal(
        updates->Array.map(
          alert =>
            {
              "atMs": alert.dueMs,
              "text": render(alert.messageKey, alert.values),
              "durationMs": alert.durationMs,
              "severity": alert.severity,
            },
        ),
        [{"atMs": atMs, "text": text, "durationMs": durationMs, "severity": "info"}],
      )
      let spoken =
        updates
        ->Array.concat(alertViews(run.alerts))
        ->Array.flatMap(
          alert =>
            alert.speechKey == None
              ? []
              : [
                  {
                    "atMs": alert.dueMs,
                    "text": render(requiredSpeech(alert.speechKey), alert.values),
                  },
                ],
        )
      equal(spoken, [{"atMs": atMs, "text": text}])
      equal(run.failures, [])
      upstream.reset()
    },
  )
)

let curtainScenario = async (language, effect) => {
  let prepared = await prepareEncounter(
    language,
    [],
    {id: "dt-raid-r12s", file: "ui/raidboss/data/07-dt/raid/r12s.ts", zoneId: 1327.0, job: "MNK"},
  )
  let {observe, run} = prepared
  run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  let cast = "20|2026-11-13T00:00:00.0000000+00:00|40000001|Lindwurm|BEC0|Grotesquerie: Curtain Call|E0000000||1.500|100|100|0|0|0123456789abcdef"
  observe(cast)->ignore
  await advance(100.0)
  if effect != None {
    let gain = `26|2026-11-13T00:00:00.1000000+00:00|${effect->Option.getOrThrow}|Effect|10.00|40000001|Lindwurm|10000001|Player|00|50000|50000|0123456789abcdef`
    observe(gain)->ignore
  }
  await advance(300.0)
  run.tick(400.0)->ignore
  let action = Input.action("B49A", {id: "40000001", name: "Lindwurm"}, None)
  observe(action)->ignore
  await advance(0.0)
  prepared
}

[
  ("en", Some("129B"), "getHitEast"),
  ("ko", Some("129B"), "getHitEast"),
  ("en", Some("1299"), "safeWest"),
  ("ko", Some("1299"), "safeWest"),
  ("en", None, "rotUnknownEast"),
  ("ko", None, "rotUnknownEast"),
]->Array.forEach(((language, effect, messageKey)) =>
  verify(
    `compares Curtain Call evidence ${Driver.text(effect)} in ${Driver.text(language)}`,
    async () => {
      let {upstream, run, i18n} = await curtainScenario(language, effect)
      let localizations = dict{
        "en": {
          "rot": "Spread in East Cleave",
          "safe": "Spread West + Avoid Cleave",
          "unknown": "Spread — East Cleave: Rot In, Others Out",
        },
        "ko": {
          "rot": "동쪽 부채꼴에서 산개",
          "safe": "서쪽에서 산개 + 부채꼴 피하기",
          "unknown": "산개 — 동쪽 부채꼴: 치사세포는 맞기, 나머지는 피하기",
        },
      }
      let expected = localizations->Dict.get(language)->Option.getOrThrow
      let sourceText = effect == Some("129B") ? expected["rot"] : expected["safe"]
      let rangbotText = effect == None ? expected["unknown"] : sourceText
      equal(
        upstream.display->Array.filter(({atMs}) => atMs == 400.0),
        [{"atMs": 400.0, "text": sourceText, "severity": "alert", "durationMs": 3000.0}],
      )
      equal(
        upstream.speech->Array.filter(({atMs}) => atMs == 400.0),
        [{"atMs": 400.0, "text": sourceText}],
      )
      partial(
        alertViews(run.session.alerts),
        [
          {
            "messageKey": messageKey,
            "speechKey": messageKey,
            "dueMs": 400.0,
            "durationMs": 3000.0,
            "severity": "alert",
          },
        ],
      )
      partial(ContentRuntime.translate(i18n, messageKey, None), {"text": rangbotText})
      equal(run.failures, [])
      upstream.reset()
    },
  )
)

["en", "ko"]->Array.forEach(language =>
  verify(
    `compares Meteor cut-start recovery with the upstream runtime in ${language}`,
    async () => {
      let {upstream, run, i18n, observe} = await prepareEncounter(
        language,
        [],
        {
          id: "dt-raid-r12s",
          file: "ui/raidboss/data/07-dt/raid/r12s.ts",
          zoneId: 1327.0,
          job: "MNK",
        },
      )
      run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
      let action = Input.action("B4F2", {id: "40000001", name: "Lindwurm"}, None)
      observe(action)->ignore
      await advance(100.0)
      let gain = "26|2026-11-13T00:00:00.1000000+00:00|1044|Light Resistance Down II|10.00|40000001|Lindwurm|10000001|Player|00|50000|50000|0123456789abcdef"
      partial(
        alertViews(observe(gain).alerts),
        [
          {
            "messageKey": "idyllicFireEarthTowerLater",
            "dueMs": 100.0,
            "severity": "info",
            "durationMs": 3000.0,
          },
        ],
      )
      await advance(100.0)
      equal(alertViews(run.tick(200.0).alerts), [])
      partial(
        ContentRuntime.translate(i18n, "idyllicFireEarthTowerLater", None),
        {
          "text": language == "en"
            ? "Soak Fire/Earth Meteor (later)"
            : "불/땅 메테오 밟기 (나중에)",
        },
      )
      equal(upstream.display, [])
      equal(upstream.speech, [])
      equal(run.failures, [])
      upstream.reset()
    },
  )
)

let fireBreathScenario = async (language, playerX): fire => {
  let prepared = await prepareEncounter(
    language,
    [Replay.raw({"ID": 268435457.0, "Name": "Player", "PosX": playerX})],
    {
      id: "dt-raid-r11s",
      file: "ui/raidboss/data/07-dt/raid/r11s.ts",
      zoneId: 1325.0,
      job: "WHM",
      combatantDelayMs: 800,
    },
  )
  let {run, observe} = prepared
  run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  let observations = [
    "20|2026-11-13T00:00:00.0000000+00:00|40000001|The Tyrant|B43F|Flatliner|E0000000||1.500|100|100|0|0|0123456789abcdef",
    "257|2026-11-13T00:00:00.0000000+00:00|80000000|00200010|16|00|0000|0123456789abcdef",
  ]
  let inputs = observations
  for index in 0 to inputs->Array.length - 1 {
    let line = at(inputs, index)
    observe(line)->ignore
  }
  await advance(1000.0)
  let marker = "27|2026-11-13T00:00:01.0000000+00:00|10000001|Player|0000|0000|00F4|0000|0000|0000|0123456789abcdef"
  let pending = observe(marker)
  {upstream: prepared.upstream, run, i18n: prepared.i18n, observe, pending}
}

[
  ("en", 70.0, "Inner Front"),
  ("en", 130.0, "Inner Back"),
  ("ko", 70.0, "안쪽 앞"),
  ("ko", 130.0, "안쪽 뒤"),
]->Array.forEach(((language, x, destination)) =>
  verify(
    `compares delayed R11S Fire Breath guidance in ${Driver.text(language)} at x=${Driver.text(x)}`,
    async () => {
      let {upstream, run, i18n, pending} = await fireBreathScenario(language, x)
      let prefix =
        language == "en"
          ? "Fire Breath on YOU + Bait Puddles x3 => "
          : "화염 숨결 대상자 + 장판 유도 x3 => "
      let detailedText = prefix ++ destination
      equal(pending.alertChanges, [])
      equal(alertViews(pending.alerts), [])
      equal(upstream.display->Array.filter(({atMs}) => atMs >= 1000.0), [])
      await advance(800.0)
      run.reply(
        1800.0,
        run.request(Some(pending)),
        PositionQuery.Positions({
          positions: [{actorId: "10000001", sampledAtMs: 1800.0, x, y: 100.0}],
        }),
      )->ignore
      let updates =
        changeViews(run.changes)->Array.flatMap(
          change => change.kind == "upsert" ? [change.alert] : [],
        )
      let render = key => {
        let translated = ContentRuntime.translate(i18n, key, None)
        if translationKind(translated) != "translated" {
          JsError.throwWithMessage(`Missing translated callout: ${key}`)
        }
        translationText(translated)
      }
      let upstreamDisplay = upstream.display->Array.filter(({atMs}) => atMs >= 1000.0)
      equal(
        upstreamDisplay,
        [{"atMs": 1800.0, "text": detailedText, "severity": "alert", "durationMs": 6000.0}],
      )
      equal(
        updates->Array.map(
          alert =>
            {
              "text": render(alert.messageKey),
              "atMs": alert.dueMs,
              "durationMs": alert.durationMs,
              "severity": alert.severity,
            },
        ),
        upstreamDisplay,
      )
      let speech = [
        {
          "atMs": 1800.0,
          "text": language == "en"
            ? `Fire Breath on YOU + Bait Puddles x3 then ${Driver.text(destination)}`
            : `화염 숨결 대상자 + 장판 유도 x3 그리고 ${Driver.text(destination)}`,
        },
      ]
      equal(upstream.speech->Array.filter(({atMs}) => atMs >= 1000.0), speech)
      equal(
        updates
        ->Array.concat(alertViews(run.alerts))
        ->Array.flatMap(
          alert =>
            alert.dueMs < 1000.0 || alert.speechKey == None
              ? []
              : [{"atMs": alert.dueMs, "text": render(requiredSpeech(alert.speechKey))}],
        ),
        speech,
      )
      equal(run.failures, [])
      upstream.reset()
    },
  )
)

let eclipticScenario = async (language, castSeen) => {
  let prepared = await prepareEncounter(
    language,
    [],
    {id: "dt-raid-r11s", file: "ui/raidboss/data/07-dt/raid/r11s.ts", zoneId: 1325.0, job: "WHM"},
  )
  let {run, observe} = prepared
  run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  if castSeen {
    let cast = "20|2026-11-13T00:00:00.0000000+00:00|40000001|The Tyrant|B452|Ecliptic Stampede|E0000000||0.100|100|100|0|0|0123456789abcdef"
    observe(cast)->ignore
  }
  let events = [
    (100.0, Input.action("B452", {id: "40000001", name: "The Tyrant"}, None)),
    (
      200.0,
      "35|2026-11-13T00:00:00.2000000+00:00|40000010|Portal|10000001|Player|0000|0000|0039|00000000|0000|0000|0123456789abcdef",
    ),
    (
      300.0,
      "20|2026-11-13T00:00:00.3000000+00:00|40000001|The Tyrant|B45A|Four-way Fireball|E0000000||1.500|100|100|0|0|0123456789abcdef",
    ),
  ]
  let inputs = events
  for index in 0 to inputs->Array.length - 1 {
    let (atMs, line) = at(inputs, index)
    await advance(atMs -. now())
    observe(line)->ignore
  }
  await advance(0.0)
  prepared
}

[("en", true), ("ko", true), ("en", false), ("ko", false)]->Array.forEach(((language, castSeen)) =>
  verify(
    `compares R11S follow-up guidance in ${Driver.text(
        language,
      )} with transition cast=${Driver.text(castSeen)}`,
    async () => {
      let {upstream, run, i18n} = await eclipticScenario(language, castSeen)
      let sourceText =
        language == "en"
          ? `Intercardinal Line Stack, ${Driver.text(castSeen ? "Get behind" : "Be in Front")}`
          : `대각선 쉐어, ${Driver.text(castSeen ? "뒤로 가기" : "앞에 있기")}`
      equal(
        upstream.display,
        [{"atMs": 300.0, "text": sourceText, "severity": "alert", "durationMs": 3000.0}],
      )
      equal(upstream.speech, [{"atMs": 300.0, "text": sourceText}])
      equal(
        timelineFrame(run.session)->Option.flatMap(frame => frame.TimelineState.phaseId),
        Some("fight/charybdistopia-onward"),
      )
      partial(run.session.sharedState, {"phase": "ecliptic", "tethers": ["10000001"]})
      partial(
        alertViews(run.alerts),
        [
          {
            "messageKey": "fourWayBehind",
            "speechKey": "fourWayBehind",
            "dueMs": 300.0,
            "durationMs": 3000.0,
          },
        ],
      )
      partial(
        ContentRuntime.translate(i18n, "fourWayBehind", None),
        {
          "kind": "translated",
          "text": language == "en"
            ? "Intercardinal Line Stack, Get behind"
            : "대각선 쉐어, 뒤로 가기",
        },
      )
      equal(run.failures, [])
      upstream.reset()
    },
  )
)

["en", "ko"]->Array.forEach(language =>
  verify(
    `compares R8N onset and direction with the unmodified source runtime in ${language}`,
    async () => {
      let {upstream, run, i18n} = await prepare(
        language,
        [Replay.raw({"ID": 1073741825.0, "Heading": 0.0})],
      )
      await advance(2699.0)
      equal(upstream.display->Array.length, 1)
      equal(run.tick(2699.0).positionRequests, [])
      await advance(1.0)
      let request = run.request(Some(run.tick(2700.0)))
      run.reply(
        2700.0,
        request,
        PositionQuery.Positions({
          positions: [{actorId: "40000001", sampledAtMs: 2700.0, x: 100.0, y: 85.0, heading: 0.0}],
        }),
      )->ignore
      let rendered = alertViews(run.alerts)->Array.map(
        alert => {
          let result = ContentRuntime.translate(
            i18n,
            alert.messageKey,
            Some({language, values: ?alert.values}),
          )
          if translationKind(result) != "translated" {
            JsError.throwWithMessage("Missing translated callout")
          }
          {
            "atMs": alert.dueMs,
            "text": translationText(result),
            "severity": alert.severity,
            "durationMs": alert.durationMs,
          }
        },
      )
      equal(upstream.display->Array.map(({atMs}) => atMs), [0.0, 2700.0])
      equal(rendered, upstream.display)
      equal(upstream.display->Array.map(({durationMs}) => durationMs), [3000.0, 3000.0])
      let expectedSpeech =
        language == "en" ? ["(In Later)", "In N"] : ["(나중에 안)", "북 안"]
      equal(
        upstream.speech,
        expectedSpeech->Array.mapWithIndex(
          (text, index) => {"text": text, "atMs": index == 0 ? 0.0 : 2700.0},
        ),
      )
      equal(
        alertViews(run.alerts)->Array.map(({speechKey}) => speechKey),
        ["inLater", "inDirection"],
      )
      equal(
        upstream.speech,
        rendered->Array.map(item => {"atMs": item["atMs"], "text": item["text"]}),
      )
      upstream.reset()
    },
  )
)

[
  ("heading", [Replay.raw({"ID": 1073741825.0})], ["(In Later)", "In ???"]),
  ("actor", [], ["(In Later)", "In ???"]),
]->Array.forEach(((label, combatants, sourceTexts)) =>
  verify(`keeps justified advice when ${Driver.text(label)} evidence is missing`, async () => {
    let errors = silenceErrors()
    let {upstream, run} = await prepare("en", combatants)
    await advance(2700.0)
    partial(run.request(Some(run.tick(2700.0))), {"required": ["heading"], "expiresAtMs": 3700.0})
    run.tick(3700.0)->ignore
    equal(upstream.display->Array.map(({text}) => text), sourceTexts)
    Vitest.expect(errors)->calledTimes(label == "actor" ? 1 : 0)
    // Rangbot preserves the early advice when direction evidence is unavailable.
    partial(alertViews(run.alerts), [{"messageKey": "inLater", "dueMs": 0.0}])
    equal(alertViews(run.alerts)->Array.length, 1)
    equal(run.session.logRuleTasks, [])
    upstream.reset()
  })
)

[true, false]->Array.forEach(crossFirst =>
  verify(
    `Marble Dragon second rain mixed volley cross first=${Driver.text(crossFirst)}`,
    async () => {
      let {upstream, run, observe} = await prepareEncounter(
        "en",
        [],
        {
          id: "dt-eureka-occult-crescent-south-horn",
          file: "ui/raidboss/data/07-dt/eureka/occult_crescent_south_horn.ts",
          zoneId: 1252.0,
          job: "WHM",
        },
      )
      run.log(0.0, "SystemLogMessage 29:00:7DC:00:1452:00")->ignore
      let dragon: Input.actor = {id: "40000001", name: "Marble Dragon"}
      let cast = (id, x, y) =>
        `20|2026-11-13T00:00:00.0000000+00:00|40000001|Marble Dragon|${id}|Blizzard|E0000000||1.000|${x}|${y}|0|0|0123456789abcdef`
      await advance(30400.0)
      observe(Input.action("7687", dragon, None))->ignore
      await advance(41700.0)
      observe(Input.action("7687", dragon, None))->ignore
      await advance(17400.0)
      observe(cast("7602", "-353", "141"))->ignore
      await advance(1000.0)
      run.tick(now())->ignore
      await advance(2700.0)
      let circle = cast("7602", "-353", "141")
      let cross = cast("7614", "-321", "173")
      observe(crossFirst ? cross : circle)->ignore
      observe(crossFirst ? circle : cross)->ignore
      await advance(1000.0)
      run.tick(now())->ignore
      partial(
        upstream.display,
        [{"atMs": 90500.0, "text": "WSW"}, {"atMs": 94200.0, "text": "East/West"}],
      )
      let dodges = run.alerts->Array.filter(alert => alert.dueMs >= 90500.0)
      // Frozen discrepancy: the shared suppression window selects the first shape.
      let first = {"messageKey": "global.dirWSW", "dueMs": 90500.0}
      let second = {"messageKey": "marbleAxis.eastWest", "dueMs": 94200.0}
      partial(dodges, crossFirst ? [first, second] : [first])
      equal(run.failures, [])
      upstream.reset()
    },
  )
)
