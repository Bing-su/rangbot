import type { DrawingCanvas } from "./canvas-context";
import { type OverlayFrame, type TimelineSignal, playbackAdvance } from "./overlay-frame";
import type { Row } from "./timeline-choice-layout";
import { timelineOptions } from "./timeline-options";
import {
  type MovingRow,
  type RowTransition,
  type ShownRow,
  exitRow,
  motionDurations,
  overlaps,
  retargetRow,
  rowMotionActive,
  settleRows,
  shownRow,
} from "./timeline-row-motion";
type Status = NonNullable<OverlayFrame["timelineStatus"]>;

type State = {
  key: string;
  at: number;
  rows: Map<string, MovingRow>;
  exits: Map<string, MovingRow>;
  status: Status;
  nextChange: number;
  notices: Map<string, { signal: TimelineSignal; at: number }>;
};

const states = new WeakMap<DrawingCanvas, State>();
const noticeMs = 2000;

function captureNotices(state: State, previous: Status | undefined, language: string) {
  const { status, at: now } = state;
  // A seek, resize or new encounter establishes a baseline, not a fresh transition.
  if (previous === undefined) {
    return;
  }
  for (const signal of status.signals) {
    const prior = previous.signals.find(({ id }) => id === signal.id);
    if (
      prior?.icon !== signal.icon ||
      prior.confirmedOption !== signal.confirmedOption ||
      prior.iteration !== signal.iteration ||
      prior.persistent !== signal.persistent
    ) {
      state.notices.set(signal.id, { signal, at: now });
    }
  }
  const before = previous.originMs;
  const after = status.originMs;
  if (
    status.clockKey === previous.clockKey &&
    before !== undefined &&
    after !== undefined &&
    Math.abs(before - after) >= 750
  ) {
    const seconds = ((before - after) / 1000).toLocaleString(language, {
      signDisplay: "always",
      maximumFractionDigits: 1,
    });
    state.notices.set("sync", {
      signal: {
        id: "sync",
        label: status.synchronizationLabel.replace("{time}", seconds),
        icon: "ui.clock",
      },
      at: now,
    });
  }
  for (const [id, { at }] of state.notices) {
    const obsolete = id !== "sync" && !status.signals.some((signal) => signal.id === id);
    if (obsolete || now - at >= noticeMs) {
      state.notices.delete(id);
    }
  }
}

function transitionSource(
  row: Row,
  previous: State | undefined,
  selected: ReadonlyMap<string, TimelineSignal>,
) {
  if (row.entry.id === undefined || previous === undefined) {
    return undefined;
  }
  const exact = previous.rows.get(row.entry.id) ?? previous.exits.get(row.entry.id);
  if (
    exact !== undefined ||
    selected.size === 0 ||
    row.entry.transitionId === undefined ||
    row.entry.route === "unresolved"
  ) {
    return exact;
  }
  for (const moving of previous.rows.values()) {
    const candidate = moving.row;
    if (
      candidate.optionKey !== undefined &&
      selected.has(candidate.optionKey) &&
      candidate.entry.transitionId === row.entry.transitionId
    ) {
      return moving;
    }
  }
  return undefined;
}

function confirmedOptions(
  status: Status,
  previous: Status | undefined,
): Map<string, TimelineSignal> {
  const selections = new Map<string, TimelineSignal>();
  for (const signal of status.signals) {
    if (
      signal.confirmedOption !== undefined &&
      previous?.signals.some((prior) => prior.confirmedOption === signal.confirmedOption) !== true
    ) {
      selections.set(signal.confirmedOption, signal);
    }
  }
  return selections;
}

type TimelineMotion = {
  rows: ShownRow[];
  past: { label: string; age: number; opacity: number }[];
  notices: { signal: TimelineSignal; highlight: number }[];
};

function moveRows(
  state: State,
  previous: State | undefined,
  rows: Row[],
  transition: RowTransition,
  selected: ReadonlyMap<string, TimelineSignal>,
) {
  const consumed = new Set<MovingRow>();
  const shown: ShownRow[] = [];
  for (const row of rows) {
    if (row.entry.id === undefined) {
      shown.push({ ...row });
      continue;
    }
    const source = transitionSource(row, previous, selected);
    if (source !== undefined) {
      consumed.add(source);
    }
    const moving = retargetRow(row, source, transition);
    state.rows.set(row.entry.id, moving);
    const displayed = shownRow(moving, transition.now, transition.width);
    // Confirmed mechanics always have their live label and time visible during entry.
    shown.push(
      row.entry.route !== "unresolved" && row.entry.kind === "event"
        ? { ...displayed, opacity: 1 }
        : displayed,
    );
  }

  return { shown, consumed };
}

function removeRows(
  state: State,
  previous: State,
  consumed: Set<MovingRow>,
  duration: number,
  selections: ReadonlyMap<string, TimelineSignal> | undefined,
) {
  const { status, at: now } = state;
  for (const [id, moving] of [...previous.rows, ...previous.exits]) {
    if (state.rows.has(id) || consumed.has(moving)) {
      continue;
    }
    if (duration > 0 && status.completed[id] === undefined) {
      const key = moving.row.optionKey;
      const exit = exitRow(
        moving,
        now,
        duration,
        key === undefined ? undefined : selections?.get(key),
      );
      if (now - exit.at < exit.duration) {
        state.exits.set(id, exit);
      }
    }
  }
}

function recentRows(
  state: State,
  duration: number,
  offset: number,
  slots: number,
): TimelineMotion["past"] {
  if (slots === 0) {
    return [];
  }
  const past = Object.entries(state.status.completed).flatMap(([id, item]) => {
    const age = item.age + offset;
    if (state.rows.has(id) || age >= timelineOptions.historyMs) {
      return [];
    }
    return [
      {
        label: item.label,
        age,
        opacity:
          duration === 0 ? 0.65 : 0.65 * Math.min(1, (timelineOptions.historyMs - age) / 400),
      },
    ];
  });
  past.sort((left, right) => left.age - right.age);
  return past.slice(0, slots);
}

function visibleNotices(state: State, duration: number): TimelineMotion["notices"] {
  const now = state.at;
  const ordered = [...state.notices.values()];
  ordered.sort((left, right) => right.at - left.at);
  const notices = ordered.map(({ signal, at }) => ({
    signal,
    highlight: duration > 0 ? Math.min(1, (noticeMs - (now - at)) / 400) : 0,
  }));
  for (const signal of state.status.signals) {
    if (signal.persistent === true && !state.notices.has(signal.id)) {
      notices.push({ signal, highlight: 0 });
    }
  }
  return notices;
}

function createMotionState(
  key: string,
  now: number,
  status: Status,
  previous: State | undefined,
): State {
  return {
    key,
    at: now,
    rows: new Map(),
    exits: new Map(),
    nextChange: Infinity,
    notices: new Map(previous?.notices),
    status,
  };
}

function finishMotion(state: State, pastSlots: number, duration: number, offset: number) {
  const now = state.at;
  const past = recentRows(state, duration, offset, pastSlots);
  const notices = visibleNotices(state, duration);
  for (const { at } of state.notices.values()) {
    const expires = at + noticeMs;
    const fadeAt = expires - 400;
    state.nextChange = Math.min(state.nextChange, duration === 0 ? expires : Math.max(now, fadeAt));
  }
  for (const { age } of past) {
    state.nextChange = Math.min(
      state.nextChange,
      now + Math.min(100, timelineOptions.historyMs - age),
    );
    if (duration > 0 && age >= timelineOptions.historyMs - 400) {
      state.nextChange = now;
    }
  }
  return { past, notices };
}
function composeRows(
  state: State,
  previous: State | undefined,
  rows: Row[],
  transition: RowTransition,
  structure: boolean,
) {
  const { now, width, minimumTop, duration } = transition;
  const selections = confirmedOptions(state.status, previous?.status);
  const { shown, consumed } = moveRows(state, previous, rows, transition, selections);
  settleRows(state.rows, shown, transition);
  const exits: ShownRow[] = [];
  if (previous !== undefined) {
    removeRows(state, previous, consumed, duration, structure ? selections : undefined);
    for (const [id, moving] of state.exits) {
      const exit = shownRow(moving, now, width);
      if (exit.top < minimumTop || shown.some((row) => overlaps(row, exit, width))) {
        state.exits.delete(id);
      } else {
        exits.push(exit);
      }
    }
  }
  return [...exits, ...shown];
}

function planMotion(
  canvas: DrawingCanvas,
  frame: OverlayFrame,
  rows: Row[],
  width: number,
  pastSlots: number = timelineOptions.defaults.history,
  minimumTop = 0,
): TimelineMotion & { commit: () => void } {
  const { renderAtMs, timelineStatus: status, timelineKey, playback } = frame;
  if (
    renderAtMs === undefined ||
    status === undefined ||
    timelineKey === undefined ||
    frame.positioning === true
  ) {
    return {
      rows,
      past: [],
      notices: [],
      commit: () => {
        states.delete(canvas);
      },
    };
  }
  const options = frame.timelineOptions ?? timelineOptions.defaults;
  const key = JSON.stringify([
    timelineKey,
    width,
    frame.surfaceSizes.timeline.height,
    frame.language,
    frame.timelineDensity,
    options.motion,
  ]);
  const stored = states.get(canvas);
  const previous = stored?.key === key ? stored : undefined;
  // A seek changes the key. Between seeks the sampled playback clock can only advance.
  const now =
    playback === undefined
      ? renderAtMs
      : Math.max(previous?.at ?? 0, playback.positionMs + playbackAdvance(playback, renderAtMs));
  const state = createMotionState(key, now, status, previous);
  if (options.structure) {
    captureNotices(state, previous?.status, frame.language ?? "en");
  } else {
    state.notices.clear();
  }
  const duration = motionDurations[options.motion];
  const transition = {
    now,
    width,
    minimumTop,
    duration,
    reduced: options.motion === "reduced",
    firstFrame: previous === undefined,
  };
  const displayed = composeRows(state, previous, rows, transition, options.structure);
  const { past, notices } = finishMotion(state, pastSlots, duration, frame.timeOffsetMs ?? 0);
  // The live surface scheduler expects a performance.now() deadline.
  state.nextChange = playback?.playing === false ? Infinity : renderAtMs + (state.nextChange - now);
  return {
    commit: () => {
      states.set(canvas, state);
    },
    rows: displayed,
    past,
    notices,
  };
}

function timelineMotionDeadline(canvas: DrawingCanvas): number {
  return states.get(canvas)?.nextChange ?? Infinity;
}
function timelineMotionActive(canvas: DrawingCanvas, now: number): boolean {
  const state = states.get(canvas);
  return (
    state !== undefined &&
    (state.exits.size > 0 ||
      now >= state.nextChange ||
      [...state.rows.values()].some((moving) => rowMotionActive(moving, state.at)))
  );
}

export { planMotion, timelineMotionActive, timelineMotionDeadline };
export type { TimelineMotion };
