import type { DrawingCanvas } from "./canvas-context";
import { type OverlayFrame, type TimelineRow, timelineEmpty } from "./overlay-frame";
import {
  type Choice,
  type ChoiceMetrics,
  type Row,
  allocateChoices,
  choiceHeaderHeight,
  timelineChoiceLayout,
} from "./timeline-choice-layout";
import { numberFormat } from "./timeline-countdown";
import { type ChoiceGeometry, measureChoices } from "./timeline-measure";
import { timelineOptions } from "./timeline-options";
import {
  type RowOrder,
  emphasizeRows,
  isConfirmed,
  isMarker,
  orderTimeline,
} from "./timeline-order";

type Entry = TimelineRow;

type Layout = {
  rows: Row[];
  top: number;
  ordinal: number;
  hidden: number;
  priorityHeight: number;
  choiceHeight: number;
  contentLimit: number;
};

const pastRowHeight = 18;

const nowLineHeight = 18;

const nowThreshold = 220;

const layoutCache = new WeakMap<
  ChoiceGeometry,
  {
    key: string;
    from: number;
    until: number;
    layout: ReturnType<typeof visibleRows>;
  }
>();

const rowHeight = (entry: Entry, ordinal: number, stride: number) => {
  if (isMarker(entry)) {
    return 22;
  }
  return stride + (entry.relative !== true && ordinal < 2 ? 4 : 0);
};

const priorityRowHeight = (entry: Entry, ordinal: number, stride: number) =>
  rowHeight(entry, ordinal, stride) + (entry.group === undefined ? 0 : 6);

const reservePriorityRows = (entries: readonly Entry[], stride: number, available: number) => {
  const reservations = new Map<Entry, number>();
  let height = 0;
  let shown = 0;
  for (const entry of entries) {
    const required = priorityRowHeight(entry, shown, stride);
    if (height + required > available) {
      reservations.set(entry, 0);
      continue;
    }
    reservations.set(entry, required);
    height += required;
    shown += 1;
  }
  return { reservations, height };
};

const beginLayout = (
  hasTitle: boolean,
  top: number,
  limit: number,
  priorityHeight: number,
  choiceHeight: number,
): Layout => {
  const freeAfterPriority = limit - top - priorityHeight;
  // A titled timeline can show its omission count in the header if the last row is needed.
  const overflowHeight =
    !hasTitle && choiceHeight > freeAfterPriority && freeAfterPriority >= choiceHeaderHeight
      ? choiceHeaderHeight
      : 0;
  return {
    rows: [],
    top,
    ordinal: 0,
    hidden: 0,
    priorityHeight,
    choiceHeight,
    contentLimit: limit - overflowHeight,
  };
};

const appendChoice = (
  layout: Layout,
  group: Choice,
  metrics: ChoiceMetrics,
  allocation: number | undefined,
) => {
  layout.choiceHeight -= group.firstActionsHeight;
  const space = Math.max(0, layout.contentLimit - layout.top - layout.priorityHeight);
  // Spend spare height on deeper rows only once later groups have their first actions.
  const available = allocation ?? space - layout.choiceHeight;
  const choice = timelineChoiceLayout(group, layout.top, available, metrics);
  layout.rows.push(...choice.rows);
  layout.top = choice.bottom;
  layout.hidden += choice.hidden;
};

const appendEntry = (
  layout: Layout,
  entry: Entry,
  stride: number,
  priority: number | undefined,
) => {
  if (priority === 0) {
    return;
  }
  const { rows, ordinal, contentLimit } = layout;
  const height =
    priority === undefined
      ? rowHeight(entry, ordinal, stride)
      : priority - (entry.group === undefined ? 0 : 6);
  const gap = entry.group !== undefined && entry.group !== rows.at(-1)?.entry.group ? 6 : 0;
  const top = layout.top + gap;
  layout.priorityHeight -= priority ?? 0;
  const rowLimit =
    contentLimit - layout.priorityHeight - (priority === undefined ? layout.choiceHeight : 0);
  if (top + height > rowLimit) {
    return;
  }
  rows.push({ entry, top, height, ordinal });
  layout.top = top + height;
  if (!isMarker(entry) && entry.relative !== true) {
    layout.ordinal += 1;
  }
};

const finishLayout = ({ rows, hidden, top, ordinal }: Layout, limit: number) => {
  if (hidden === 0) {
    return { rows };
  }
  const missingPaths = `… (+${hidden})`;
  if (top + choiceHeaderHeight <= limit) {
    rows.push({
      entry: { kind: "truncated", label: missingPaths, remaining: "" },
      top,
      height: choiceHeaderHeight,
      ordinal,
    });
    return { rows };
  }
  return { rows, missingPaths };
};

const addTimeGap = (rows: Row[], frame: OverlayFrame, limit: number): Row[] => {
  const label = frame.timelineStatus?.gapLabel;
  const height = 18;
  const last = rows.at(-1);
  if (label === undefined || last === undefined || last.top + last.height + height > limit) {
    return rows;
  }
  for (const [index, next] of rows.entries()) {
    const previous = rows[index - 1];
    if (
      previous === undefined ||
      previous.width !== undefined ||
      next.width !== undefined ||
      !isConfirmed(previous.entry) ||
      !isConfirmed(next.entry) ||
      previous.entry.active === true ||
      next.entry.active === true
    ) {
      continue;
    }
    const gap = (next.entry.remainingMs ?? 0) - (previous.entry.remainingMs ?? 0);
    if (gap >= 8000) {
      const seconds = numberFormat(frame.language ?? "en", 0).format(gap / 1000);
      return [
        ...rows.slice(0, index),
        {
          entry: { kind: "gap", label: label.replace("{time}", seconds), remaining: "" },
          top: next.top,
          height,
          ordinal: next.ordinal,
        },
        ...rows.slice(index).map((row) => Object.assign({}, row, { top: row.top + height })),
      ];
    }
  }
  return rows;
};

const bottomPadding = 8;

function placeRows(
  layout: Layout,
  { metrics, groups }: ChoiceGeometry,
  { entries }: RowOrder,
  reservations: ReadonlyMap<Entry, number>,
) {
  const free = layout.contentLimit - layout.top - layout.priorityHeight;
  const allocations =
    groups.size > 1 && free < layout.choiceHeight
      ? allocateChoices(groups.values(), free)
      : undefined;
  for (const entry of entries) {
    if (entry.kind !== "choice") {
      appendEntry(layout, entry, metrics.stride, reservations.get(entry));
    } else {
      const group = groups.get(entry.id);
      if (group !== undefined) {
        appendChoice(
          layout,
          group,
          metrics,
          allocations === undefined ? undefined : (allocations.get(group) ?? 0),
        );
      }
    }
  }
  return layout;
}

function reserveHeader(
  frame: OverlayFrame,
  maximumHeight: number,
  geometry: ChoiceGeometry,
  order: RowOrder,
) {
  const { priority } = order;
  const { metrics, firstActionsHeight } = geometry;
  const { stride } = metrics,
    limit = maximumHeight - bottomPadding,
    first = priority[0],
    hasTitle = frame.title !== undefined,
    firstHeight = first === undefined ? 0 : priorityRowHeight(first, 0, stride),
    headerBottom = hasTitle ? Math.max(38, Math.min(44, limit - firstHeight)) : 6,
    { reservations, height } = reservePriorityRows(priority, stride, limit - headerBottom),
    history = (frame.timelineOptions ?? timelineOptions.defaults).history;
  const base = {
    headerBottom,
    reservations,
    height,
    limit,
    top: headerBottom,
    showNow: false,
    pastSlots: 0,
  };
  if (
    frame.timelineStatus === undefined ||
    frame.positioning === true ||
    maximumHeight < nowThreshold
  ) {
    return base;
  }
  // Only near the threshold can the extra header displace previously visible rows.
  // Use the actual lane widths, wrapping, markers and gaps from the normal layout.
  let protectedHeight = height;
  if (maximumHeight < nowThreshold + nowLineHeight + history * pastRowHeight) {
    const baselineLimit = nowThreshold - bottomPadding;
    const baseline = reservePriorityRows(priority, stride, baselineLimit - headerBottom);
    const placed = placeRows(
      beginLayout(hasTitle, headerBottom, baselineLimit, baseline.height, firstActionsHeight),
      geometry,
      order,
      baseline.reservations,
    );
    protectedHeight = Math.max(height, placed.top - headerBottom);
  }
  const afterNow = limit - headerBottom - nowLineHeight;
  if (afterNow < protectedHeight) {
    return base;
  }
  const reserved = Math.max(protectedHeight, height + firstActionsHeight);
  const slots = Math.floor((afterNow - reserved) / pastRowHeight);
  const pastSlots = Math.max(0, Math.min(history, slots));
  return {
    ...base,
    showNow: true,
    pastSlots,
    top: headerBottom + nowLineHeight + pastSlots * pastRowHeight,
  };
}

const visibleRows = (frame: OverlayFrame, maximumHeight: number, geometry: ChoiceGeometry) => {
  const order = orderTimeline(frame);
  const { until } = order;
  const { firstActionsHeight, hasIcons } = geometry;
  const { headerBottom, reservations, height, limit, showNow, pastSlots, top } = reserveHeader(
    frame,
    maximumHeight,
    geometry,
    order,
  );
  const layout = placeRows(
    beginLayout(frame.title !== undefined, top, limit, height, firstActionsHeight),
    geometry,
    order,
    reservations,
  );
  const visible = finishLayout(layout, limit);
  const rows = showNow ? addTimeGap(visible.rows, frame, limit) : visible.rows;
  return {
    ...visible,
    rows: emphasizeRows(rows),
    headerBottom,
    pastSlots,
    showNow,
    minimumTop: top,
    hasIcons,
    entries: rows.map((row) => row.entry),
    until,
  };
};

const layoutFor = (
  frame: OverlayFrame,
  maximumHeight: number,
  geometry: ChoiceGeometry,
): ReturnType<typeof visibleRows> => {
  const offset = frame.timeOffsetMs ?? 0;
  const key = JSON.stringify([
    maximumHeight,
    frame.title !== undefined,
    frame.positioning,
    frame.language,
    frame.timelineStatus?.gapLabel,
    frame.timelineOptions?.history,
  ]);
  const cached = layoutCache.get(geometry);
  if (cached?.key === key && offset >= cached.from && offset < cached.until) {
    return cached.layout;
  }
  const layout = visibleRows(frame, maximumHeight, geometry);
  layoutCache.set(geometry, {
    key,
    from: offset,
    until: layout.until,
    layout,
  });
  return layout;
};

type TimelineViewport = {
  scale: number;
  width: number;
  height: number;
  hasIcons: boolean;
  geometry: ChoiceGeometry | undefined;
  visible: ReturnType<typeof visibleRows>;
};
function timelineViewport(canvas: DrawingCanvas, frame: OverlayFrame): TimelineViewport {
  const scale = frame.scale / 100,
    width = frame.surfaceSizes.timeline.width / scale,
    maximumHeight = Math.min(
      frame.maximumHeight ?? 1600 / scale,
      frame.surfaceSizes.timeline.height / scale,
    ),
    height = timelineEmpty(frame) ? 1 : maximumHeight,
    measure = canvas.getContext("2d", { willReadFrequently: true }),
    hasIcons = frame.timeline.some((entry) =>
      entry.kind === "choice"
        ? entry.options.some(({ actions }) => actions.some(({ icon }) => icon !== undefined))
        : !isMarker(entry) && entry.icon !== undefined,
    ),
    geometry =
      height === 1 || measure === null
        ? undefined
        : measureChoices(measure, frame, width, hasIcons),
    visible =
      geometry === undefined
        ? {
            rows: [],
            entries: [],
            until: Infinity,
            minimumTop: 0,
            hasIcons: false,
            headerBottom: 0,
            pastSlots: 0,
            showNow: false,
          }
        : layoutFor(frame, maximumHeight, geometry);
  return { scale, width, height, hasIcons, geometry, visible };
}

export { timelineViewport, pastRowHeight, nowLineHeight };
export type { TimelineViewport };
