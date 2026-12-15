import { expect, it, vi } from "vite-plus/test";

import type { OverlayFrame } from "./overlay-frame";
import { surfaceOpacity } from "./surface-opacity";
import { nextTimelineFrame, previewDeadline, surfacePlan } from "./surface-plan";
import { surfaceSize } from "./surface-size";

vi.setConfig({ testTimeout: 5000 });
const alert = { text: "Move", instruction: undefined, remainingMs: 2000 };
const frame: OverlayFrame = {
  alerts: [alert],
  timeline: [],
  scale: 100,
  style: "light",
  timelineDensity: "comfortable",
  surfaceSizes: surfaceSize.defaults,
  surfaceOpacity: surfaceOpacity.defaults,
};

it("carries small scheduling delays forward without replaying missed frames", () => {
  const first = nextTimelineFrame(0, 60, undefined);
  const second = nextTimelineFrame(first + 2, 60, first);
  expect(second).toBeCloseTo(33.33, 2);
  expect(nextTimelineFrame(second + 4, 60, second)).toBeCloseTo(50, 2);
  expect(nextTimelineFrame(115, 60, second)).toBeCloseTo(131.67, 2);
  expect(nextTimelineFrame(130, 30, 140)).toBeCloseTo(163.33, 2);
});

it("keeps an alert image stable until its membership or visible content changes", () => {
  const initial = surfacePlan("alerts", frame, 0, false),
    later = surfacePlan(
      "alerts",
      { ...frame, elapsedMs: 500, alerts: [{ ...alert, remainingMs: 1500 }] },
      0,
      false,
    ),
    expired = surfacePlan("alerts", frame, 2000, false);
  expect(later.key).toBe(initial.key);
  expect(initial.nextChangeMs).toBe(2000);
  expect(later.nextChangeMs).toBe(1500);
  expect(expired.empty).toBe(true);
  expect(expired.key).not.toBe(initial.key);
  expect(
    surfacePlan(
      "alerts",
      { ...frame, alerts: [{ text: "Stack", instruction: undefined }] },
      0,
      false,
    ).key,
  ).not.toBe(initial.key);
});

it("sleeps for empty and positioning surfaces while retaining timeline animation", () => {
  expect(surfacePlan("timeline", frame, 0, false)).toMatchObject({
    empty: true,
    animated: false,
    refreshMs: Infinity,
  });
  const visible = { ...frame, timeline: [{ label: "Hit", remaining: "", remainingMs: 3000 }] };
  expect(surfacePlan("timeline", visible, 0, false).animated).toBe(true);
  expect(surfacePlan("timeline", visible, 0, true).animated).toBe(false);
  expect(surfacePlan("alerts", frame, 0, true).nextChangeMs).toBeUndefined();
  expect(surfacePlan("alerts", frame, 0, false).refreshMs).toBe(1000);
});

it("refreshes paused training without animating or expiring the short sample", () => {
  const paused = { ...frame, playback: { sampledAtMs: 0, positionMs: 0, playing: false } };
  expect(surfacePlan("alerts", paused, 0, true)).toMatchObject({
    animated: false,
    refreshMs: 1000,
  });
  expect(surfacePlan("alerts", frame, 0, true).refreshMs).toBe(Infinity);
});

it("keeps a title-only timeline alive while a hidden timeline sleeps", () => {
  const titled = { ...frame, title: "Fight", elapsedMs: 30000 };
  expect(surfacePlan("timeline", titled, 0, false)).toMatchObject({
    empty: false,
    animated: false,
    refreshMs: 1000,
    nextChangeMs: 1000,
  });
  expect(surfacePlan("timeline", { ...titled, timelineVisible: false }, 0, false)).toMatchObject({
    empty: true,
    animated: false,
    refreshMs: Infinity,
  });
});

it("ignores sub-second input changes for idle whole-second countdowns", () => {
  const label = "Later";
  const plan = (remainingMs: number, relative = false) =>
    surfacePlan(
      "timeline",
      { ...frame, timeline: [{ label, remaining: "", remainingMs, relative }] },
      0,
      false,
    );
  const initial = plan(25000);
  expect(plan(24100)).toMatchObject({
    key: initial.key,
    rowKey: initial.rowKey,
    nextChangeMs: 100,
  });
  expect(plan(24000).key).not.toBe(initial.key);
  expect(plan(24100, true).rowKey).not.toBe(plan(25000, true).rowKey);
});
it("redraws a countdown at tenths while static alerts keep sleeping", () => {
  const timed = { ...frame, alerts: [{ ...alert, remainingMs: 8000, countdownRemainingMs: 5100 }] };
  const initial = surfacePlan("alerts", timed, 0, false);
  expect(initial).toMatchObject({ animated: false, nextChangeMs: 100 });
  expect(surfacePlan("alerts", timed, 20, false).key).toBe(initial.key);
  expect(surfacePlan("alerts", timed, 100, false).key).not.toBe(initial.key);
  expect(surfacePlan("alerts", timed, 6000, false).nextChangeMs).toBe(2000);
  expect(surfacePlan("alerts", timed, 0, true).nextChangeMs).toBeUndefined();
});

it("animates the full 29.7 second cast independently of the upcoming bar range", () => {
  const cast = {
    label: "Mijin Gakure",
    remaining: "",
    active: true,
    durationMs: 29700,
    remainingMs: 29700,
  };
  const scene = { ...frame, timeline: [cast] };
  for (const age of [0, 10000, 14700, 29699]) {
    expect(surfacePlan("timeline", scene, age, false).animated).toBe(true);
  }
  expect(surfacePlan("timeline", scene, 29700, false).animated).toBe(false);
  expect(
    surfacePlan("timeline", { ...scene, timeline: [{ ...cast, active: false }] }, 0, false)
      .animated,
  ).toBe(false);
});

it.each([60, 90, 120, 144, 165, 240])(
  "carries the preview deadline across %i Hz refreshes",
  (hz) => {
    for (const fps of [30, 60]) {
      let deadline: number | undefined;
      let paints = 0;
      for (let i = 0; i < hz * 10; i += 1) {
        const now = (i * 1000) / hz;
        const next = previewDeadline(now, fps, deadline);
        if (next !== undefined) {
          deadline = next;
          paints += 1;
        }
      }
      expect(paints).toBe(fps * 10);
    }
  },
);

it("wakes when a scheduled route switches to tenths without a progress bar", () => {
  const scene: OverlayFrame = {
    ...frame,
    timeline: [
      {
        route: "unresolved",
        originBasis: "scheduled",
        remainingMs: 10000,
        label: "Move",
        remaining: "",
      },
    ],
  };
  const exact = surfacePlan("timeline", scene, 0, false);
  expect(exact).toMatchObject({ animated: false, nextChangeMs: 1 });
  const below = surfacePlan("timeline", scene, 1, false);
  expect(below.key).not.toBe(exact.key);
  expect(below.nextChangeMs).toBe(50);
  expect(surfacePlan("timeline", scene, 51, false).key).not.toBe(below.key);
});
