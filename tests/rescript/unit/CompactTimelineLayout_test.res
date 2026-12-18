module Layout = TimelineLayout
module Check = LogTest.Check
@module("fast-check") external record: 'generators => Check.generator<'value> = "record"
@val external copy: 'value => 'value = "structuredClone"

type generated = {common: int, merged: int, branches: array<int>, width: int}
let equal = LogTest.equal
let title = (title, run) => Vitest.verify("compact timeline layout " ++ title, run)
let row: Layout.entry = {label: "Mechanic", remaining: "+4.0"}
let entries = (length, group) =>
  Array.fromInitializer(~length, index => {...row, label: group ++ "-" ++ Int.toString(index)})
let rows = entries(30, "Mechanic")
let length = Array.length
let take = (items, count) => items->Array.slice(~start=0, ~end=count)

title(
  "fits generated lanes within the viewport while preserving row prefixes and input data",
  () => {
    let count = Check.integer({"min": 0.0, "max": 40.0})
    let generated: Check.generator<generated> = record({
      "common": count,
      "merged": count,
      "branches": Check.array(count, {"maxLength": 16}),
      "width": Check.integer({"min": 0.0, "max": 900.0}),
    })
    Check.verify(
      Check.property(generated, sizes => {
        let input: Layout.input = {
          entries: entries(sizes.common, "common"),
          afterMerge: entries(sizes.merged, "merged"),
          alternatives: sizes.branches->Array.mapWithIndex(
            (count, index): Layout.alternative => {
              let label = "lane-" ++ Int.toString(index)
              {label, entries: entries(count, label)}
            },
          ),
          width: sizes.width,
        }
        let before = copy(input)
        let fitted = Layout.fit(input)
        let laneDepths = fitted.alternatives->Array.map(option => length(option.entries))
        let branchRows =
          fitted.columns == 2
            ? laneDepths->Array.reduce(0, max)
            : laneDepths->Array.reduce(0, (total, depth) => total + depth)
        let headers =
          (length(input.alternatives) > 0 ? 1 : 0) + (length(input.afterMerge) > 0 ? 1 : 0)
        let usedHeight =
          8 +
          headers * 18 +
          (length(fitted.entries) + length(fitted.afterMerge) + branchRows) * Layout.rowStride
        equal(usedHeight <= Layout.maximumHeight, true)
        equal(fitted.entries, take(input.entries, length(fitted.entries)))
        equal(length(fitted.entries) > 0, length(input.entries) > 0)
        equal(fitted.afterMerge, take(input.afterMerge, length(fitted.afterMerge)))
        equal(
          fitted.alternatives->Array.map(option => option.label),
          take(input.alternatives, length(fitted.alternatives))->Array.map(option => option.label),
        )
        fitted.alternatives->Array.forEachWithIndex(
          (option, index) => {
            let original = EncounterScenario.at(input.alternatives, index)
            equal(option.entries, take(original.entries, length(option.entries)))
          },
        )
        equal(input, before)
      }),
      {
        "numRuns": 100,
        "examples": [
          [{common: 40, merged: 40, branches: [40, 40], width: 300}],
          [
            {
              common: 40,
              merged: 40,
              branches: Array.fromInitializer(~length=16, _ => 40),
              width: 299,
            },
          ],
        ],
      },
    )
  },
)

title("keeps countdown fill on one scale and reverses active duration progress", () => {
  equal(Layout.fraction({...row, remainingMs: 30000.0}), Some(0.5))
  equal(Layout.fraction({...row, remainingMs: 90000.0}), Some(1.0))
  equal(Layout.fraction({...row, remainingMs: -1.0}), Some(0.0))
  equal(Layout.fraction({...row, progress: 0.75}), Some(0.25))
  equal(Layout.fraction(row), None)
})

title("shows the nearest rows that fit rather than always showing 22", () => {
  equal(
    Layout.fit({afterMerge: [], alternatives: [], entries: rows, width: 256}).entries->length,
    13,
  )
  equal(
    Layout.fit({
      afterMerge: [],
      alternatives: [],
      entries: take(rows, 2),
      width: 256,
    }).entries->length,
    2,
  )
})

title("fits two alternative lanes, stacks three or more, and adapts to a narrow panel", () => {
  let option: Layout.alternative = {entries: rows, label: "Alternative"}
  let two = Layout.fit({
    afterMerge: rows,
    alternatives: [option, option],
    entries: take(rows, 2),
    width: 300,
  })
  let three = Layout.fit({
    afterMerge: rows,
    alternatives: [option, option, option],
    entries: take(rows, 2),
    width: 300,
  })
  let narrow = Layout.fit({afterMerge: [], alternatives: [option, option], entries: [], width: 299})
  equal(two.columns, 2)
  equal(
    length(EncounterScenario.at(two.alternatives, 0).entries) >
    length(EncounterScenario.at(three.alternatives, 0).entries),
    true,
  )
  equal(three.columns, 1)
  equal(length(three.alternatives), 3)
  equal(narrow.columns, 1)
  equal(length(rows), 30)
})
