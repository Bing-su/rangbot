type entry = {
  label: string,
  lang?: string,
  progress?: float,
  remaining: string,
  remainingMs?: float,
}

type alternative = {label: string, entries: array<entry>}

type input = {
  entries: array<entry>,
  alternatives: array<alternative>,
  afterMerge: array<entry>,
  width: int,
}

type layout = {
  entries: array<entry>,
  alternatives: array<alternative>,
  afterMerge: array<entry>,
  columns: int,
}

let rowStride = 24
let maximumHeight = 320

let fraction = (entry: entry) => {
  let fill = switch (entry.progress, entry.remainingMs) {
  | (Some(progress), _) => Some(1.0 -. progress)
  | (None, Some(ms)) => Some(ms /. 60_000.0)
  | (None, None) => None
  }
  fill->Option.map(value => max(0.0, min(1.0, value)))
}

let fit = ({entries, alternatives, afterMerge, width}: input): layout => {
  let branchCount = alternatives->Array.length
  let columns = branchCount == 2 && width >= 300 ? 2 : 1
  let selectionHeight = branchCount > 0 ? 18 : 0
  let mergeHeight = afterMerge->Array.length > 0 ? 18 : 0
  let slots = max(0, (maximumHeight - 8 - selectionHeight - mergeHeight) / rowStride)
  let groups = (branchCount + columns - 1) / columns
  let commonBudget = branchCount > 0 ? slots / 3 : slots
  let commonCount = min(entries->Array.length, commonBudget)
  let mergeCount = min(
    afterMerge->Array.length,
    min(max(0, slots - commonCount - groups), slots / 3),
  )
  let branchSlots = slots - commonCount - mergeCount
  let depth = groups > 0 ? max(1, branchSlots / groups) : 0
  {
    entries: entries->Array.slice(~end=commonCount),
    afterMerge: afterMerge->Array.slice(~end=mergeCount),
    alternatives: alternatives
    ->Array.slice(~end=branchSlots * columns)
    ->Array.map(option => {...option, entries: option.entries->Array.slice(~end=depth)}),
    columns,
  }
}
