module Demo = SummerfordDemo
let view = state => EncounterRouter.router.timeline(state, None)
let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
@get external eventId: RoutedTimeline.displayRow => option<string> = "eventId"
@get external kind: RoutedTimeline.displayRow => string = "kind"
@get external instruction: AlertPresentation.alert => option<Instruction.scene> = "instruction"
external frame: SessionTimelineCues.frame => TimelineState.frame = "%identity"
external sceneName: SummerfordScenario.scene => string = "%identity"
let hasRow = (state, name) => view(state).display->Array.some(row => kind(row) == name)

Vitest.verifyAsync(
  "reports actual branch and loop transitions independently of the predicted rows",
  async () => {
    let ui = await AppI18n.createI18n("en", None)
    let demo = Demo.summerfordDemo.create(Loop)
    let signals = time => {
      let {state} = demo.advance(time)
      let timeline = OverlayTimelineStatus.timelineStatus(
        Some(view(state)),
        I18nextRuntime.fixed(ui, "en"),
        (_, name) => name,
        "en",
        (item: OverlayTimelineStatus.completedEvent) => item.name,
      )
      timeline.timelineStatus->Option.mapOr([], status =>
        status.signals->Array.map(signal => signal.label)
      )
    }
    equal(signals(4500.0)->Array.includes("Left route confirmed"), true)
    equal(signals(7000.0)->Array.includes("Merge"), true)
    equal(signals(11000.0)->Array.includes("Repeat 1 / 3"), true)
    equal(signals(12000.0)->Array.includes("Repeat 2 / 3"), true)
    equal(signals(14000.0)->Array.includes("Repeat ended"), true)
  },
)

Vitest.verify("expires missed branch previews while retaining the shared fight timeline", () => {
  let demo = Demo.summerfordDemo.create(Unselected)
  let before = demo.advance(3000.0)
  let after = demo.advance(9500.0)
  equal(hasRow(before.state, "choice"), true)
  let display = view(after.state).display
  equal(display->Array.filter(row => kind(row) != "event"), [])
  equal(
    display->Array.some(row => kind(row) == "event" && eventId(row) == Some("trainingRaidwide")),
    true,
  )
  let status =
    after.state.sessions
    ->Array.get(0)
    ->Option.flatMap(active => active.session.structured)
    ->Option.flatMap(structured => frame(structured.frame).branches->Array.get(0))
    ->Option.map(branch => branch.status)
  equal(status, Some(BranchWindow.Unresolved))
})

Vitest.verify(
  "finishes loops and produces consecutive speech through real encounter triggers",
  () => {
    let demo = Demo.summerfordDemo.create(Speech)
    let speech = demo.advance(3000.0)
    let loop = demo.advance(11000.0)
    let after = demo.advance(17000.0)
    let spoken = speech.announcements->Array.filterMap(AlertPresentation.speechKey)
    equal(spoken->Array.includes("stackSpeech"), true)
    equal(spoken->Array.includes("spreadSpeech"), true)
    equal(hasRow(loop.state, "loop"), true)
    equal(hasRow(after.state, "loop"), false)
    equal(demo.advance(17000.0).announcements, [])
  },
)

Vitest.verify("replaces each diagram with the next one in the training sequence", () => {
  let demo = Demo.summerfordDemo.create(Diagrams)
  let grid = demo.advance(Demo.summerfordDemo.checkpoint(Diagrams))
  partial(
    grid.alerts,
    [
      {
        "messageKey": "gridDiagram",
        "instruction": {"reference": {"kind": "arena", "north": "right"}},
      },
    ],
  )
  equal(
    at(grid.alerts, 0)->instruction->Option.map(scene => scene.elements->Array.length),
    Some(12),
  )
  partial(
    demo.advance(22000.0).alerts,
    [
      {
        "messageKey": "sectorDiagram",
        "instruction": {
          "reference": {"kind": "arena", "north": "top"},
          "elements": [{"kind": "sector", "role": "danger"}, {"kind": "marker", "role": "safe"}],
        },
      },
    ],
  )
  // The expected elements deliberately check their own fields, since wire entries vary by kind.
  partial(
    demo.advance(26000.0).alerts,
    [
      {
        "messageKey": "pathDiagram",
        "instruction": {
          "reference": {"kind": "screen"},
          "elements": [
            Replay.raw({"kind": "marker"}),
            Replay.raw({"kind": "path"}),
            Replay.raw({"kind": "marker", "label": "A"}),
          ],
        },
      },
    ],
  )
})

Demo.summerfordDemo.scenes->Array.forEach(scene =>
  Vitest.verify(
    "finishes " ++ sceneName(scene) ++ " training and clears its pending engine work",
    () => {
      let demo = Demo.summerfordDemo.create(scene)
      let completion = demo.advance(28000.0)
      let finished = demo.advance(Demo.summerfordDemo.durationMs)
      let announced =
        completion.announcements->Array.find(
          alert => AlertPresentation.messageKey(alert) == "trainingComplete",
        )
      partial(announced, {"messageKey": "trainingComplete", "sound": "powerUp"})
      equal(
        finished.state.session.structured->Option.map(state => frame(state.frame).running),
        Some(false),
      )
      equal(view(finished.state).display, [])
      equal(finished.alerts, [])
      equal(finished.state.session.logRuleTasks, [])
      equal(demo.advance(Demo.summerfordDemo.durationMs).announcements, [])
    },
  )
)
