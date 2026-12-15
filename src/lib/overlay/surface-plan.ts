import { alertCountdown } from "./alert-countdown";
import { type OverlayFrame, type TimelineRow, timelineEmpty } from "./overlay-frame";
import { countdownStep, progressRange } from "./timeline-countdown";
import type { TimelineViewport } from "./timeline-layout";
import { timelineOptions } from "./timeline-options";

type SurfacePlan = {
  empty: boolean;
  animated: boolean;
  nextChangeMs: number | undefined;
  refreshMs: number;
  key: string;
  rowKey: string;
};

function alertPlan(frame: OverlayFrame, age: number, paused: boolean) {
  const alerts = frame.alerts.filter(
    ({ remainingMs }) => remainingMs === undefined || remainingMs > age,
  );
  const expirations = alerts.flatMap(({ remainingMs }) =>
    remainingMs === undefined ? [] : [remainingMs - age],
  );
  const countdownActive = alerts.some(
    ({ countdownRemainingMs }) => countdownRemainingMs !== undefined && countdownRemainingMs > age,
  );
  return {
    rowKey: "",
    empty: alerts.length === 0,
    animated: false,
    changes: paused ? [] : [...expirations, ...(countdownActive ? [100] : [])],
    content: alerts.map((alert) =>
      Object.assign({}, alert, {
        remainingMs: undefined,
        countdownRemainingMs: undefined,
        countdown: alertCountdown(alert, age, frame.language),
      }),
    ),
  };
}

function staticRow(row: TimelineRow) {
  return row.relative === true ? row : { ...row, remainingMs: undefined };
}
function staticTimeline(rows: OverlayFrame["timeline"], visible?: Visible) {
  if (visible !== undefined) {
    return visible.rows.map((row) => ({ ...row, entry: staticRow(row.entry) }));
  }
  return rows.map((item) =>
    item.kind === "choice"
      ? {
          ...item,
          options: item.options.map((option) => ({
            ...option,
            actions: option.actions.map(staticRow),
          })),
        }
      : staticRow(item),
  );
}
// Live surfaces retain an immutable row array until a new engine snapshot arrives.
function indexTimeline(rows: OverlayFrame["timeline"], visible?: Visible) {
  const actions = rows.flatMap((item) =>
    item.kind === "choice" ? item.options.flatMap((option) => option.actions) : [item],
  );
  const timers = actions.flatMap((row) =>
    row.remainingMs === undefined || row.relative === true ? [] : [{ row, due: row.remainingMs }],
  );
  return {
    timers,
    // Ticking times are compared at display precision below. Fixed offsets are labels.
    key: JSON.stringify([visible?.hasIcons, staticTimeline(rows, visible)]),
  };
}
const snapshots = new WeakMap<OverlayFrame["timeline"], ReturnType<typeof indexTimeline>>();

function countdownChanges(
  snapshot: ReturnType<typeof indexTimeline>,
  frame: OverlayFrame,
  age: number,
  elapsed: number,
  layoutDeadline: number,
) {
  const options = frame.timelineOptions ?? timelineOptions.defaults;
  const labels: number[] = [];
  let next = frame.title === undefined ? Infinity : 1000 - (elapsed % 1000);
  for (const { due, row } of snapshot.timers) {
    const remaining = Math.max(0, due - age);
    const { value, decimals, delay } = countdownStep(remaining, options);
    labels.push(value, decimals);
    if (remaining === 0) {
      continue;
    }
    const range = progressRange(row, options);
    next = Math.min(next, Math.max(1, delay));
    if (range !== undefined && remaining > range) {
      next = Math.min(next, remaining - range);
    }
  }
  return { labels, changes: [Math.min(next, layoutDeadline - age)] };
}

type Visible = TimelineViewport["visible"];
function timelineSnapshot(frame: OverlayFrame, visible?: Visible) {
  const entries = visible?.entries ?? frame.timeline;
  let snapshot = snapshots.get(entries);
  if (snapshot === undefined) {
    snapshot = indexTimeline(entries, visible);
    snapshots.set(entries, snapshot);
  }
  return snapshot;
}

function completionLabels(status: OverlayFrame["timelineStatus"]) {
  return Object.entries(status?.completed ?? {}).map(([id, item]) => [id, item.label]);
}

function timelinePlan(
  frame: OverlayFrame,
  age: number,
  paused: boolean,
  motion: boolean,
  visible?: Visible,
) {
  const empty = timelineEmpty(frame);
  const options = frame.timelineOptions ?? timelineOptions.defaults;
  const elapsed = (frame.elapsedMs ?? 0) + age;
  const snapshot = timelineSnapshot(frame, visible);
  const animated =
    !paused &&
    !empty &&
    (motion ||
      snapshot.timers.some(
        ({ row, due }) => due > age && due - age <= (progressRange(row, options) ?? 0),
      ));
  // Continuous frames already redraw every tick. Only idle countdowns need a wake-up.
  const { labels, changes } =
    paused || empty || animated
      ? { labels: paused ? snapshot.timers.map(({ due }) => due - age) : [], changes: [] }
      : countdownChanges(snapshot, frame, age, elapsed, visible?.until ?? Infinity);
  return {
    empty,
    animated,
    changes,
    rowKey: snapshot.key,
    content: {
      title: frame.title,
      density: frame.timelineDensity,
      options,
      timelineKey: frame.timelineKey,
      paused,
      missingPaths: visible?.missingPaths,
      minimumTop: visible?.minimumTop,
      seconds: frame.title === undefined || empty ? undefined : Math.floor(elapsed / 1000),
      labels,
      signals: frame.timelineStatus?.signals,
      completed: completionLabels(frame.timelineStatus),
      phase: frame.timelineStatus?.phase,
      origin: frame.timelineStatus?.originMs,
    },
  };
}

function surfacePlan(
  surface: "timeline" | "alerts",
  frame: OverlayFrame,
  age: number,
  paused: boolean,
  motion = false,
  visible?: Visible,
): SurfacePlan {
  const { empty, animated, changes, content, rowKey } =
    surface === "timeline"
      ? timelinePlan(frame, age, paused, motion, visible)
      : alertPlan(frame, age, paused);
  return {
    empty,
    animated,
    nextChangeMs: changes.some(Number.isFinite) ? Math.min(...changes) : undefined,
    // A paused training window still renews its native lease. Reuse the shared pixels
    // after a host stall, while one-shot samples and positioning stay idle.
    refreshMs: empty || (paused && frame.playback === undefined) ? Infinity : 1000,
    rowKey,
    key: JSON.stringify({
      empty,
      positioning: frame.positioning,
      size: frame.surfaceSizes[surface],
      opacity: frame.surfaceOpacity[surface],
      scale: frame.scale,
      style: frame.style,
      maximumHeight: frame.maximumHeight,
      language: frame.language,
      content,
    }),
  };
}

function nextTimelineFrame(now: number, fps: number, lastDeadline: number | undefined): number {
  const interval = 1000 / fps;
  if (lastDeadline === undefined || now < lastDeadline || now >= lastDeadline + interval) {
    // Resume from the current time after dropping a frame or waking an idle surface.
    return now + interval;
  }
  return lastDeadline + interval;
}

// Animation timestamps can land slightly before a fractional frame boundary.
function previewDeadline(
  now: number,
  fps: number,
  deadline: number | undefined,
): number | undefined {
  if (deadline !== undefined && now + 0.5 < deadline) {
    return undefined;
  }
  return nextTimelineFrame(Math.max(now, deadline ?? now), fps, deadline);
}
export { nextTimelineFrame, previewDeadline, surfacePlan };
