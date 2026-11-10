import { expect, it, vi } from "vite-plus/test";

import type { OverlayFrame } from "./overlay-frame";
import { surfaceOpacity } from "./surface-opacity";
import { surfacePlan } from "./surface-plan";
import { surfaceSize } from "./surface-size";

vi.setConfig({ testTimeout: 5000 });
const alert = { text: "Move", instruction: undefined, remainingMs: 2000 };
const frame: OverlayFrame = {
  alerts: [alert],
  timeline: [],
  northLabel: "N",
  overflowLabel: (count) => `More: ${count}`,
  scale: 100,
  style: "light",
  timelineDensity: "comfortable",
  surfaceSizes: surfaceSize.defaults,
  surfaceOpacity: surfaceOpacity.defaults,
};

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

it("keeps a title-only timeline alive while a hidden timeline sleeps", () => {
  const titled = { ...frame, title: "Fight", elapsedMs: 30000 };
  expect(surfacePlan("timeline", titled, 0, false)).toMatchObject({
    empty: false,
    animated: true,
    refreshMs: 1000,
  });
  expect(surfacePlan("timeline", { ...titled, timelineVisible: false }, 0, false)).toMatchObject({
    empty: true,
    animated: false,
    refreshMs: Infinity,
  });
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
