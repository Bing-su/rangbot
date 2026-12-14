import type { OverlayFrame, TimelineRow } from "./overlay-frame";
import type { Row } from "./timeline-choice-layout";
import { imminentMs, remainingTime } from "./timeline-countdown";
type Entry = TimelineRow;
type Item = OverlayFrame["timeline"][number];

const isMarker = (entry: Entry): boolean => entry.kind !== undefined && entry.kind !== "event";

const isConfirmed = (entry: Entry): boolean =>
  !isMarker(entry) && entry.relative !== true && entry.route !== "unresolved";

const focusRows = (rows: Row[]): Row[] => {
  const confirmed = rows.filter(({ entry }) => isConfirmed(entry));
  const first = confirmed[0]?.entry;
  if (first === undefined) {
    return rows;
  }
  const next = Math.min(...confirmed.map(({ entry }) => entry.remainingMs ?? Infinity));
  // Focus follows timing even when different labels require independent countdowns.
  return rows.map((row) => {
    const { entry } = row;
    let focused = entry.active === true;
    if (first.active !== true) {
      focused =
        next === Infinity ? entry === first : entry.remainingMs === next && isConfirmed(entry);
    }
    return focused ? { ...row, focused: true } : row;
  });
};

const groupSimultaneousRows = (rows: Row[]): Row[] => {
  return rows.map((row, index) => {
    const previous = rows[index - 1];
    if (
      previous?.entry.displayGroup === undefined ||
      row.entry.displayGroup !== previous.entry.displayGroup ||
      row.entry.active === true ||
      previous.entry.active === true ||
      row.entry.route === "unresolved" ||
      !isConfirmed(previous.entry) ||
      row.entry.remainingMs === undefined ||
      row.entry.remainingMs !== previous.entry.remainingMs ||
      row.entry.originBasis !== previous.entry.originBasis ||
      row.entry.countdownLabel !== previous.entry.countdownLabel
    ) {
      return row;
    }
    return Object.assign({}, row, { sharesCountdown: true });
  });
};

const isImminent = (entry: Entry, offset: number) =>
  (remainingTime(entry, offset) ?? Infinity) <= imminentMs;

const advanceImminent = (entries: Item[], offset: number) => {
  const firstChoice = entries.findIndex((entry) => entry.kind === "choice");
  if (firstChoice === -1) {
    return entries;
  }
  const next = entries.findIndex((entry) => entry.kind !== "choice" && isConfirmed(entry));
  const nextEntry = entries[next];
  if (
    next <= firstChoice ||
    nextEntry === undefined ||
    nextEntry.kind === "choice" ||
    !isImminent(nextEntry, offset)
  ) {
    return entries;
  }
  const intervening = entries.slice(firstChoice, next);
  if (
    intervening.some(
      (entry) => entry.kind !== "choice" && isMarker(entry) && entry.relative !== true,
    )
  ) {
    return entries;
  }
  return [
    ...entries.slice(0, firstChoice),
    ...entries.slice(next, next + 1),
    ...intervening,
    ...entries.slice(next + 1),
  ];
};

const orderedEntries = (timeline: readonly Item[], offset: number) => {
  const active = timeline.filter(
    (entry): entry is Entry => entry.kind !== "choice" && entry.active === true,
  );
  // Sort a filtered copy so the engine projection stays immutable.
  active.sort(
    (left, right) =>
      (left.remainingMs ?? 0) -
      (left.durationMs ?? 0) -
      ((right.remainingMs ?? 0) - (right.durationMs ?? 0)),
  );
  const pending = timeline.filter((entry) => entry.kind === "choice" || entry.active !== true);
  const standaloneOffset = (entry: Item) =>
    entry.kind !== "choice" && entry.relative === true && entry.group === undefined;
  return [
    ...active,
    ...advanceImminent(
      pending.filter((entry) => !standaloneOffset(entry)),
      offset,
    ),
    ...pending.filter(standaloneOffset),
  ];
};

const priorityEntries = (entries: readonly Item[], offset: number) => {
  const active = entries.filter(
    (entry): entry is Entry => entry.kind !== "choice" && entry.active === true,
  );
  const pending = entries.filter(
    (entry): entry is Entry =>
      entry.kind !== "choice" && entry.active !== true && isConfirmed(entry),
  );
  pending.sort((left, right) => (left.remainingMs ?? Infinity) - (right.remainingMs ?? Infinity));
  const priority = pending.filter(
    (entry, index) => (active.length === 0 && index === 0) || isImminent(entry, offset),
  );
  const nextChoice = entries.findIndex((entry) => entry.kind === "choice");
  const firstSelected = entries
    .slice(0, nextChoice === -1 ? entries.length : nextChoice)
    .find(
      (entry): entry is Entry =>
        entry.kind !== "choice" && entry.route === "selected" && entry.active !== true,
    );
  if (firstSelected !== undefined && !priority.includes(firstSelected)) {
    priority.push(firstSelected);
  }
  return [...active, ...priority];
};

const nextLayoutChange = (timeline: readonly Item[], offset: number) => {
  let edge = Infinity;
  for (const entry of timeline) {
    if (entry.kind === "choice" || !isConfirmed(entry) || entry.active === true) {
      continue;
    }
    const imminentAt = (entry.remainingMs ?? Infinity) - imminentMs;
    if (imminentAt > offset) {
      edge = Math.min(edge, imminentAt);
    }
  }
  return edge;
};

type RowOrder = { entries: Item[]; priority: Entry[]; until: number };

function orderTimeline(frame: OverlayFrame): RowOrder {
  const offset = frame.timeOffsetMs ?? 0;
  const entries = orderedEntries(frame.timeline, offset);
  return {
    entries,
    priority: priorityEntries(entries, offset),
    until: nextLayoutChange(frame.timeline, offset),
  };
}

function emphasizeRows(rows: Row[]): Row[] {
  return focusRows(groupSimultaneousRows(rows));
}

export { isMarker, isConfirmed, orderTimeline, emphasizeRows };
export type { RowOrder };
