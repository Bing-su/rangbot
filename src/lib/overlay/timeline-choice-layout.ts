import type { TimelineOption, TimelineRow } from "./overlay-frame";

type Entry = TimelineRow;
interface Row {
  entry: Entry;
  top: number;
  height: number;
  ordinal: number;
  left?: number;
  width?: number;
  sharesCountdown?: boolean;
  focused?: boolean;
  optionKey?: string | undefined;
}
type Option = TimelineOption;
type Band = { options: Option[]; firstHeight: number; index: number };
type ShownBand = { options: Option[]; heights: number[] };
type ChoiceMetrics = {
  width: number;
  stride: number;
  minimumWidth: (entry: Entry) => number;
  stackedHeight: (entry: Entry) => number;
};
type Fit = {
  bands: Band[];
  take: number;
  columns: number;
  count: number;
  height: number;
};
type Choice = {
  fits: Fit[];
  optionCount: number;
  firstActionsHeight: number;
};

const choiceHeaderHeight = 22;
const maximumColumns = 4;

function optionHeader(label: string): Entry {
  return { kind: "option", label, remaining: "" };
}

function firstActionWidth({ label, actions }: Option, { minimumWidth }: ChoiceMetrics) {
  const headerWidth = minimumWidth(optionHeader(label));
  const first = actions[0];
  return first === undefined ? headerWidth : Math.max(headerWidth, minimumWidth(first));
}

function optionRows(
  { id, label, actions, omitted, confirmationKey }: Option,
  { top, left, width }: { top: number; left: number; width: number },
  heights: readonly number[],
): Row[] {
  const shown = actions.slice(0, heights.length);
  const hidden = omitted + actions.length - shown.length;
  const rows: Row[] = [
    {
      entry: { ...optionHeader(hidden > 0 ? `${label} (+${hidden})` : label), id },
      top,
      left,
      width,
      height: choiceHeaderHeight,
      ordinal: 2,
      optionKey: confirmationKey,
    },
  ];
  let actionTop = top + choiceHeaderHeight;
  for (const [index, height] of heights.entries()) {
    const entry = shown[index];
    if (entry === undefined) {
      break;
    }
    rows.push({
      entry,
      top: actionTop,
      left,
      width,
      height,
      ordinal: 2,
      optionKey: confirmationKey,
    });
    actionTop += height;
  }
  return rows;
}

function actionHeight(
  entries: readonly Entry[],
  columns: number,
  { stackedHeight, stride }: ChoiceMetrics,
) {
  if (entries.length === 0) {
    return 0;
  }
  return columns === 1 ? Math.max(stride, ...entries.map(stackedHeight)) : stride;
}

function prepareBands(options: readonly Option[], columns: number, metrics: ChoiceMetrics): Fit[] {
  const bands: Band[] = [];
  for (let start = 0; start < options.length; start += columns) {
    const band = options.slice(start, start + columns);
    const firstHeight = actionHeight(
      band.flatMap(({ actions }) => actions.slice(0, 1)),
      columns,
      metrics,
    );
    bands.push({ options: band, firstHeight, index: start });
  }
  if (columns === 1) {
    bands.sort((left, right) => left.firstHeight - right.firstHeight);
  }
  let height = 0;
  let count = 0;
  return bands.map((band, index) => {
    height += choiceHeaderHeight + band.firstHeight;
    count += band.options.length;
    return { bands, columns, take: index + 1, count, height };
  });
}

function prepareTimelineChoice(options: readonly Option[], metrics: ChoiceMetrics): Choice {
  const widths = options.map((option) => firstActionWidth(option, metrics));
  const fits: Fit[] = [];
  let firstActionsHeight = 0;
  // A wider option joining the two-column set must not displace three shorter paths.
  for (let columns = Math.min(maximumColumns, options.length); columns >= 1; columns -= 1) {
    const eligible = options.filter(
      (_, index) => columns === 1 || (widths[index] ?? Infinity) * columns <= metrics.width,
    );
    if (eligible.length < columns) {
      continue;
    }
    const candidates = prepareBands(eligible, columns, metrics);
    fits.push(...candidates);
    if (eligible.length === options.length) {
      firstActionsHeight = candidates.at(-1)?.height ?? 0;
      break;
    }
  }
  return { fits, optionCount: options.length, firstActionsHeight };
}

function expandBands(
  shown: ShownBand[],
  available: number,
  columns: number,
  metrics: ChoiceMetrics,
) {
  const columnWidth = metrics.width / columns;
  let remaining = available;
  // Increase depth together so comparable paths in the same choice stay equally visible.
  for (let depth = 1; remaining >= metrics.stride; depth += 1) {
    const next = shown.map(({ options }) =>
      options.flatMap(({ actions }) => actions.slice(depth, depth + 1)),
    );
    if (
      columns > 1 &&
      next.some((entries) => entries.some((entry) => metrics.minimumWidth(entry) > columnWidth))
    ) {
      break;
    }
    const heights = next.map((entries) => actionHeight(entries, columns, metrics));
    const height = heights.reduce((sum, rowHeight) => sum + rowHeight, 0);
    if (height === 0 || height > remaining) {
      break;
    }
    for (const [index, band] of shown.entries()) {
      band.heights.push(heights[index] ?? 0);
    }
    remaining -= height;
  }
}

function fitChoice(choice: Choice, available: number) {
  let best: Fit | undefined;
  for (const fit of choice.fits) {
    if (fit.height <= available && (best === undefined || fit.count > best.count)) {
      best = fit;
    }
  }
  return best;
}

type Allocation = {
  height: number;
  last?: { choice: Choice; height: number; previous: Allocation };
};

// Keep only the cheapest way to show each path count. Whole bands from later
// choices can fit in the space taken by a single wrapped action.
function allocateChoices(choices: Iterable<Choice>, available: number): Map<Choice, number> {
  let plans = new Map<number, Allocation>([[0, { height: 0 }]]);
  for (const choice of choices) {
    const next = new Map(plans);
    for (const fit of choice.fits) {
      if (fit.height > available) {
        continue;
      }
      for (const [count, previous] of plans) {
        const total = count + fit.count;
        const height = previous.height + fit.height;
        if (height <= available && height < (next.get(total)?.height ?? Infinity)) {
          next.set(total, { height, last: { choice, height: fit.height, previous } });
        }
      }
    }
    plans = next;
  }
  const result = new Map<Choice, number>();
  let last = plans.get(Math.max(...plans.keys()))?.last;
  while (last !== undefined) {
    result.set(last.choice, last.height);
    last = last.previous.last;
  }
  return result;
}

type ChoiceLayout = { rows: Row[]; bottom: number; hidden: number };

function timelineChoiceLayout(
  choice: Choice,
  top: number,
  available: number,
  metrics: ChoiceMetrics,
): ChoiceLayout {
  const fit = fitChoice(choice, available);
  if (fit === undefined) {
    return { rows: [], bottom: top, hidden: choice.optionCount };
  }
  const { columns, bands, take } = fit;
  const hidden = choice.optionCount - fit.count;
  const selected = bands.slice(0, take);
  selected.sort((left, right) => left.index - right.index);
  const shown = selected.map(({ options, firstHeight }) => ({ options, heights: [firstHeight] }));
  const columnWidth = metrics.width / columns;
  if (hidden === 0) {
    expandBands(shown, available - fit.height, columns, metrics);
  }
  const rows: Row[] = [];
  let bottom = top;
  for (const { options, heights } of shown) {
    for (const [index, option] of options.entries()) {
      rows.push(
        ...optionRows(
          option,
          { top: bottom, left: index * columnWidth, width: columnWidth },
          heights,
        ),
      );
    }
    bottom += choiceHeaderHeight + heights.reduce((sum, height) => sum + height, 0);
  }
  return { rows, bottom, hidden };
}

export { allocateChoices, choiceHeaderHeight, prepareTimelineChoice, timelineChoiceLayout };
export type { Row, Choice, ChoiceMetrics };
