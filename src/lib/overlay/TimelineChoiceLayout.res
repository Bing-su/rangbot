module View = OverlayRows

type previousMarker = {label: string, opacity: float}
type row = {
  entry: View.row,
  mutable top: float,
  mutable height: float,
  ordinal: int,
  mutable left?: float,
  mutable width?: float,
  sharesCountdown?: bool,
  focused?: bool,
  optionKey?: string,
  focusAmount?: float,
  opacity?: float,
  emphasis?: float,
  previousMarker?: previousMarker,
}
type optionRow = View.optionRow
type options = array<optionRow>

type band = {options: array<optionRow>, firstHeight: float, index: int}
type shownBand = {options: array<optionRow>, heights: array<float>}

type metrics = {
  width: float,
  stride: float,
  minimumWidth: View.row => float,
  stackedHeight: View.row => float,
}
type fit = {
  bands: array<band>,
  take: int,
  columns: int,
  count: int,
  height: float,
}
type choice = {
  fits: array<fit>,
  optionCount: int,
  firstActionsHeight: float,
}
type slot = {top: float, left: float, width: float}

let choiceHeaderHeight = 22.0
let maximumColumns = 4
@val @scope("Number") external infinity: float = "POSITIVE_INFINITY"
@val @scope("Math") external maximum: (float, float) => float = "max"

let optionHeader = (label): View.row => {kind: "option", label, remaining: ""}

let firstActionWidth = (option: optionRow, metrics) => {
  let headerWidth = metrics.minimumWidth(optionHeader(option.label))
  switch option.actions->Array.get(0) {
  | None => headerWidth
  | Some(first) => maximum(headerWidth, metrics.minimumWidth(first))
  }
}

let optionRows = (option: optionRow, {top, left, width}: slot, heights) => {
  let shown = option.actions->Array.slice(~end=heights->Array.length)
  let hidden = option.omitted + option.actions->Array.length - shown->Array.length
  let label = hidden > 0 ? option.label ++ " (+" ++ Int.toString(hidden) ++ ")" : option.label
  let rows = [
    {
      entry: {...optionHeader(label), id: ?option.id},
      top,
      left,
      width,
      height: choiceHeaderHeight,
      ordinal: 2,
      optionKey: ?option.confirmationKey,
    },
  ]
  let actionTop = ref(top +. choiceHeaderHeight)
  shown->Array.forEachWithIndex((entry, index) =>
    heights
    ->Array.get(index)
    ->Option.forEach(height => {
      rows->Array.push({
        entry,
        top: actionTop.contents,
        left,
        width,
        height,
        ordinal: 2,
        optionKey: ?option.confirmationKey,
      })
      actionTop := actionTop.contents +. height
    })
  )
  rows
}

let actionHeight = (entries, columns, metrics) =>
  if entries->Array.length == 0 {
    0.0
  } else if columns == 1 {
    entries->Array.reduce(metrics.stride, (height, entry) =>
      maximum(height, metrics.stackedHeight(entry))
    )
  } else {
    metrics.stride
  }

let prepareBands = (options, columns, metrics) => {
  let bands = []
  let start = ref(0)
  while start.contents < options->Array.length {
    let band = options->Array.slice(~start=start.contents, ~end=start.contents + columns)
    let firstHeight = actionHeight(
      band->Array.filterMap(option => option.View.actions->Array.get(0)),
      columns,
      metrics,
    )
    bands->Array.push({options: band, firstHeight, index: start.contents})
    start := start.contents + columns
  }
  if columns == 1 {
    bands->Array.sort((left, right) => Float.compare(left.firstHeight, right.firstHeight))
  }
  let height = ref(0.0)
  let count = ref(0)
  bands->Array.mapWithIndex((band, index) => {
    height := height.contents +. choiceHeaderHeight +. band.firstHeight
    count := count.contents + band.options->Array.length
    {bands, columns, take: index + 1, count: count.contents, height: height.contents}
  })
}

let prepareTimelineChoice = (options: options, metrics) => {
  let widths = options->Array.map(option => firstActionWidth(option, metrics))
  let fits = []
  let optionCount = options->Array.length
  // A wider option joining the two-column set must not displace three shorter paths.
  let rec fitWidths = columns =>
    if columns == 0 {
      0.0
    } else {
      let eligible =
        options->Array.filterWithIndex((_, index) =>
          columns == 1 ||
            widths->Array.get(index)->Option.getOr(infinity) *. Int.toFloat(columns) <=
              metrics.width
        )
      if eligible->Array.length < columns {
        fitWidths(columns - 1)
      } else {
        let candidates = prepareBands(eligible, columns, metrics)
        candidates->Array.forEach(fit => fits->Array.push(fit))
        if eligible->Array.length == optionCount {
          candidates->Array.get(candidates->Array.length - 1)->Option.mapOr(0.0, fit => fit.height)
        } else {
          fitWidths(columns - 1)
        }
      }
    }
  let firstActionsHeight = fitWidths(min(maximumColumns, optionCount))
  {fits, optionCount, firstActionsHeight}
}

let expandBands = (shown: array<shownBand>, available, columns, metrics: metrics) => {
  let columnWidth = metrics.width /. Int.toFloat(columns)
  // Increase depth together so comparable paths in the same choice stay equally visible.
  let rec addDepth = (depth, remaining) => {
    if remaining >= metrics.stride {
      let next =
        shown->Array.map(band =>
          band.options->Array.filterMap(option => option.actions->Array.get(depth))
        )
      let overflow =
        columns > 1 &&
          next->Array.some(entries =>
            entries->Array.some(entry => metrics.minimumWidth(entry) > columnWidth)
          )
      if !overflow {
        let heights = next->Array.map(entries => actionHeight(entries, columns, metrics))
        let height = heights->Array.reduce(0.0, (sum, rowHeight) => sum +. rowHeight)
        if height != 0.0 && height <= remaining {
          shown->Array.forEachWithIndex((band, index) =>
            band.heights->Array.push(heights->Array.get(index)->Option.getOr(0.0))
          )
          addDepth(depth + 1, remaining -. height)
        }
      }
    }
  }
  addDepth(1, available)
}

let fitChoice = (choice, available) =>
  choice.fits->Array.reduce(None, (best, fit) =>
    if fit.height <= available && best->Option.mapOr(true, best => fit.count > best.count) {
      Some(fit)
    } else {
      best
    }
  )

type rec allocation = {height: float, last?: assignment}
and assignment = {choice: choice, assignedHeight: float, previous: allocation}
@new external copyPlans: Map.t<int, allocation> => Map.t<int, allocation> = "Map"

// Keep the cheapest way to show each path count. Whole bands from later choices can fit
// in the space taken by a single wrapped action.
let allocateChoices = (choices, available) => {
  let plans =
    choices
    ->Array.fromIterator
    ->Array.reduce(Map.fromArray([(0, {height: 0.0})]), (plans, choice) => {
      let next = copyPlans(plans)
      choice.fits->Array.forEach(fit => {
        if fit.height <= available {
          plans->Map.forEachWithKey(
            (previous, count) => {
              let total = count + fit.count
              let height = previous.height +. fit.height
              let previousHeight =
                next->Map.get(total)->Option.mapOr(infinity, entry => entry.height)
              if height <= available && height < previousHeight {
                next->Map.set(total, {height, last: {choice, assignedHeight: fit.height, previous}})
              }
            },
          )
        }
      })
      next
    })
  let result = Map.make()
  let maximum =
    plans->Map.keys->Array.fromIterator->Array.reduce(0, (best, count) => max(best, count))
  let rec collect = last =>
    switch last {
    | None => ()
    | Some(last) =>
      result->Map.set(last.choice, last.assignedHeight)
      collect(last.previous.last)
    }
  collect(plans->Map.get(maximum)->Option.flatMap(plan => plan.last))
  result
}

type choiceLayout = {rows: array<row>, bottom: float, hidden: int}

let timelineChoiceLayout = (choice, top, available, metrics: metrics): choiceLayout =>
  switch fitChoice(choice, available) {
  | None => {rows: [], bottom: top, hidden: choice.optionCount}
  | Some(fit) =>
    let columns = fit.columns
    let hidden = choice.optionCount - fit.count
    let selected = fit.bands->Array.slice(~start=0, ~end=fit.take)
    selected->Array.sort((left, right) => Int.compare(left.index, right.index))
    let shown = selected->Array.map(band => {options: band.options, heights: [band.firstHeight]})
    let columnWidth = metrics.width /. Int.toFloat(columns)
    if hidden == 0 {
      expandBands(shown, available -. fit.height, columns, metrics)
    }
    let rows = []
    let bottom = ref(top)
    shown->Array.forEach(band => {
      band.options->Array.forEachWithIndex((option, index) => {
        let slot = {
          top: bottom.contents,
          left: Int.toFloat(index) *. columnWidth,
          width: columnWidth,
        }
        optionRows(option, slot, band.heights)->Array.forEach(row => rows->Array.push(row))
      })
      let actionHeight = band.heights->Array.reduce(0.0, (sum, height) => sum +. height)
      bottom := bottom.contents +. choiceHeaderHeight +. actionHeight
    })
    {rows, bottom: bottom.contents, hidden}
  }
