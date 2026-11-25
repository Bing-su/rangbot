import type { TimelineOption, TimelineRow } from "./overlay-frame";

type Entry = TimelineRow;
interface Row {
  entry: Entry;
  top: number;
  height: number;
  ordinal: number;
  left?: number;
  width?: number;
}
type Option = TimelineOption;
type Band = { options: Option[]; firstHeight: number };
type ShownBand = { options: Option[]; heights: number[] };
type ChoiceMetrics = {
  width: number;
  stride: number;
  minimumWidth: (entry: Entry) => number;
  stackedHeight: (entry: Entry) => number;
};
type Bands = {
  bands: Band[];
  columns: number;
  optionCount: number;
  firstActionsHeight: number;
};

type Choice = Bands & { shortOptions?: Bands };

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

function columnsFor(options: readonly Option[], metrics: ChoiceMetrics) {
  const widest = Math.max(1, ...options.map((option) => firstActionWidth(option, metrics)));
  return Math.max(1, Math.min(maximumColumns, options.length, Math.floor(metrics.width / widest)));
}

function optionRows(
  { label, actions, omitted }: Option,
  { top, left, width }: { top: number; left: number; width: number },
  heights: readonly number[],
): Row[] {
  const shown = actions.slice(0, heights.length);
  const hidden = omitted + actions.length - shown.length;
  const rows: Row[] = [
    {
      entry: optionHeader(hidden > 0 ? `${label} (+${hidden})` : label),
      top,
      left,
      width,
      height: choiceHeaderHeight,
      ordinal: 2,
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

function prepareBands(options: readonly Option[], metrics: ChoiceMetrics): Bands {
  const columns = columnsFor(options, metrics);
  const bands: Band[] = [];
  let firstActionsHeight = 0;
  for (let start = 0; start < options.length; start += columns) {
    const band = options.slice(start, start + columns);
    const firstHeight = actionHeight(
      band.flatMap(({ actions }) => actions.slice(0, 1)),
      columns,
      metrics,
    );
    bands.push({ options: band, firstHeight });
    firstActionsHeight += choiceHeaderHeight + firstHeight;
  }
  return { bands, columns, optionCount: options.length, firstActionsHeight };
}

function prepareTimelineChoice(options: readonly Option[], metrics: ChoiceMetrics): Choice {
  const bands = prepareBands(options, metrics);
  if (bands.columns > 1) {
    return bands;
  }
  const short = options.filter((option) => firstActionWidth(option, metrics) <= metrics.width / 2);
  return short.length < 2 ? bands : { ...bands, shortOptions: prepareBands(short, metrics) };
}

function fitBands({ bands, optionCount, columns }: Bands, available: number) {
  const shown: ShownBand[] = [];
  let remaining = available;
  let hidden = optionCount;
  for (const { options, firstHeight } of bands) {
    const height = choiceHeaderHeight + firstHeight;
    if (height > remaining) {
      continue;
    }
    shown.push({ options, heights: [firstHeight] });
    remaining -= height;
    hidden -= options.length;
  }
  return { shown, remaining, hidden, columns };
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
  const full = fitBands(choice, available);
  if (full.hidden === 0 || choice.shortOptions === undefined) {
    return full;
  }
  const short = fitBands(choice.shortOptions, available);
  short.hidden += choice.optionCount - choice.shortOptions.optionCount;
  // An option that cannot share a row must not force the remaining options to stack.
  return short.hidden < full.hidden ? short : full;
}

type ChoiceLayout = { rows: Row[]; bottom: number; hidden: number };

function timelineChoiceLayout(
  choice: Choice,
  top: number,
  available: number,
  metrics: ChoiceMetrics,
): ChoiceLayout {
  const { shown, remaining, hidden, columns } = fitChoice(choice, available);
  const columnWidth = metrics.width / columns;
  if (hidden === 0) {
    expandBands(shown, remaining, columns, metrics);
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

export { choiceHeaderHeight, prepareTimelineChoice, timelineChoiceLayout };
export type { Row };
