import type { TimelineSignal } from "./overlay-frame";
import type { Row } from "./timeline-choice-layout";

type Geometry = { top: number; left: number; width: number; height: number; opacity: number };
type MarkerChange = { label: string; at: number };
type MovingRow = {
  row: Row;
  from: Geometry;
  target: Geometry;
  at: number;
  duration: number;
  confirmationAt?: number | undefined;
  markerChange?: MarkerChange | undefined;
  focusChange?: { from: number; at: number } | undefined;
};
type ShownRow = Row & {
  focusAmount?: number;
  opacity?: number;
  emphasis?: number;
  previousMarker?: { label: string; opacity: number } | undefined;
};

const selectionMs = 450;
const markerMs = 300;
const focusMs = 180;

function focusAmount(moving: MovingRow, now: number): number {
  const target = Number(moving.row.focused === true);
  const change = moving.focusChange;
  if (change === undefined || now >= change.at + focusMs) {
    return target;
  }
  return change.from + ((target - change.from) * Math.max(0, now - change.at)) / focusMs;
}

function focusTransition(
  row: Row,
  source: MovingRow | undefined,
  now: number,
  duration: number,
  firstFrame: boolean,
) {
  if (firstFrame || duration === 0) {
    return undefined;
  }
  if (source === undefined) {
    return row.focused === true ? { at: now, from: 0 } : undefined;
  }
  if (source.row.focused === row.focused) {
    return source.focusChange;
  }
  return { at: now, from: focusAmount(source, now) };
}

function geometry(row: Row, width: number, opacity = 1): Geometry {
  return {
    top: row.top,
    left: row.left ?? 0,
    width: row.width ?? width,
    height: row.height,
    opacity,
  };
}

function sample({ at, duration, from, target }: MovingRow, now: number): Geometry {
  const progress = duration === 0 ? 1 : Math.min(1, Math.max(0, (now - at) / duration));
  const eased = 1 - (1 - progress) ** 3;
  return {
    top: from.top + (target.top - from.top) * eased,
    left: from.left + (target.left - from.left) * eased,
    width: from.width + (target.width - from.width) * eased,
    height: from.height + (target.height - from.height) * eased,
    opacity: from.opacity + (target.opacity - from.opacity) * progress,
  };
}

function hasMoved(left: Geometry, right: Geometry): boolean {
  return (
    left.top !== right.top ||
    left.left !== right.left ||
    left.width !== right.width ||
    left.height !== right.height
  );
}

function shownRow(moving: MovingRow, now: number, fullWidth: number): ShownRow {
  const { top, left, width, height, opacity } = sample(moving, now);
  const emphasis =
    moving.confirmationAt === undefined || moving.duration === 0
      ? 0
      : Math.max(0, 1 - (now - moving.confirmationAt) / selectionMs);
  const previousMarker =
    moving.markerChange !== undefined &&
    moving.duration > 0 &&
    now - moving.markerChange.at < markerMs
      ? { label: moving.markerChange.label, opacity: 1 - (now - moving.markerChange.at) / markerMs }
      : undefined;
  const focus = focusAmount(moving, now);
  if (moving.row.width === undefined && width === fullWidth) {
    return { ...moving.row, top, height, opacity, emphasis, previousMarker, focusAmount: focus };
  }
  return {
    ...moving.row,
    top,
    left,
    width,
    height,
    opacity,
    emphasis,
    previousMarker,
    focusAmount: focus,
  };
}

const motionDurations = { none: 0, brief: 180, smooth: 240, reduced: 250 } as const;

type RowTransition = {
  now: number;
  width: number;
  minimumTop: number;
  duration: number;
  reduced: boolean;
  firstFrame: boolean;
};

function retargetRow(
  row: Row,
  source: MovingRow | undefined,
  { width, now, duration, reduced, firstFrame }: RowTransition,
): MovingRow {
  const target = geometry(row, width);
  const from =
    source === undefined ? { ...target, opacity: firstFrame ? 1 : 0 } : sample(source, now);
  const confirmedCandidate = source?.row.optionKey !== undefined && row.optionKey === undefined;
  const focusChange = focusTransition(row, source, now, duration, firstFrame);
  const confirmationAt = confirmedCandidate && duration > 0 ? now : source?.confirmationAt;
  const markerChange =
    row.entry.kind === "loop" && source !== undefined && row.entry.label !== source.row.entry.label
      ? { label: source.row.entry.label, at: now }
      : source?.markerChange;
  if (
    source !== undefined &&
    duration > 0 &&
    source.duration > 0 &&
    source.target.opacity === 1 &&
    !hasMoved(source.target, target)
  ) {
    return { ...source, from: { ...source.from }, row, confirmationAt, markerChange, focusChange };
  }
  return {
    row,
    from: reduced ? { ...target, opacity: from.opacity } : from,
    target,
    at: now,
    duration: confirmedCandidate && duration === motionDurations.smooth ? 350 : duration,
    confirmationAt,
    focusChange,
    markerChange,
  };
}

function overlaps(a: Row, b: Row, width: number): boolean {
  const left = a.left ?? 0;
  const other = b.left ?? 0;
  return (
    a.top < b.top + b.height - 0.01 &&
    b.top < a.top + a.height - 0.01 &&
    left < other + (b.width ?? width) - 0.01 &&
    other < left + (a.width ?? width) - 0.01
  );
}

function conflicts(rows: Row[], width: number, minimumTop: number) {
  return rows.some(
    (row, index) =>
      row.top < minimumTop || rows.some((other, i) => i < index && overlaps(row, other, width)),
  );
}

// When a new mechanic occupies a moving lane, settle the vertical layout together.
// Preserve the lateral expansion of the chosen lane wherever it still fits.
function settleRows(
  rows: ReadonlyMap<string, MovingRow>,
  shown: ShownRow[],
  { width, minimumTop, now }: RowTransition,
): void {
  const movingRows = [...rows.values()].some(
    (moving) => now < moving.at + moving.duration && hasMoved(moving.from, moving.target),
  );
  if (!movingRows || !conflicts(shown, width, minimumTop)) {
    return;
  }
  for (const row of shown) {
    const moving = row.entry.id === undefined ? undefined : rows.get(row.entry.id);
    if (moving !== undefined) {
      moving.from.top = moving.target.top;
      row.top = moving.target.top;
      moving.from.height = moving.target.height;
      row.height = moving.target.height;
    }
  }
  if (conflicts(shown, width, minimumTop)) {
    for (const row of shown) {
      const moving = row.entry.id === undefined ? undefined : rows.get(row.entry.id);
      if (moving !== undefined) {
        moving.from.left = moving.target.left;
        row.left = moving.target.left;
        moving.from.width = moving.target.width;
        row.width = moving.target.width;
      }
    }
  }
}

function exitRow(
  moving: MovingRow,
  now: number,
  duration: number,
  signal: TimelineSignal | undefined,
): MovingRow {
  if (moving.target.opacity === 0) {
    return moving;
  }
  const from = sample(moving, now);
  const heading = signal !== undefined && moving.row.entry.kind === "option" ? signal : undefined;
  return {
    row: {
      ...moving.row,
      focused: false,
      entry: {
        ...moving.row.entry,
        active: false,
        route: "unresolved",
        label: heading?.label ?? moving.row.entry.label,
        icon: heading?.icon ?? moving.row.entry.icon,
        countdownLabel: undefined,
        remaining: "",
        remainingMs: undefined,
      },
    },
    from,
    target: { ...from, opacity: 0 },
    at: now,
    duration: heading === undefined ? Math.min(180, duration) : selectionMs,
    confirmationAt: heading === undefined ? undefined : now,
  };
}

function rowMotionActive(moving: MovingRow, at: number): boolean {
  if (moving.duration === 0) {
    return false;
  }
  const { focusChange, confirmationAt, markerChange, from, target } = moving;
  const focusing = focusChange !== undefined && at < focusChange.at + focusMs;
  const confirming = confirmationAt !== undefined && at < confirmationAt + selectionMs;
  const changingMarker = markerChange !== undefined && at < markerChange.at + markerMs;
  const movingOrFading =
    at < moving.at + moving.duration && (hasMoved(from, target) || from.opacity !== target.opacity);
  return focusing || confirming || changingMarker || movingOrFading;
}
export { shownRow, retargetRow, settleRows, overlaps, exitRow, rowMotionActive, motionDurations };
export type { MovingRow, RowTransition, ShownRow };
