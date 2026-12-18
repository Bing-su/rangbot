open TimelineScenario
let at = EncounterScenario.at
let sourcePath = "synthetic.txt"
let input = (path, source): StaticSource.source => {path, source}
let triggerSource = input("synthetic.ts", "const t = { triggers: [] };")
let options: TimelineLowering.options = {title: "Synthetic", start: "sync-0", wipe: "reset-0"}
let source = `hideall "--Reset--"
hideall "--sync--"
0 "--Reset--" ActorControl { command: "4000000F" } window 0,100000 jump 0
0 "--sync--" InCombat { inGameCombat: "1" } window 0,1
1 "Opening" Ability { id: "OPEN" }
10 label "repeat"
10 "Head" Ability { id: "HEAD", source: "Boss" }
14 "Follow" Ability { id: "FOLLOW", source: "Boss" } window 1,1
20 "Head" Ability { id: "HEAD", source: "Boss" } forcejump "repeat"`
let parse = text => TimelineParser.parseTimeline(input(sourcePath, text))
let convert = text =>
  TimelineRenderer.convertTimeline(input(sourcePath, text), triggerSource, options)
let advance = TimelineScenario.input
let signal = (kind, fields): TimelineSignal.observation => {kind, fields}
let combat = signal("InCombat", dict{"inGameCombat": "1"})
let wipe = signal("ActorControl", dict{"command": "4000000F"})
let start = () => read(convert(source).kdl)->initial->advance(0.0, [combat])
let contains = ImporterTestIo.contains
let parser = (title, run) => Vitest.verify("generic cactbot timeline parsing " ++ title, run)
let lowering = (title, run) => Vitest.verify("generic control-flow lowering " ++ title, run)
let converted = (title, run) => Vitest.verify("converted loop execution " ++ title, run)

parser(
  "preserves quoted hashes, JSON5 fields, arrays, durations, windows and disabled syncs",
  () => {
    let result = parse(
      "hideall \"Hidden#name\"\n1 \"Hidden#name\" Ability { id: ['A', 'B'], source: \"Boss#{x}\" } duration 2.5 window 1,3\n2 \"Prediction\" #Ability { id: \"DISABLED\" }",
    )
    equal(result.diagnostics, [])
    partial(
      at(result.rows, 1),
      {
        "kind": "event",
        "name": "Hidden#name",
        "atMs": 1000.0,
        "visible": false,
        "durationMs": 2500.0,
        "beforeMs": 1000.0,
        "afterMs": 3000.0,
        "signal": {"fields": {"id": ["A", "B"], "source": ["Boss#{x}"]}},
      },
    )
    partial(at(result.rows, 2), {"kind": "event", "signal": None})
  },
)

parser("interprets shorthand windows as total width, not half-width", () => {
  partial(
    at(parse("1 \"Hit\" Ability { id: \"A\" } window 5").rows, 0),
    {"beforeMs": 2500.0, "afterMs": 2500.0},
  )
  contains(
    at(parse("1 \"Hit\" Ability { id: \"A\" } window 0.1").diagnostics, 0).reason,
    "half-widths",
  )
})

[
  ("1.01 \"Hit\"", "tenths"),
  ("1 \"Hit\" sync /.*legacy.*/", "legacy sync"),
  ("1 \"Hit\" Ability { id: \"A\", id: \"B\" }", "Duplicate object"),
  ("1 \"Hit\" Ability { id: }", "Expression expected"),
  ("1 \"Hit\" duration 1 duration 2", "Duplicate timeline command"),
  ("1 \"Hit\" window 1,2", "require a sync object"),
  ("1 \"Hit\" forcejump 0", "require a sync object"),
  ("1 \"Hit\" Ability { id: \"A\"", "Unterminated sync object"),
  (`1 "Hit" Ability { id: "TODO" }`, "Placeholder sync ID"),
  (`1 "--sync--" StartsUsing { id: ["8AD4", "TODO"] }`, "Placeholder sync ID"),
  ("unknown command", "tenths"),
]->Array.forEach(((text, reason)) =>
  parser("documents the unsupported input " ++ text, () => {
    let result = parse(text ++ "\n2 \"Kept\"")
    let diagnostic = at(result.diagnostics, 0)
    partial(diagnostic, {"path": sourcePath, "line": 1})
    contains(diagnostic.reason, reason)
    contains(diagnostic.implementation, "canonical signal")
    equal(result.rows->Array.length, 1)
  })
)
parser("emits no playable document after even one unsupported active line", () =>
  rejects(() => convert(source ++ "\nunknown command"), Message("Implementation:"))
)

lowering("infers only unique explicit combat/reset lifecycle signals", () => {
  let inferred = TimelineLowering.lowerTimeline(parse(source), {title: "Automatic"})
  equal(inferred.diagnostics, [])
  partial(inferred.timeline, {"start": {"id": "sync-0"}, "wipe": {"id": "reset-0"}})
  let ambiguous = parse(`hideall "First"
hideall "Second"
0 "First" InCombat { inGameCombat: "1" } window 0,1
0 "Second" InCombat { inGameCombat: "1" } window 0,1
2 "Hit"`)
  equal(TimelineLowering.lowerTimeline(ambiguous, {title: "Ambiguous"}).timeline, None)
  equal(
    TimelineLowering.lowerTimeline(ambiguous, {title: "Selected", start: "first-0"}).diagnostics,
    [],
  )
})

lowering("rejects order-dependent translated labels before producing generated artifacts", () => {
  let localized = input(
    "localized.ts",
    "const t = { triggers: [], timelineReplace: [{ locale: 'ko', replaceText: { 'Opening': '새 Head', 'Head': '머리' } }] };",
  )
  rejects(
    () => TimelineRenderer.convertTimeline(input(sourcePath, source), localized, options),
    Message("Conflicting timeline translations in ko"),
  )
})
lowering("translates names used only by the wipe signal and resets from either log locale", () => {
  let generated = TimelineRenderer.convertTimeline(
    input(
      sourcePath,
      `hideall "--Reset--"
hideall "--sync--"
0 "--Reset--" Ability { id: "RESET", source: "Reset Boss" } window 0,100000 jump 0
0 "--sync--" InCombat { inGameCombat: "1" } window 0,1
1 "Opening" Ability { id: "OPEN" }`,
    ),
    input(
      "localized.ts",
      "const t = { triggers: [], timelineReplace: [{ locale: 'ko', replaceSync: { 'Reset Boss': '초기화 보스' } }] };",
    ),
    options,
  )
  let korean = ContentCatalog.read(generated.korean)
  let catalogs = [ContentCatalog.read(generated.english), korean]
  let document = TimelineDocument.read(
    Compiled(TimelineTranslations.resolveTimelineTranslations(generated.kdl, catalogs)),
  )
  equal(korean.names->Dict.get("Reset Boss"), Some(ContentCatalog.Text("초기화 보스")))
  ["Reset Boss", "초기화 보스"]->Array.forEach(boss => {
    let started = initial(document)->advance(0.0, [combat])
    let wiped = started->advance(1000.0, [signal("Ability", dict{"id": "RESET", "source": boss})])
    equal(wiped.running, false)
    equal(wiped.cleared, true)
  })
})

lowering(
  "uses compact scalar conditions and omits default windows without changing parsed bounds",
  () => {
    let generated = convert(source)
    let parsed = read(generated.kdl)
    contains(generated.kdl, "start \"InCombat\" inGameCombat=\"1\"")
    contains(generated.kdl, "wipe \"ActorControl\" command=\"4000000F\"")
    contains(generated.kdl, "enter \"InCombat\" inGameCombat=\"1\"")
    equal(generated.kdl->String.includes("before=2.5 after=2.5"), false)
    contains(generated.kdl, "sync \"InCombat\" before=0.0 after=1.0")
    contains(generated.kdl, "sync \"Ability\" id=\"OPEN\"")
    let phase = at(phases(parsed), 0)
    let loop = at(phase.loops, 0)
    let event = at(loop.loopEvents, 0)
    partial(at(event.syncs, 0), {"beforeMs": 2500.0, "afterMs": 2500.0})
  },
)

lowering(
  "lowers a reviewed terminal loop using a quiet seam before its complete head window",
  () => {
    let lowered = TimelineLowering.lowerTimeline(parse(source), options)
    equal(lowered.diagnostics, [])
    let plan = lowered.timeline->Option.getOrThrow
    partial(
      plan.loop,
      {
        "startMs": 7400.0,
        "everyMs": 10000.0,
        "head": {"id": "head-100"},
        "terminal": {"id": "head-200"},
      },
    )
    equal(plan.opening->Array.map(event => event.TimelineParser.id), ["sync-0", "opening-10"])
    contains(convert(source).kdl, "loop \"cycle\" start=7.4 every=10.0")
  },
)

[
  (
    source->String.replace("forcejump \"repeat\"", "jump \"repeat\""),
    "terminal forced backward jump",
  ),
  (
    source->String.replace("forcejump \"repeat\"", "forcejump \"missing\""),
    "terminal forced backward jump",
  ),
  (source->String.replace("14 \"Follow\"", "19.5 \"Follow\""), "quiet iteration seam"),
  (source->String.replace("window 1,1", "duration 4 window 1,1"), "quiet iteration seam"),
  (source->String.replace("20 \"Head\"", "20 \"Different\""), "equivalent destination"),
  (
    source->String.replace("10 label \"repeat\"", "9 label \"repeat\"\n10 label \"repeat\""),
    "equivalent destination",
  ),
]->Array.forEach(((text, reason)) =>
  lowering("rejects unsupported flow instead of clipping it: " ++ text, () => {
    let result = TimelineLowering.lowerTimeline(parse(text), options)
    equal(result.timeline, None)
    let diagnostic = at(result.diagnostics, 0)
    contains(diagnostic.reason, reason)
    equal(diagnostic.implementation->String.length > 0, true)
  })
)

lowering("supports a different encounter without loops through the same converter", () => {
  let straight = "hideall \"Start\"\n0 \"Start\" InCombat { inGameCombat: \"1\" } window 0,1\n2 \"Other hit\" Ability { id: \"A[12]\", source: \"Another\" }"
  let result = TimelineRenderer.convertTimeline(
    input("other.txt", straight),
    triggerSource,
    {title: "Other", start: "start-0"},
  )
  equal(result.kdl->String.includes("loop "), false)
  contains(result.kdl, "regex \"id\" \"A[12]\"")
  equal(at(phases(read(result.kdl)), 0).events->Array.length, 2)
})
lowering("rejects unavailable canonical fields with an implementation method", () =>
  rejects(
    () => convert(source->String.replace("id: \"OPEN\"", "id: \"OPEN\", inventedField: \"value\"")),
    Message("Implement the canonical parser/producer fields"),
  )
)

["10", "100000"]->Array.forEach(window =>
  converted("preserves reset intent beyond the artificial source window " ++ window, () => {
    let text = `hideall "--Reset--"
hideall "--sync--"
0 "--Reset--" ActorControl { command: "4000000F" } window 0,${window} jump 0
0 "--sync--" InCombat { inGameCombat: "1" } window 0,1
1 "Hit"`
    let active = read(convert(text).kdl)->initial->advance(0.0, [combat])
    let wiped = active->advance(100000001.0, [wipe])
    equal(wiped.running, false)
    equal(wiped.clocks, [])
  })
)
let head = "fight/main/loop/cycle/head-100"
let follow = "fight/main/loop/cycle/follow-140"
let ofEvent = (cues: array<TimelineState.cue>, id) =>
  cues->Array.filter(cue => cue.TimelineState.eventId == id)
let dueTimes = (cues: array<TimelineState.cue>) => cues->Array.map(cue => cue.TimelineState.dueMs)
converted(
  "predicts repeated heads and follow-ups without terminal duplicates on sparse ticks",
  () => {
    let frame = start()->advance(34000.0, [])
    let heads = ofEvent(frame.cues, head)
    equal(dueTimes(heads), [10000.0, 20000.0, 30000.0])
    equal(heads->Array.map(cue => cue.occurrenceId)->Set.fromArray->Set.size, 3)
    equal(ofEvent(frame.cues, follow)->dueTimes, [14000.0, 24000.0, 34000.0])
    equal(frame.diagnostics, [])
  },
)

[
  (17500.0, 21500.0),
  (22499.0, 26499.0),
  (22500.0, 24000.0),
  (17400.0, 24000.0),
  (22600.0, 24000.0),
]->Array.forEach(((atMs, expected)) =>
  converted("handles the repeat sync window at " ++ EncounterDriver.text(atMs), () => {
    let corrected =
      start()->advance(atMs, [signal("Ability", dict{"id": "HEAD", "source": "Boss"})])
    let next = corrected->advance(27000.0, [])
    let follows = ofEvent(corrected.cues->Array.concat(next.cues), follow)
    equal(follows->Array.at(-1)->Option.map(cue => cue.dueMs), Some(expected))
    equal(corrected.diagnostics, [])
    equal(next.diagnostics, [])
  })
)

converted("clears every clock on wipe and waits for a fresh start", () => {
  let wiped = start()->advance(15000.0, [wipe])
  let idle = wiped->advance(40000.0, [])
  let restarted = idle->advance(41000.0, [combat])
  equal(wiped.running, false)
  equal(idle.cues, [])
  let next = restarted->advance(51000.0, [])
  equal(ofEvent(next.cues, head)->dueTimes, [51000.0])
})
