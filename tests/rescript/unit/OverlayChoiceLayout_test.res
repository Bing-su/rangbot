module Choice = TimelineChoiceLayout
type space = {...Choice.metrics, top: float, maximumHeight: float}
external metrics: space => Choice.metrics = "%identity"
let equal = LogTest.equal
let int = Int.toString
let layout = (options, space) => {
  let dimensions = metrics(space)
  let prepared = Choice.prepareTimelineChoice(options, dimensions)
  Choice.timelineChoiceLayout(
    prepared,
    space.top,
    space.maximumHeight -. 8.0 -. space.top,
    dimensions,
  )
}
let candidates = count =>
  Array.fromInitializer(~length=count, (option): Choice.optionRow => {
    label: "Path " ++ int(option),
    actions: [0, 1, 2, 3]->Array.map((row): OverlayRows.row => {
      {kind: "event", label: `Path ${int(option)} attack ${int(row)}`, remaining: ""}
    }),
    omitted: 0,
  })
let space: space = {
  top: 70.0,
  width: 320.0,
  maximumHeight: 440.0,
  stride: 28.0,
  minimumWidth: _ => 240.0,
  stackedHeight: _ => 28.0,
}
let entries = candidates(4)
let ofKind = (rows: array<Choice.row>, kind) =>
  rows->Array.filter(row => row.entry.kind == Some(kind))
let labels = (rows: array<Choice.row>) => rows->Array.map(row => row.entry.label)
let within = (rows: array<Choice.row>, height) =>
  rows->Array.every(row => row.top +. row.height <= height)
let countColumns = (rows: array<Choice.row>) =>
  rows->Array.map(row => row.left)->Set.fromArray->Set.size
let positions = (rows: array<Choice.row>) => rows->Array.map(row => (row.left, row.top))

Vitest.verify("does not paint over preceding rows when no space remains", () =>
  equal(layout(candidates(1), {...space, top: 110.0, maximumHeight: 120.0}).rows, [])
)
Vitest.verify("never trades two visible paths for one wrapped path as the window grows", () => {
  let options = candidates(3)
  let visible = available => {
    let lines = layout(
      options,
      {
        ...space,
        maximumHeight: space.top +. 8.0 +. available,
        stackedHeight: entry => entry.label->String.startsWith("Path 0") ? 100.0 : 28.0,
      },
    )
    lines.rows->ofKind("event")->labels
  }
  [100.0, 121.0, 122.0, 221.0]->Array.forEach(height =>
    equal(visible(height), ["Path 1 attack 0", "Path 2 attack 0"])
  )
  equal(visible(222.0), ["Path 0 attack 0", "Path 1 attack 0", "Path 2 attack 0"])
})

[(320.0, 1), (640.0, 2), (750.0, 3), (1100.0, 4)]->Array.forEach(((width, columns)) =>
  Vitest.verify(`fits four equally deep paths at ${EncounterDriver.text(width)} pixels`, () => {
    let result = layout(entries, {...space, width})
    let headers = ofKind(result.rows, "option")
    equal(headers->Array.length, 4)
    equal(countColumns(headers), columns)
    equal(within(result.rows, 432.0), true)
    let counts = [0, 1, 2, 3]->Array.map(
      option => {
        let prefix = `Path ${int(option)} attack`
        result.rows
        ->ofKind("event")
        ->Array.filter(row => row.entry.label->String.startsWith(prefix))
        ->Array.length
      },
    )
    equal(counts->Set.fromArray->Set.size, 1)
    let visible = EncounterScenario.at(counts, 0)
    equal(visible > 0, true)
    equal(headers->Array.every(row => row.entry.label->String.includes("(+")), visible < 4)
  })
)

Vitest.verify("reports whole lanes omitted by a very short surface", () => {
  let result = layout(entries, {...space, maximumHeight: 120.0})
  equal(result.hidden, 4)
  equal(result.rows, [])
})

[(3, 320.0, 1), (6, 640.0, 2)]->Array.forEach(((count, width, columns)) =>
  Vitest.verify(`keeps the first action on all ${int(count)} paths in a 240px-tall window`, () => {
    let result = layout(candidates(count), {...space, width, maximumHeight: 240.0})
    let actions = ofKind(result.rows, "event")
    equal(
      labels(actions),
      Array.fromInitializer(~length=count, option => `Path ${int(option)} attack 0`),
    )
    equal(countColumns(actions), columns)
    equal(within(result.rows, 232.0), true)
  })
)

Vitest.verify(
  "uses two columns for short first actions at 320px and omits deeper rows that do not fit",
  () => {
    let {rows} = layout(
      candidates(3),
      {
        ...space,
        minimumWidth: entry =>
          entry.kind == Some("option") || entry.label->String.endsWith("attack 0") ? 154.0 : 190.0,
      },
    )
    equal(
      rows->ofKind("event")->positions,
      [(Some(0.0), 92.0), (Some(160.0), 92.0), (Some(0.0), 142.0)],
    )
    equal(rows->ofKind("option")->labels, ["Path 0 (+3)", "Path 1 (+3)", "Path 2 (+3)"])
  },
)

Vitest.verify("shows whole bands before reporting the remaining paths", () => {
  let {rows, hidden} = layout(candidates(8), {...space, width: 640.0, maximumHeight: 240.0})
  equal(rows->ofKind("event")->Array.length, 6)
  equal(hidden, 2)
  equal(within(rows, 232.0), true)
})

Vitest.verify("adds the projection's omitted events to the lane count", () => {
  let {rows} = layout(candidates(1)->Array.map(option => {...option, omitted: 5}), space)
  equal(EncounterScenario.at(rows, 0).entry.label, "Path 0 (+5)")
  equal(rows->ofKind("event")->Array.length, 4)
})

[false, true]->Array.forEach(reverse =>
  Vitest.verify(
    `retains the short candidate when an oversized candidate comes first or last (${Bool.toString(
        reverse,
      )})`,
    () => {
      let options = candidates(2)
      if reverse {
        options->Array.reverse
      }
      let result = layout(
        options,
        {
          ...space,
          maximumHeight: 128.0,
          stackedHeight: entry => entry.label->String.startsWith("Path 0") ? 70.0 : 28.0,
        },
      )
      equal(labels(result.rows), ["Path 1 (+3)", "Path 1 attack 0"])
      equal(result.hidden, 1)
    },
  )
)

[0, 1, 2]->Array.forEach(index =>
  Vitest.verify(
    "fits both short candidates beside each other with a tall candidate at index " ++ int(index),
    () => {
      let options = candidates(3)
      let long = "Path " ++ int(index)
      let result = layout(
        options,
        {
          ...space,
          width: 400.0,
          maximumHeight: 128.0,
          minimumWidth: entry => entry.label->String.startsWith(long) ? 450.0 : 130.0,
          stackedHeight: entry => entry.label->String.startsWith(long) ? 70.0 : 28.0,
        },
      )
      let actions = ofKind(result.rows, "event")
      let expected =
        options
        ->Array.filter(option => option.label != long)
        ->Array.map(option => option.label ++ " attack 0")
      equal(labels(actions), expected)
      equal(positions(actions), [(Some(0.0), 92.0), (Some(200.0), 92.0)])
      equal(result.hidden, 1)
    },
  )
)
