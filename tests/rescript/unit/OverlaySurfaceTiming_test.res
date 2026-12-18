module F = OverlayFixture
let plan = F.plan
let equal = LogTest.equal
let partial = EncounterScenario.partial
let different = EncounterTimelineScenario.different
let alert = {...F.textAlert("Move"), remainingMs: 2000.0}
let frame = {...F.blank, alerts: [alert]}
@send external close: (Vitest.matcher, float, int) => unit = "toBeCloseTo"
let near = (actual, expected) => Vitest.expect(actual)->close(expected, 2)

Vitest.verify("carries small scheduling delays forward without replaying missed frames", () => {
  let first = OverlayClock.nextTimelineFrame(0.0, 60.0, None)
  let second = OverlayClock.nextTimelineFrame(first +. 2.0, 60.0, Some(first))
  near(second, 33.33)
  near(OverlayClock.nextTimelineFrame(second +. 4.0, 60.0, Some(second)), 50.0)
  near(OverlayClock.nextTimelineFrame(115.0, 60.0, Some(second)), 131.67)
  near(OverlayClock.nextTimelineFrame(130.0, 30.0, Some(140.0)), 163.33)
})

Vitest.verify("keeps an alert image stable until its membership or visible content changes", () => {
  let initial = plan(Alerts, frame, 0.0, false)
  let later = plan(
    Alerts,
    {...frame, elapsedMs: 500.0, alerts: [{...alert, remainingMs: 1500.0}]},
    0.0,
    false,
  )
  let expired = plan(Alerts, frame, 2000.0, false)
  equal(later.key, initial.key)
  equal(initial.nextChangeMs, Some(2000.0))
  equal(later.nextChangeMs, Some(1500.0))
  equal(expired.empty, true)
  different(expired.key, initial.key)
  different(plan(Alerts, {...frame, alerts: [F.textAlert("Stack")]}, 0.0, false).key, initial.key)
})

Vitest.verify(
  "sleeps for empty and positioning surfaces while retaining timeline animation",
  () => {
    partial(
      plan(Timeline, frame, 0.0, false),
      {"empty": true, "animated": false, "refreshMs": Float.Constants.positiveInfinity},
    )
    let visible = {
      ...frame,
      timeline: [F.event({label: "Hit", remaining: "", remainingMs: 3000.0})],
    }
    equal(plan(Timeline, visible, 0.0, false).animated, true)
    equal(plan(Timeline, visible, 0.0, true).animated, false)
    equal(plan(Alerts, frame, 0.0, true).nextChangeMs, None)
    equal(plan(Alerts, frame, 0.0, false).refreshMs, 1000.0)
  },
)

Vitest.verify("refreshes paused training without animating or expiring the short sample", () => {
  let paused = {...frame, playback: {sampledAtMs: 0.0, positionMs: 0.0, playing: false}}
  partial(plan(Alerts, paused, 0.0, true), {"animated": false, "refreshMs": 1000.0})
  equal(plan(Alerts, frame, 0.0, true).refreshMs, Float.Constants.positiveInfinity)
})

Vitest.verify("keeps a title-only timeline alive while a hidden timeline sleeps", () => {
  let titled = {...frame, title: "Fight", elapsedMs: 30000.0}
  partial(
    plan(Timeline, titled, 0.0, false),
    {"empty": false, "animated": false, "refreshMs": 1000.0, "nextChangeMs": 1000.0},
  )
  partial(
    plan(Timeline, {...titled, timelineVisible: false}, 0.0, false),
    {"empty": true, "animated": false, "refreshMs": Float.Constants.positiveInfinity},
  )
})

Vitest.verify("ignores sub-second input changes for idle whole-second countdowns", () => {
  let remaining = (remainingMs, relative) =>
    plan(
      Timeline,
      {...frame, timeline: [F.event({label: "Later", remaining: "", remainingMs, relative})]},
      0.0,
      false,
    )
  let initial = remaining(25000.0, false)
  partial(
    remaining(24100.0, false),
    {"key": initial.key, "rowKey": initial.rowKey, "nextChangeMs": 100.0},
  )
  different(remaining(24000.0, false).key, initial.key)
  different(remaining(24100.0, true).rowKey, remaining(25000.0, true).rowKey)
})

Vitest.verify("redraws a countdown at tenths while static alerts keep sleeping", () => {
  let timed = {...frame, alerts: [{...alert, remainingMs: 8000.0, countdownRemainingMs: 5100.0}]}
  let initial = plan(Alerts, timed, 0.0, false)
  partial(initial, {"animated": false, "nextChangeMs": 100.0})
  equal(plan(Alerts, timed, 20.0, false).key, initial.key)
  different(plan(Alerts, timed, 100.0, false).key, initial.key)
  equal(plan(Alerts, timed, 6000.0, false).nextChangeMs, Some(2000.0))
  equal(plan(Alerts, timed, 0.0, true).nextChangeMs, None)
})

Vitest.verify("animates the full 29.7 second cast independently of the upcoming bar range", () => {
  let cast: OverlayRows.row = {
    label: "Mijin Gakure",
    remaining: "",
    active: true,
    durationMs: 29700.0,
    remainingMs: 29700.0,
  }
  let scene = {...frame, timeline: [F.event(cast)]}
  [0.0, 10000.0, 14700.0, 29699.0]->Array.forEach(age =>
    equal(plan(Timeline, scene, age, false).animated, true)
  )
  equal(plan(Timeline, scene, 29700.0, false).animated, false)
  equal(
    plan(Timeline, {...scene, timeline: [F.event({...cast, active: false})]}, 0.0, false).animated,
    false,
  )
})

[60, 90, 120, 144, 165, 240]->Array.forEach(hz =>
  Vitest.verify(
    "carries the preview deadline across " ++ Int.toString(hz) ++ " Hz refreshes",
    () => {
      [30, 60]->Array.forEach(
        fps => {
          let deadline = ref(None)
          let paints = ref(0)
          for index in 0 to hz * 10 - 1 {
            let now = Int.toFloat(index * 1000) /. Int.toFloat(hz)
            OverlayClock.previewDeadline(now, Int.toFloat(fps), deadline.contents)->Option.forEach(
              next => {
                deadline := Some(next)
                paints := paints.contents + 1
              },
            )
          }
          equal(paints.contents, fps * 10)
        },
      )
    },
  )
)

Vitest.verify("wakes when a scheduled route switches to tenths without a progress bar", () => {
  let scene = {
    ...frame,
    timeline: [
      F.event({
        route: "unresolved",
        originBasis: "scheduled",
        remainingMs: 10000.0,
        label: "Move",
        remaining: "",
      }),
    ],
  }
  let exact = plan(Timeline, scene, 0.0, false)
  partial(exact, {"animated": false, "nextChangeMs": 1.0})
  let below = plan(Timeline, scene, 1.0, false)
  different(below.key, exact.key)
  equal(below.nextChangeMs, Some(50.0))
  different(plan(Timeline, scene, 51.0, false).key, below.key)
})
