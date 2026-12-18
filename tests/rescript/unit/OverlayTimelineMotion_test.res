module F = OverlayFixture
module Motion = OverlayTimelineMotion
let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
@val @scope("Number") external infinity: float = "POSITIVE_INFINITY"
@send external greaterThan: (Vitest.matcher, float) => unit = "toBeGreaterThan"
@send external lessThan: (Vitest.matcher, float) => unit = "toBeLessThan"

let canvas = () =>
  RecordingOverlayCanvas.canvas({"width": 380, "height": 440, "getContext": () => Null.null})
let status: OverlayTimelineStatus.status = {
  phase: None,
  nowLabel: "Now",
  gapLabel: "· {time} s ·",
  clockKey: "fight",
  originMs: Some(0.0),
  synchronizationLabel: "Resynchronized {time} s",
  completed: dict{},
  signals: [],
}
let frame: F.frame = {
  ...F.blank,
  timelineKey: "training",
  timelineStatus: status,
  surfaceSizes: {alerts: {width: 480.0, height: 420.0}, timeline: {width: 380.0, height: 440.0}},
  surfaceOpacity: {
    alerts: {background: 100.0, content: 100.0},
    timeline: {background: 100.0, content: 100.0},
  },
  style: Dark,
}
let row = (entry, ~top=90.0, ()): TimelineChoiceLayout.row => {entry, top, height: 28.0, ordinal: 0}
let animate = (canvas, frame, rows, ~width=380.0, ~pastSlots=?, ()) => {
  let planned = Motion.planMotion(canvas, F.preview(frame), rows, width, pastSlots, None)
  planned.commit()
  planned
}
let recordingTimeline = (~structure=true, ()) => {
  let canvas = canvas()
  (rows, at, ~signals=[], ~motion=TimelinePreferences.Smooth, ()) =>
    animate(
      canvas,
      {
        ...frame,
        timelineStatus: {...status, signals},
        timelineOptions: {...TimelinePreferences.timelineOptions.defaults, motion, structure},
        renderAtMs: at,
      },
      rows,
      (),
    ).rows
}
let find = (rows, id) =>
  rows->Array.find((row: OverlayRowMotion.shownRow) => row.entry.id == Some(id))

Vitest.verify("discards motion from a superseded frame before paint", () => {
  let canvas = canvas()
  let entry = {...F.row("Hit"), id: "one"}
  let plan = (at, top) =>
    Motion.planMotion(
      canvas,
      F.preview({...frame, renderAtMs: at}),
      [row(entry, ~top, ())],
      380.0,
      None,
      None,
    )
  plan(0.0, 90.0).commit()
  plan(100.0, 160.0)->ignore
  equal(plan(600.0, 90.0).rows->Array.get(0)->Option.map(row => row.top), Some(90.0))
})

[true, false]->Array.forEach(structure =>
  Vitest.verify(
    "expands from the confirmed lane with structure set to " ++ (structure ? "true" : "false"),
    () => {
      let render = recordingTimeline(~structure, ())
      let forecast = {
        ...F.row("Move"),
        remainingMs: 6400.0,
        kind: "event",
        route: "unresolved",
        transitionId: "move",
      }
      let confirmed = {...forecast, id: "actual", route: "selected", remainingMs: 5700.0}
      let signal: OverlayRowMotion.signal = {
        id: "choice",
        icon: Selected,
        label: "Path 2 confirmed",
        confirmedOption: "right",
      }
      let heading = {...F.row("Possibility 2"), id: "right-heading", kind: "option"}
      render(
        [
          {...row({...forecast, id: "future"}, ~top=70.0, ()), width: 190.0, left: 0.0},
          {
            ...row({...forecast, id: "left"}, ~top=100.0, ()),
            width: 190.0,
            left: 0.0,
            optionKey: "left",
          },
          {...row(heading, ~top=140.0, ()), width: 190.0, left: 190.0, optionKey: "right"},
          {
            ...row({...forecast, id: "right"}, ~top=168.0, ()),
            width: 190.0,
            left: 190.0,
            optionKey: "right",
          },
        ],
        0.0,
        (),
      )->ignore
      let first = render([row(confirmed, ())], 100.0, ~signals=[signal], ())
      partial(
        find(first, "actual"),
        {
          "left": 190.0,
          "width": 190.0,
          "top": 168.0,
          "opacity": 1.0,
          "emphasis": 1.0,
          "entry": {"remainingMs": 5700.0},
        },
      )
      let heading = find(first, "right-heading")->Option.map(row => row.entry)
      if structure {
        partial(heading, {"label": "Path 2 confirmed", "icon": "structure.selected"})
      } else {
        partial(heading, {"label": "Possibility 2"})
      }
      equal(find(first, "left")->Option.flatMap(row => row.entry.remainingMs), None)
      equal(find(first, "right"), None)
      let middle = render([row(confirmed, ())], 225.0, ~signals=[signal], ())
      let middleWidth = find(middle, "actual")->Option.flatMap(row => row.width)
      Vitest.expect(middleWidth)->greaterThan(190.0)
      Vitest.expect(middleWidth)->lessThan(380.0)
      partial(
        render([row(confirmed, ())], 560.0, ~signals=[signal], ()),
        [{"top": 90.0, "opacity": 1.0, "emphasis": 0.0}],
      )
    },
  )
)

Vitest.verify(
  "crossfades a repeat marker for 300 ms and updates it instantly with motion off",
  () => {
    let render = recordingTimeline()
    let first = row({...F.row("Repeat 1 / 3"), id: "loop", kind: "loop"}, ())
    let second = row({...first.entry, label: "Repeat 2 / 3"}, ())
    render([first], 0.0, ())->ignore
    render([second], 100.0, ())->ignore
    partial(
      render([second], 250.0, ()),
      [
        {
          "entry": {"label": "Repeat 2 / 3"},
          "previousMarker": {"label": "Repeat 1 / 3", "opacity": 0.5},
        },
      ],
    )
    equal(
      render([second], 410.0, ())->Array.get(0)->Option.flatMap(row => row.previousMarker),
      None,
    )
    equal(
      render([first], 450.0, ~motion=Off, ())
      ->Array.get(0)
      ->Option.flatMap(row => row.previousMarker),
      None,
    )
  },
)

Vitest.verify(
  "restores state without replaying transient notices on seek and sleeps when disabled",
  () => {
    let canvas = canvas()
    let ended: OverlayRowMotion.signal = {id: "loop", label: "Ended", icon: Loop}
    let stopped = {...status, signals: [ended]}
    let render = (at, current, key, ~structure=true, ()) =>
      animate(
        canvas,
        {
          ...frame,
          timelineStatus: current,
          timelineKey: key,
          renderAtMs: at,
          timelineOptions: {
            ...TimelinePreferences.timelineOptions.defaults,
            motion: Off,
            history: 0,
            structure,
          },
        },
        [],
        (),
      )
    render(0.0, status, "play", ())->ignore
    partial(render(100.0, stopped, "play", ()).notices, [{"signal": ended}])
    equal(Motion.timelineMotionActive(canvas, 101.0), false)
    equal(Motion.timelineMotionDeadline(canvas), 2100.0)
    equal(render(200.0, stopped, "seek", ()).notices, [])
    render(300.0, status, "off", ~structure=false, ())->ignore
    render(400.0, stopped, "off", ~structure=false, ())->ignore
    equal(Motion.timelineMotionActive(canvas, 401.0), false)
    equal(Motion.timelineMotionDeadline(canvas), infinity)
  },
)

Vitest.verify(
  "keeps the confirmed lane readable when another event enters at the same time",
  () => {
    let render = recordingTimeline()
    let action = {...F.row("Move"), kind: "event", transitionId: "move"}
    render(
      [
        {
          ...row({...action, id: "left", route: "unresolved"}, ()),
          left: 0.0,
          width: 190.0,
          optionKey: "left",
        },
        {
          ...row({...action, id: "right", route: "unresolved"}, ()),
          left: 190.0,
          width: 190.0,
          optionKey: "right",
        },
      ],
      0.0,
      (),
    )->ignore
    let rows = [
      row({...F.row("Pulse"), kind: "event", id: "pulse", remainingMs: 500.0}, ()),
      row({...action, id: "actual", route: "selected", remainingMs: 500.0}, ~top=118.0, ()),
    ]
    let selected: OverlayRowMotion.signal = {
      id: "path",
      label: "Right",
      icon: Selected,
      confirmedOption: "right",
    }
    [100.0, 130.0, 178.0, 258.0, 434.0, 560.0]->Array.forEach(time => {
      let shown = render(rows, time, ~signals=[selected], ())
      equal(shown->Array.map(row => row.entry.id), [Some("pulse"), Some("actual")])
      partial(at(shown, 0), {"top": 90.0, "opacity": 1.0})
      partial(at(shown, 1), {"top": 118.0, "opacity": 1.0})
    })
  },
)

Vitest.verify(
  "freezes notice lifetime during pause and continues from the playback position",
  () => {
    let canvas = canvas()
    let merge: OverlayRowMotion.signal = {id: "path", icon: Merge, label: "Merge"}
    let render = (wall, position, playing) =>
      animate(
        canvas,
        {
          ...frame,
          renderAtMs: wall,
          playback: {sampledAtMs: wall, positionMs: position, playing},
          timelineStatus: {...status, signals: position == 0.0 ? [] : [merge]},
        },
        [],
        (),
      )
    render(0.0, 0.0, true)->ignore
    render(100.0, 100.0, true)->ignore
    let paused = render(200.0, 200.0, false)
    partial(paused.notices, [{"signal": merge, "highlight": 1.0}])
    let next = render(5200.0, 200.0, false)
    equal(next.rows, paused.rows)
    equal(next.past, paused.past)
    equal(next.notices, paused.notices)
    equal(Motion.timelineMotionDeadline(canvas), infinity)
    render(5300.0, 200.0, true)->ignore
    equal(Motion.timelineMotionDeadline(canvas), 6800.0)
    equal(render(7200.0, 2100.0, true).notices, [])
  },
)

let historyScene = () => {
  let canvas = canvas()
  let hit = row({...F.row("Move"), kind: "event", id: "move", remainingMs: 0.0}, ())
  let snapshot = {
    ...frame,
    timelineStatus: {...status, completed: dict{"move": {age: 0.0, label: "Move"}}},
  }
  let render = (offset, ~visible=[], ~slots=1, ~width=380.0, ()) =>
    animate(
      canvas,
      {...snapshot, renderAtMs: 1800.0 +. offset, timeOffsetMs: offset},
      visible,
      ~width,
      ~pastSlots=slots,
      (),
    ).past
  (render, hit, canvas, snapshot)
}
Vitest.verify("uses confirmed history even when the hit was still visible at completion", () => {
  let (render, hit, _, _) = historyScene()
  equal(render(0.0, ~visible=[hit], ()), [])
  partial(render(100.0, ()), [{"label": "Move", "age": 100.0}])
  equal(render(200.0, ~slots=0, ()), [])
  partial(render(400.0, ()), [{"age": 400.0}])
  partial(render(500.0, ~width=280.0, ()), [{"age": 500.0}])
  partial(render(1999.0, ()), [{"age": 1999.0}])
  equal(render(2000.0, ()), [])
})

Vitest.verify(
  "uses the sampled playback offset during pause and clears stale history on seek or reset",
  () => {
    let (render, hit, canvas, snapshot) = historyScene()
    partial(render(200.0, ()), [{"age": 200.0}])
    let paused: OverlayClock.playback = {playing: false, positionMs: 2000.0, sampledAtMs: 2000.0}
    let frozen = {...snapshot, renderAtMs: 7000.0, playback: paused, timeOffsetMs: 200.0}
    partial(animate(canvas, frozen, [], ()).past, [{"age": 200.0}])
    equal(animate(canvas, {...frame, renderAtMs: 7100.0}, [hit], ()).past, [])
    equal(animate(canvas, {...frame, renderAtMs: 7200.0}, [], ()).past, [])
    equal(animate(canvas, {...frame, renderAtMs: 7300.0, timelineKey: "seek"}, [], ()).past, [])
    equal(animate(canvas, {...frame, renderAtMs: 7400.0, timelineStatus: ?None}, [], ()).past, [])
  },
)

Vitest.verify("does not treat translated text as a new transition", () => {
  let canvas = canvas()
  let render = (label, renderAtMs) =>
    animate(
      canvas,
      {
        ...frame,
        renderAtMs,
        timelineStatus: {
          ...status,
          signals: [{id: "left", label, icon: Selected, persistent: true}],
        },
      },
      [],
      (),
    )
  render("Left", 0.0)->ignore
  partial(render("왼쪽", 200.0).notices, [{"signal": {"label": "왼쪽"}, "highlight": 0.0}])
})

Vitest.verify(
  "crossfades focus over 180 ms even without movement and reverses from the displayed color",
  () => {
    let render = recordingTimeline()
    let hit = row({...F.row("Hit"), id: "hit", kind: "event"}, ())
    let focused = {...hit, focused: true}
    let focus = rows =>
      rows->Array.get(0)->Option.flatMap((row: OverlayRowMotion.shownRow) => row.focusAmount)
    equal(render([focused], 0.0, ())->focus, Some(1.0))
    render([hit], 100.0, ())->ignore
    equal(render([hit], 190.0, ())->focus, Some(0.5))
    equal(render([focused], 190.0, ())->focus, Some(0.5))
    equal(render([focused], 280.0, ())->focus, Some(0.75))
    equal(render([focused], 370.0, ())->focus, Some(1.0))
    equal(render([hit], 380.0, ~motion=Off, ())->focus, Some(0.0))
  },
)
