import { expect, it, vi } from "vite-plus/test";

import type { OverlayFrame, TimelineRow, TimelineSignal } from "./overlay-frame";
import type { Row } from "./timeline-choice-layout";
import { planMotion, timelineMotionActive, timelineMotionDeadline } from "./timeline-motion";
import { timelineOptions } from "./timeline-options";

vi.setConfig({ testTimeout: 5000 });

function animateTimeline(...args: Parameters<typeof planMotion>) {
  const { commit, ...motion } = planMotion(...args);
  commit();
  return motion;
}

const frame: OverlayFrame = {
  timelineKey: "training",
  timelineStatus: {
    nowLabel: "Now",
    gapLabel: "· {time} s ·",
    clockKey: "fight",
    originMs: 0,
    synchronizationLabel: "Resynchronized {time} s",
    completed: {},
    signals: [],
  },
  surfaceOpacity: {
    alerts: { background: 100, content: 100 },
    timeline: { background: 100, content: 100 },
  },
  surfaceSizes: { alerts: { width: 480, height: 420 }, timeline: { width: 380, height: 440 } },
  alerts: [],
  scale: 100,
  style: "dark",
  timeline: [],
  timelineDensity: "comfortable",
};

const row = (entry: TimelineRow, top = 90): Row => ({ entry, top, height: 28, ordinal: 0 });

function recordingTimeline(structure = true) {
  const canvas = { width: 380, height: 440, getContext: () => null };
  return (
    rows: Row[],
    at: number,
    signals: TimelineSignal[] = [],
    motion: "smooth" | "none" = "smooth",
  ) => {
    if (frame.timelineStatus === undefined) {
      throw new Error("Timeline status is required");
    }
    return animateTimeline(
      canvas,
      {
        ...frame,
        timelineStatus: { ...frame.timelineStatus, signals },
        timelineOptions: { ...timelineOptions.defaults, motion, structure },
        renderAtMs: at,
      },
      rows,
      380,
    ).rows;
  };
}

it("discards motion from a superseded frame before paint", () => {
  const canvas = { width: 380, height: 440, getContext: () => null };
  const entry = { id: "one", label: "Hit", remaining: "" };
  const plan = (at: number, top: number) =>
    planMotion(canvas, { ...frame, renderAtMs: at }, [row(entry, top)], 380);
  plan(0, 90).commit();
  plan(100, 160);
  expect(plan(600, 90).rows[0]?.top).toBe(90);
});

it.each([true, false])("expands from the confirmed lane with structure set to %s", (structure) => {
  const render = recordingTimeline(structure);
  const forecast = {
    label: "Move",
    remaining: "",
    remainingMs: 6400,
    kind: "event",
    route: "unresolved",
    transitionId: "move",
  } as const;
  const confirmed = {
    id: "actual",
    label: "Move",
    kind: "event",
    route: "selected",
    transitionId: "move",
    remaining: "",
    remainingMs: 5700,
  } as const;
  const signal = {
    id: "choice",
    icon: "structure.selected",
    label: "Path 2 confirmed",
    confirmedOption: "right",
  } as const;
  render(
    [
      { ...row({ ...forecast, id: "future" }, 70), width: 190, left: 0 },
      { ...row({ ...forecast, id: "left" }, 100), width: 190, left: 0, optionKey: "left" },
      {
        ...row({ id: "right-heading", kind: "option", label: "Possibility 2", remaining: "" }, 140),
        width: 190,
        left: 190,
        optionKey: "right",
      },
      { ...row({ ...forecast, id: "right" }, 168), width: 190, left: 190, optionKey: "right" },
    ],
    0,
  );
  const first = render([row(confirmed)], 100, [signal]);
  expect(first.find(({ entry }) => entry.id === "actual")).toMatchObject({
    left: 190,
    width: 190,
    top: 168,
    opacity: 1,
    emphasis: 1,
    entry: { remainingMs: 5700 },
  });
  expect(first.find(({ entry }) => entry.id === "right-heading")?.entry).toMatchObject(
    structure
      ? {
          label: "Path 2 confirmed",
          icon: "structure.selected",
        }
      : { label: "Possibility 2" },
  );
  expect(first.find(({ entry }) => entry.id === "left")?.entry.remainingMs).toBeUndefined();
  expect(first.some(({ entry }) => entry.id === "right")).toBe(false);
  const middle = render([row(confirmed)], 225, [signal]).find(({ entry }) => entry.id === "actual");
  expect(middle?.width).toBeGreaterThan(190);
  expect(middle?.width).toBeLessThan(380);
  expect(render([row(confirmed)], 560, [signal])).toMatchObject([
    { top: 90, opacity: 1, emphasis: 0 },
  ]);
});

it("crossfades a repeat marker for 300 ms and updates it instantly with motion off", () => {
  const render = recordingTimeline();
  const first = row({ id: "loop", kind: "loop", label: "Repeat 1 / 3", remaining: "" });
  const second = row({ ...first.entry, label: "Repeat 2 / 3" });
  render([first], 0);
  render([second], 100);
  expect(render([second], 250)).toMatchObject([
    {
      entry: { label: "Repeat 2 / 3" },
      previousMarker: { label: "Repeat 1 / 3", opacity: 0.5 },
    },
  ]);
  expect(render([second], 410)[0]?.previousMarker).toBeUndefined();
  expect(render([first], 450, [], "none")[0]?.previousMarker).toBeUndefined();
});

it("restores state without replaying transient notices on seek and sleeps when disabled", () => {
  const canvas = { width: 380, height: 440, getContext: () => null };
  const status = frame.timelineStatus;
  if (status === undefined) {
    throw new Error("Missing test status");
  }
  const ended: TimelineSignal = { id: "loop", label: "Ended", icon: "structure.loop" };
  const stopped = { ...status, signals: [ended] };
  const render = (at: number, current: typeof status, key: string, structure = true) =>
    animateTimeline(
      canvas,
      {
        ...frame,
        timelineStatus: current,
        timelineKey: key,
        renderAtMs: at,
        timelineOptions: { ...timelineOptions.defaults, motion: "none", history: 0, structure },
      },
      [],
      380,
    );
  render(0, status, "play");
  expect(render(100, stopped, "play").notices).toMatchObject([{ signal: ended }]);
  expect(timelineMotionActive(canvas, 101)).toBe(false);
  expect(timelineMotionDeadline(canvas)).toBe(2100);
  expect(render(200, stopped, "seek").notices).toEqual([]);
  render(300, status, "off", false);
  render(400, stopped, "off", false);
  expect(timelineMotionActive(canvas, 401)).toBe(false);
  expect(timelineMotionDeadline(canvas)).toBe(Infinity);
});

it("keeps the confirmed lane readable when another event enters at the same time", () => {
  const render = recordingTimeline();
  const action = { kind: "event", label: "Move", remaining: "", transitionId: "move" } as const;
  render(
    [
      {
        ...row({ ...action, id: "left", route: "unresolved" }, 90),
        left: 0,
        width: 190,
        optionKey: "left",
      },
      {
        ...row({ ...action, id: "right", route: "unresolved" }, 90),
        left: 190,
        width: 190,
        optionKey: "right",
      },
    ],
    0,
  );
  const rows = [
    row({ kind: "event", id: "pulse", label: "Pulse", remaining: "", remainingMs: 500 }, 90),
    row({ ...action, id: "actual", route: "selected", remainingMs: 500 }, 118),
  ];
  const selected = {
    id: "path",
    label: "Right",
    icon: "structure.selected",
    confirmedOption: "right",
  } as const;
  for (const time of [100, 130, 178, 258, 434, 560]) {
    const shown = render(rows, time, [selected]);
    expect(shown.map(({ entry }) => entry.id)).toEqual(["pulse", "actual"]);
    expect(shown[0]).toMatchObject({ top: 90, opacity: 1 });
    expect(shown[1]).toMatchObject({ top: 118, opacity: 1 });
  }
});

it("freezes notice lifetime during pause and continues from the playback position", () => {
  const canvas = { width: 380, height: 440, getContext: () => null };
  const status = frame.timelineStatus;
  if (status === undefined) {
    throw new Error("Missing status");
  }
  const merge = { id: "path", icon: "structure.merge", label: "Merge" } as const;
  const render = (wall: number, position: number, playing: boolean) =>
    animateTimeline(
      canvas,
      {
        ...frame,
        renderAtMs: wall,
        playback: { sampledAtMs: wall, positionMs: position, playing },
        timelineStatus: { ...status, signals: position === 0 ? [] : [merge] },
      },
      [],
      380,
    );
  render(0, 0, true);
  render(100, 100, true);
  const paused = render(200, 200, false);
  expect(paused.notices).toMatchObject([{ signal: merge, highlight: 1 }]);
  expect(render(5200, 200, false)).toEqual(paused);
  expect(timelineMotionDeadline(canvas)).toBe(Infinity);
  render(5300, 200, true);
  expect(timelineMotionDeadline(canvas)).toBe(6800);
  expect(render(7200, 2100, true).notices).toEqual([]);
});

function historyScene() {
  const canvas = { width: 380, height: 440, getContext: () => null };
  const status = frame.timelineStatus;
  if (status === undefined) {
    throw new Error("Missing test status");
  }
  const hit = row({ kind: "event", id: "move", label: "Move", remaining: "", remainingMs: 0 });
  const snapshot = {
    ...frame,
    timelineStatus: { ...status, completed: { move: { age: 0, label: "Move" } } },
  };
  const render = (offset: number, visible: Row[] = [], slots = 1, width = 380) =>
    animateTimeline(
      canvas,
      { ...snapshot, renderAtMs: 1800 + offset, timeOffsetMs: offset },
      visible,
      width,
      slots,
    ).past;
  return { render, hit, canvas, snapshot };
}

it("uses confirmed history even when the hit was still visible at completion", () => {
  const { render, hit } = historyScene();
  expect(render(0, [hit])).toEqual([]);
  expect(render(100)).toMatchObject([{ label: "Move", age: 100 }]);
  expect(render(200, [], 0)).toEqual([]);
  expect(render(400)).toMatchObject([{ age: 400 }]);
  expect(render(500, [], 1, 280)).toMatchObject([{ age: 500 }]);
  expect(render(1999)).toMatchObject([{ age: 1999 }]);
  expect(render(2000)).toEqual([]);
});

it("uses the sampled playback offset during pause and clears stale history on seek or reset", () => {
  const { canvas, snapshot, render, hit } = historyScene();
  expect(render(200)).toMatchObject([{ age: 200 }]);
  const paused = { playing: false, positionMs: 2000, sampledAtMs: 2000 };
  const frozen = { ...snapshot, renderAtMs: 7000, playback: paused, timeOffsetMs: 200 };
  expect(animateTimeline(canvas, frozen, [], 380).past).toMatchObject([{ age: 200 }]);
  expect(animateTimeline(canvas, { ...frame, renderAtMs: 7100 }, [hit], 380).past).toEqual([]);
  expect(animateTimeline(canvas, { ...frame, renderAtMs: 7200 }, [], 380).past).toEqual([]);
  expect(
    animateTimeline(canvas, { ...frame, renderAtMs: 7300, timelineKey: "seek" }, [], 380).past,
  ).toEqual([]);
  expect(
    animateTimeline(canvas, { ...frame, renderAtMs: 7400, timelineStatus: undefined }, [], 380)
      .past,
  ).toEqual([]);
});

it("does not treat translated text as a new transition", () => {
  const canvas = { width: 380, height: 440, getContext: () => null };
  const status = frame.timelineStatus;
  if (status === undefined) {
    throw new Error("Missing status");
  }
  const render = (label: string, renderAtMs: number) =>
    animateTimeline(
      canvas,
      {
        ...frame,
        renderAtMs,
        timelineStatus: {
          ...status,
          signals: [{ id: "left", label, icon: "structure.selected", persistent: true }],
        },
      },
      [],
      380,
    );
  render("Left", 0);
  expect(render("왼쪽", 200).notices).toMatchObject([{ signal: { label: "왼쪽" }, highlight: 0 }]);
});

it("crossfades focus over 180 ms even without movement and reverses from the displayed color", () => {
  const render = recordingTimeline();
  const hit = row({ id: "hit", label: "Hit", kind: "event", remaining: "" });
  const focused = { ...hit, focused: true };
  expect(render([focused], 0)[0]?.focusAmount).toBe(1);
  render([hit], 100);
  expect(render([hit], 190)[0]?.focusAmount).toBe(0.5);
  expect(render([focused], 190)[0]?.focusAmount).toBe(0.5);
  expect(render([focused], 280)[0]?.focusAmount).toBe(0.75);
  expect(render([focused], 370)[0]?.focusAmount).toBe(1);
  expect(render([hit], 380, [], "none")[0]?.focusAmount).toBe(0);
});
