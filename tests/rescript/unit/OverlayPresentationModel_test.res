module Model = OverlayModel
module Router = EncounterRouter
let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let sourceId = "presentation"
external sizes: SurfacePosition.surfaces<SurfacePosition.size> => Model.sizes = "%identity"
external opacity: SurfacePosition.surfaces<SurfaceGeometry.opacity> => Model.opacity = "%identity"
external instruction: Instruction.scene => Model.instruction = "%identity"
@new @scope("Intl") external numbers: string => Model.numberFormat = "NumberFormat"
@val @scope("JSON") external encode: 'value => string = "stringify"
@get external rows: OverlayPreview.frame => array<OverlayRows.item> = "timeline"
@get external title: OverlayPreview.frame => option<string> = "title"
@get
external status: OverlayPreview.frame => option<OverlayTimelineStatus.status> = "timelineStatus"
external choice: OverlayRows.item => Model.choice = "%identity"

let timeline = `timeline 2 "Raid title" {
    start "GameLog" code="0038" line="start"
    event "hit" 2 name="Attack" duration=2 icon="mechanic.raidwide"
    phase internal_phase {
        step main {
            enter "GameLog" code="0038" line="start"
            branch internal_branch open=1 close=4 {
                option internal_left {
                    when "GameLog" code="0038" line="left"
                    event left 1 name="Attack"
                }
                option internal_right {
                    when "GameLog" code="0038" line="right"
                    event right 1 name="Attack"
                }
            }
        }
    }
    phase internal_cycle {
        step main {
            enter "GameLog" code="0038" line="loop"
            loop internal_repeat start=0 every=5 count=3 {
                event pulse 1 name="Attack"
            }
        }
    }
}
`

let log = (state, sequence, elapsedMs, line) =>
  Router.router.step(
    state,
    Replay.raw({
      "kind": "log",
      "sourceId": sourceId,
      "sequence": sequence,
      "elapsedMs": elapsedMs,
      "imported": false,
      "line": "[12:00:00.000] " ++ line,
    }),
  ).state
let tick = (state: RoutedSession.state, elapsedMs) =>
  Router.router.step(
    state,
    Replay.raw({
      "kind": "tick",
      "sourceId": sourceId,
      "sequence": state.session.sequence->Option.mapOr(1.0, sequence => sequence +. 1.0),
      "elapsedMs": elapsedMs,
    }),
  ).state
let project = (state, alerts, locale, options) =>
  Model.create(Some(Router.timelineProjection(state)), alerts, locale, options)
let catalog = (en, ko) => ContentRuntime.createI18n("en", ContentCatalog.readCatalogs({en, ko}))
let setup = async (~secondRaid=false, ~authored=timeline, ()) => {
  let ui = await AppI18n.createI18n("en", None)
  let globalCatalog = await catalog(
    "[messages]\nwarning=\"Global warning\"",
    "[messages]\nwarning=\"공통 경고\"\n[timeline]\n\"^Attack$\"=\"두 번째 전투 공격\"",
  )
  let raidCatalog = await catalog(
    "[messages]\nwarning=\"Raid {{target}}\"\n[timeline]\n\"^Raid title$\"=\"Raid title\"\n\"^Attack$\"=\"Attack\"",
    "[messages]\nwarning=\"공격 {{target}}\"\n[timeline]\n\"^Raid title$\"=\"전투 제목\"\n\"^Attack$\"=\"전체 공격\"",
  )
  let zoneId = "86"
  let route = (id, encounter): Router.route => {id, encounter: Replay.raw(encounter)}
  let global = route("global", {"zoneId": zoneId})
  let raid = route("raid", {"zoneId": zoneId, "timeline": authored})
  let another = route("raid-two", {"zoneId": zoneId, "timeline": timeline})
  let routes = secondRaid ? [global, raid, another] : [global, raid]
  let initial = Router.router.create(routes, sourceId, None)
  let entered = log(initial, 1, 10000.0, "Territory 01:86:Example")
  let started = log(entered, 2, 10000.0, "ChatLog 00:0038::start")
  let state = tick(started, 10500.0)
  let locale: Model.locale = {
    uiLanguage: "en",
    contentLanguage: "ko",
    translate: I18nextRuntime.fixed(ui, "en"),
    numbers: numbers("en"),
    contentFor: id => id == Some("raid") ? raidCatalog : globalCatalog,
  }
  let options: Model.options = {
    surfaceSizes: sizes(SurfaceOptions.surfaceSize.defaults),
    surfaceOpacity: opacity(SurfaceOptions.surfaceOpacity.defaults),
    overlayTimeline: true,
    overlayAlerts: true,
    alertDurationMs: 4000.0,
    scale: 100.0,
    style: "dark",
    timelineDensity: "compact",
  }
  let alerts: Model.alerts = [
    {contentId: "global", dueMs: 10000.0, messageKey: "warning", instruction: None},
    {
      contentId: "raid",
      dueMs: 10000.0,
      durationMs: 1000.0,
      messageKey: "warning",
      values: dict{"target": ContentRuntime.Text("A")},
      severity: "alarm",
      icon: Stack,
      instruction: Some(instruction(Diagrams.diagram.grid3x3({column: 1, row: 1, north: Top}))),
    },
    {contentId: "raid", dueMs: 10000.0, messageKey: "absent", instruction: None},
  ]
  (state, alerts, locale, options, ui)
}
let choices = frame => rows(frame)->Array.filter(OverlayRows.isChoice)->Array.map(choice)
let entries = frame => rows(frame)->Array.filterMap(OverlayRows.entry)
let labels = (options: array<Model.optionRow>) =>
  options->Array.map(option => option.actions->Array.get(0)->Option.map(action => action.label))
let firstChoiceLabel = frame =>
  choices(frame)
  ->Array.get(0)
  ->Option.flatMap(choice => choice.options->Array.get(0))
  ->Option.map(option => option.label)
let startLoop = state => log(state, 4, 11000.0, "ChatLog 00:0038::loop")

Vitest.verifyAsync(
  "keeps interface and content languages independent and resolves each content catalog",
  async () => {
    let (state, alerts, locale, options, _) = await setup()
    let model = project(state, alerts, locale, options)
    partial(
      model.frame,
      {
        "title": "전투 제목",
        "elapsedMs": 500.0,
        "language": "en",
        "surfaceSizes": options.surfaceSizes,
        "surfaceOpacity": options.surfaceOpacity,
        "timelineVisible": true,
      },
    )
    partial(
      model.timeline,
      [{"label": "전체 공격", "lang": "ko", "remaining": "2", "remainingMs": 1500.0}],
    )
    equal(firstChoiceLabel(model.frame), Some("Possibility 1 · unconfirmed"))
    partial(
      model.frame,
      {
        "alerts": [
          Replay.raw({"text": "공통 경고", "remainingMs": 3500.0}),
          Replay.raw({
            "text": "공격 A",
            "remainingMs": 500.0,
            "severity": "alarm",
            "icon": "mechanic.stack",
            "instruction": {"reference": {"kind": "arena", "north": "top"}},
          }),
          Replay.raw({"text": "Missing translation: absent", "remainingMs": 3500.0}),
        ],
      },
    )
  },
)

Vitest.verifyAsync(
  "hides an empty timeline label only in the selected content language",
  async () => {
    let (state, _, locale, options, _) = await setup()
    let empty = await catalog("", "[timeline]\n\"^Attack$\"=\"\"")
    let korean = {...locale, contentFor: _ => empty}
    let hidden = project(state, [], korean, options)
    equal(hidden.timeline, [])
    equal(rows(hidden.frame), [])
    let english = project(state, [], {...korean, contentLanguage: "en"}, options)
    partial(english.timeline, [{"label": "Attack", "remainingMs": 1500.0}])
    equal(entries(english.frame)->Array.some(row => row.label == "Attack"), true)
  },
)

Vitest.verifyAsync(
  "hides only game output while keeping diagnostics and their translation failures",
  async () => {
    let (state, alerts, locale, options, _) = await setup()
    let model = project(
      state,
      alerts,
      locale,
      {
        ...options,
        overlayTimeline: false,
        overlayAlerts: false,
        scale: 150.0,
        style: "light",
      },
    )
    partial(model.frame, {"timeline": [], "alerts": [], "scale": 150.0, "style": "light"})
    equal(model.timeline->Array.length, 1)
    equal(model.alerts->Array.length, 3)
    partial(at(model.alerts, 2).translation, {"kind": "missing", "key": "absent"})
  },
)

Vitest.verifyAsync(
  "keeps active event names in the content language and retains exact combat timing",
  async () => {
    let (state, _, locale, options, _) = await setup()
    let model = project(tick(state, 13000.0), [], locale, options)
    partial(
      model.timeline,
      [{"label": "전체 공격", "lang": "ko", "progress": 0.5, "remainingMs": 1000.0}],
    )
    let event =
      entries(model.frame)->Array.find(row => row.kind == Some("event") && row.active == Some(true))
    partial(
      event,
      {"kind": "event", "label": "전체 공격", "active": true, "remainingMs": 1000.0},
    )
  },
)

Vitest.verifyAsync(
  "projects new languages without mutating the checkpoint or a previous model",
  async () => {
    let (state, alerts, locale, options, ui) = await setup()
    let before = encode(state)
    let first = project(state, alerts, locale, options)
    let second = project(
      state,
      alerts,
      {
        ...locale,
        contentLanguage: "en",
        uiLanguage: "ko",
        translate: I18nextRuntime.fixed(ui, "ko"),
        numbers: numbers("ko"),
      },
      options,
    )
    partial(second.frame, {"title": "Raid title", "language": "ko"})
    equal(firstChoiceLabel(second.frame), Some("경로 1 · 미확정"))
    equal(title(first.frame), Some("전투 제목"))
    equal(encode(state), before)
  },
)

Vitest.verifyAsync(
  "retains the same localized hit through a loop boundary in live ticks and replay",
  async () => {
    let (state, _, locale, options, _) = await setup(
      ~authored=timeline->String.replace("pulse 1", "pulse 4.9"),
      (),
    )
    let cycle = startLoop(state)
    let hit = tick(cycle, 15900.0)
    let id =
      entries(project(hit, [], locale, options).frame)
      ->Array.find(row => row.kind == Some("event") && row.remainingMs == Some(0.0))
      ->Option.flatMap(row => row.id)
    equal(id->Option.isSome, true)
    let live = project(tick(hit, 16000.0), [], locale, options)
    let replay = project(cycle, [], locale, {...options, timelineAtMs: 16000.0})
    let expected = Dict.make()
    expected->Dict.set(
      id->Option.getOrThrow,
      {OverlayTimelineStatus.age: 100.0, label: "전체 공격"},
    )
    [live, replay]->Array.forEach(model =>
      equal(status(model.frame)->Option.map(status => status.completed), Some(expected))
    )
  },
)

Vitest.verifyAsync(
  "shows the loop iteration as a number without exposing internal phase names",
  async () => {
    let (state, _, locale, options, _) = await setup()
    let model = project(tick(startLoop(state), 16000.0), [], locale, options)
    let rows = entries(model.frame)
    equal(rows->Array.some(row => row.kind == Some("loop") && row.label == "Repeat 2 / 3"), true)
    equal(rows->Array.some(row => row.label->String.includes("internal_")), false)
  },
)

Vitest.verifyAsync("returns an empty presentation before a source is connected", async () => {
  let (_, _, locale, options, _) = await setup()
  let model = Model.create(None, [], locale, options)
  partial(model, {"alerts": [], "timeline": [], "frame": {"alerts": [], "timeline": []}})
  equal(title(model.frame), None)
})

Vitest.verifyAsync(
  "derives countdowns from the original deadline independently of display duration",
  async () => {
    let (state, alerts, locale, options, _) = await setup()
    let alert = {...at(alerts, 0), durationMs: 10000.0, countdownMs: 5100.0}
    let initial = project(state, [alert], locale, options)
    let later = project(tick(state, 16000.0), [alert], locale, options)
    partial(
      initial.frame,
      {
        "alerts": [
          {"text": "공통 경고", "countdownRemainingMs": 4600.0, "remainingMs": 9500.0},
        ],
      },
    )
    partial(
      later.frame,
      {
        "alerts": [
          {"text": "공통 경고", "countdownRemainingMs": -900.0, "remainingMs": 4000.0},
        ],
      },
    )
    partial(at(initial.alerts, 0).translation, {"text": "공통 경고"})
  },
)

Vitest.verifyAsync(
  "keeps coinciding choice executions and their translations separate across encounters",
  async () => {
    let (state, _, locale, options, _) = await setup(~secondRaid=true, ())
    let shown = choices(project(state, [], locale, options).frame)
    equal(shown->Array.map(choice => choice.id)->Set.fromArray->Set.size, 2)
    equal(
      shown->Array.map(choice => labels(choice.options)),
      [
        [Some("전체 공격"), Some("전체 공격")],
        [Some("두 번째 전투 공격"), Some("두 번째 전투 공격")],
      ],
    )
  },
)

Vitest.verifyAsync(
  "links a confirmed branch to its visible lane even when another lane has the same label",
  async () => {
    let (state, _, locale, options, _) = await setup()
    let before = project(state, [], locale, options).frame
    let lanes = choices(before)->Array.get(0)->Option.mapOr([], choice => choice.options)
    let selected = log(tick(state, 11100.0), 5, 11200.0, "ChatLog 00:0038::right")
    let after = project(selected, [], locale, options).frame
    equal(labels(lanes), [Some("전체 공격"), Some("전체 공격")])
    let confirmed = lanes->Array.get(1)->Option.flatMap(option => option.confirmationKey)
    equal(confirmed->Option.isSome, true)
    let signal =
      status(after)->Option.flatMap(status =>
        status.signals->Array.find(signal => signal.label == "Path 2 confirmed")
      )
    partial(
      signal,
      {"label": "Path 2 confirmed", "icon": "structure.selected", "confirmedOption": confirmed},
    )
  },
)

Vitest.verifyAsync(
  "labels the mechanic audience and emphasizes the row when the observed local role matches",
  async () => {
    let authored =
      timeline->String.replace(
        "icon=\"mechanic.raidwide\"",
        "icon=\"mechanic.raidwide\" audience=tank",
      )
    let (state, _, locale, options, _) = await setup(~authored, ())
    let mechanic = current =>
      entries(project(current, [], locale, options).frame)->Array.find(row =>
        row.kind == Some("event") && row.label == "전체 공격 · 탱커"
      )
    partial(mechanic(state), {"importance": None})
    let player = log(state, 4, 10550.0, "ChangePrimaryPlayer 02:10000001:Player")
    let tank = log(
      player,
      5,
      10600.0,
      "PlayerStats 0C:21:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:DEADBEEF",
    )
    partial(mechanic(tank), {"importance": "high", "remainingMs": 1400.0})
  },
)
