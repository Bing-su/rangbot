import { expect, it, vi } from "vite-plus/test";

import { drawOverlay } from "./draw-overlay";
import type { OverlayFrame } from "./overlay-frame";
import { loadIcon } from "./overlay-icons";
import { surfaceOpacity } from "./surface-opacity";
import { surfaceSize } from "./surface-size";

vi.setConfig({ testTimeout: 5000 });
vi.mock("./overlay-icons", () => ({ loadIcon: vi.fn<() => Promise<unknown>>(async () => ({})) }));

const recordingCanvas = () => {
    const labels: { text: string; color: string }[] = [],
      positions: { text: string; x: number; y: number }[] = [],
      alignments: string[] = [],
      fonts: string[] = [],
      rectangles: { x: number; y: number; width: number; height: number; color: string }[] = [],
      context = {
        fillStyle: "",
        textAlign: "left",
        font: "",
        clearRect: vi.fn<() => void>(),
        fillRect(x: number, y: number, width: number, height: number) {
          rectangles.push({ x, y, width, height, color: this.fillStyle });
        },
        resetTransform: vi.fn<() => void>(),
        scale: vi.fn<() => void>(),
        save: vi.fn<() => void>(),
        restore: vi.fn<() => void>(),
        translate: vi.fn<() => void>(),
        beginPath: vi.fn<() => void>(),
        roundRect:
          vi.fn<(x: number, y: number, width: number, height: number, radii: number) => void>(),
        fill: vi.fn<() => void>(),
        strokeText: vi.fn<() => void>(),
        drawImage: vi.fn<() => void>(),
        fillText(text: string, x: number, y: number) {
          labels.push({ text, color: this.fillStyle });
          positions.push({ text, x, y });
          alignments.push(this.textAlign);
          fonts.push(this.font);
        },
        measureText: vi.fn<(text: string) => { width: number }>((text) => ({
          width: text.length * 8,
        })),
      },
      stub = { width: 0, height: 0, getContext: () => context };
    // The stub records text placement without requiring a browser's rasterizer.
    return {
      labels,
      positions,
      images: context.drawImage,
      backgrounds: context.roundRect,
      alignments,
      fonts,
      rectangles,
      measure: context.measureText,
      // The stub exposes the drawing operations exercised by this test.
      // oxlint-disable-next-line typescript/no-unsafe-type-assertion
      canvas: stub as unknown as HTMLCanvasElement,
    };
  },
  frame: OverlayFrame = {
    surfaceSizes: surfaceSize.defaults,
    surfaceOpacity: surfaceOpacity.defaults,
    alerts: ["info", "alert", "alarm"].map((text) => ({ text, instruction: undefined })),
    timeline: Array.from({ length: 20 }, (_, index) => ({
      label: `Future ${index}`,
      remaining: "10",
      remainingMs: 10000,
    })),
    northLabel: "N",
    overflowLabel: (count) => `+${count} more`,
    scale: 100,
    style: "dark",
    timelineDensity: "compact",
  };

it("gives timeline and alerts independent space and bounds rows by height", async () => {
  const timeline = recordingCanvas(),
    alerts = recordingCanvas();
  await drawOverlay(timeline.canvas, frame, "timeline");
  await drawOverlay(alerts.canvas, frame, "alerts");
  expect(timeline.labels.length).toBeGreaterThan(20);
  expect(timeline.labels.length).toBeLessThan(40);
  expect(timeline.canvas.height).toBe(440);
  expect(alerts.labels.map(({ text }) => text)).toEqual(["info", "alert", "alarm"]);
  expect(alerts.canvas.height).toBe(440);
  timeline.labels.length = 0;
  await drawOverlay(timeline.canvas, { ...frame, maximumHeight: 160 }, "timeline");
  expect(timeline.labels.length).toBeLessThan(20);
  expect(timeline.canvas.height).toBeLessThanOrEqual(160);
});

it("pins overlapping active mechanics in start order before nearer events and previews", async () => {
  const { labels, canvas } = recordingCanvas();
  await drawOverlay(canvas, {
    ...frame,
    maximumHeight: 100,
    timeline: [
      { label: "Choice", remaining: "", relative: true, remainingMs: 1000 },
      { label: "Soon", remaining: "", remainingMs: 100 },
      { label: "Newer", remaining: "", active: true, durationMs: 2000, remainingMs: 1000 },
      { label: "Older", remaining: "", active: true, durationMs: 10_000, remainingMs: 5000 },
    ],
  });
  expect(labels.map(({ text }) => text)).toEqual(["Older", "5.0", "Newer", "1.0", "Soon", "0.1"]);
});

it("keeps physical bounds as rows disappear and uses distinct full-row timer tracks", async () => {
  const { labels, rectangles, canvas } = recordingCanvas(),
    sized = {
      ...frame,
      surfaceSizes: { timeline: { width: 640, height: 520 }, alerts: { width: 700, height: 300 } },
      timeline: [
        { label: "Active", remaining: "", active: true, durationMs: 10_000, remainingMs: 5000 },
        { label: "Next", remaining: "", remainingMs: 15_000 },
        { label: "Relative", remaining: "", relative: true, remainingMs: 4200 },
      ],
    };
  await drawOverlay(canvas, sized);
  expect(
    rectangles.filter((rect) => rect.color === "#7ddcdf18").every((rect) => rect.width === 628),
  ).toBe(true);
  expect(
    rectangles.filter((rect) => rect.height === 2).map(({ width, color }) => ({ width, color })),
  ).toEqual([
    { width: 314, color: "#ffbd76" },
    { width: 314, color: "#7ddcdf" },
  ]);
  expect(labels.map(({ text }) => text)).toContain("+4.2");
  await drawOverlay(canvas, { ...sized, title: "Still running", timeline: [] });
  expect([canvas.width, canvas.height]).toEqual([640, 520]);
  await drawOverlay(canvas, { ...sized, scale: 150 });
  expect([canvas.width, canvas.height]).toEqual([640, 520]);
});

it("uses severity colors, expires alerts and preserves arrival order when overflowing", async () => {
  const { labels, canvas } = recordingCanvas();
  await drawOverlay(
    canvas,
    {
      ...frame,
      maximumHeight: 180,
      timeOffsetMs: 1000,
      alerts: [
        { text: "Expired", severity: "alarm", instruction: undefined, remainingMs: 500 },
        { text: "Info", severity: "info", instruction: undefined },
        { text: "Warning", severity: "alert", instruction: undefined },
        { text: "Alarm", severity: "alarm", instruction: undefined },
        ...Array.from({ length: 10 }, (_, index) => ({
          text: `Later ${index}`,
          instruction: undefined,
        })),
      ],
    },
    "alerts",
  );
  expect(labels.slice(0, 3)).toEqual([
    { text: "Info", color: "#f1f5f9" },
    { text: "Warning", color: "#ffe08a" },
    { text: "Alarm", color: "#ff9692" },
  ]);
  expect(labels.map(({ text }) => text)).toEqual(["Info", "Warning", "Alarm", "+10 more"]);
  expect(canvas.height).toBeLessThanOrEqual(180);
});

it("uses the full height when all alerts fit without an overflow count", async () => {
  const { labels, canvas } = recordingCanvas();
  await drawOverlay(canvas, { ...frame, maximumHeight: 124 }, "alerts");
  expect(labels.map(({ text }) => text)).toEqual(["info", "alert", "alarm"]);
  expect(canvas.height).toBeLessThanOrEqual(124);
});

it("restores left text alignment after drawing a centered overflow count", async () => {
  const { alignments, canvas } = recordingCanvas();
  await drawOverlay(canvas, { ...frame, maximumHeight: 80 }, "alerts");
  await drawOverlay(canvas, { ...frame, alerts: frame.alerts.slice(0, 1) }, "alerts");
  expect(alignments.at(-1)).toBe("left");
});

it("gives all branch candidates equal weight and emphasizes the next known events", async () => {
  const { fonts, canvas } = recordingCanvas();
  await drawOverlay(canvas, {
    ...frame,
    timeline: [
      ...Array.from({ length: 4 }, () => ({
        label: "Candidate",
        relative: true,
        remaining: "",
        remainingMs: 1000,
      })),
      { label: "Known first", remaining: "", remainingMs: 2000 },
      { label: "Known second", remaining: "", remainingMs: 3000 },
    ],
  });
  expect(fonts.slice(0, 4).every((font) => font.startsWith("600 "))).toBe(true);
  expect(fonts.slice(4).every((font) => font.startsWith("400 "))).toBe(true);
});

it("reuses alert text geometry across countdown, theme and height changes", async () => {
  const { canvas, measure, labels } = recordingCanvas();
  await drawOverlay(canvas, frame, "alerts");
  const measured = measure.mock.calls.length;
  await drawOverlay(
    canvas,
    {
      ...frame,
      timeOffsetMs: 1000,
      style: "light",
      maximumHeight: 80,
      alerts: frame.alerts.map((alert) => Object.assign({}, alert, { remainingMs: 10000 })),
    },
    "alerts",
  );
  expect(measured).toBeGreaterThan(0);
  expect(measure).toHaveBeenCalledTimes(measured);
  expect(canvas.width).toBe(560);
  expect(labels.at(-1)?.text).toBe("+2 more");
});

it("draws separate clock countdowns, clamps at zero and retains the plain spoken text", async () => {
  const { canvas, labels, images, fonts, alignments, backgrounds, positions } = recordingCanvas();
  const timed = {
    ...frame,
    alerts: [
      { text: "Move", instruction: undefined, remainingMs: 8000, countdownRemainingMs: 5100 },
    ],
  };
  await drawOverlay(canvas, timed, "alerts");
  await drawOverlay(canvas, { ...timed, timeOffsetMs: 1100 }, "alerts");
  await drawOverlay(canvas, { ...timed, timeOffsetMs: 6000 }, "alerts");
  expect(labels.map(({ text }) => text)).toEqual(["Move", "5.1", "Move", "4.0", "Move", "0.0"]);
  expect(loadIcon).toHaveBeenCalledWith("ui.clock", "#f1f5f9");
  expect(images).toHaveBeenCalledTimes(3);
  expect(alignments).toEqual(["left", "right", "left", "right", "left", "right"]);
  for (const [index, [left, , width]] of backgrounds.mock.calls.entries()) {
    expect(positions[index * 2 + 1]?.x).toBe(left + width - 9);
  }
  expect(fonts).toEqual(
    Array.from({ length: 3 }, () => ["600 20px sans-serif", "600 18px monospace"]).flat(),
  );
  expect(timed.alerts[0]?.text).toBe("Move");
});

it("keeps countdown geometry fixed across digit changes and reserves it when wrapping", async () => {
  const { canvas, positions, measure } = recordingCanvas(),
    timed = {
      ...frame,
      surfaceSizes: { ...frame.surfaceSizes, alerts: { width: 240, height: 440 } },
      alerts: [
        { text: "A long combat instruction", instruction: undefined, countdownRemainingMs: 10_000 },
      ],
    };
  await drawOverlay(canvas, timed, "alerts");
  const initial = [...positions],
    measured = measure.mock.calls.length;
  positions.length = 0;
  await drawOverlay(canvas, { ...timed, timeOffsetMs: 100 }, "alerts");
  expect(measure).toHaveBeenCalledTimes(measured);
  expect(positions.slice(0, -1)).toEqual(initial.slice(0, -1));
  expect(positions.at(-1)).toEqual({ ...initial.at(-1), text: "9.9" });
  expect(initial.at(-1)?.text).toBe("10.0");
  expect(initial.length).toBeGreaterThan(2);
  const timer = initial.at(-1);
  expect(timer).toBeDefined();
  for (const line of initial.slice(0, -1)) {
    expect(line.x + line.text.length * 8).toBeLessThan((timer?.x ?? 0) - 22);
  }
});

it("keeps countdown text visible and reports a failed clock image", async () => {
  vi.mocked(loadIcon).mockResolvedValueOnce(undefined);
  const { canvas, labels } = recordingCanvas();
  const failed = await drawOverlay(
    canvas,
    { ...frame, alerts: [{ text: "Move", instruction: undefined, countdownRemainingMs: 3200 }] },
    "alerts",
  );
  expect(failed).toBe(true);
  expect(labels.map(({ text }) => text)).toEqual(["Move", "3.2"]);
});

it("remeasures text when scale changes inside fixed alert bounds", async () => {
  const { canvas, measure } = recordingCanvas();
  await drawOverlay(canvas, frame, "alerts");
  const measured = measure.mock.calls.length;
  await drawOverlay(canvas, { ...frame, scale: 150 }, "alerts");
  expect(measure.mock.calls.length).toBeGreaterThan(measured);
  expect([canvas.width, canvas.height]).toEqual([560, 440]);
});

it("remeasures translated text but still expires alerts using the current display time", async () => {
  const { canvas, measure, labels } = recordingCanvas(),
    initial = { ...frame, alerts: [{ text: "Move", instruction: undefined, remainingMs: 1000 }] };
  await drawOverlay(canvas, initial, "alerts");
  const measured = measure.mock.calls.length;
  await drawOverlay(
    canvas,
    { ...initial, alerts: [{ ...initial.alerts[0], text: "회피", instruction: undefined }] },
    "alerts",
  );
  expect(measure.mock.calls.length).toBeGreaterThan(measured);
  labels.length = 0;
  await drawOverlay(canvas, { ...initial, timeOffsetMs: 1000 }, "alerts");
  expect(labels).toEqual([]);
  expect(canvas.height).toBe(1);
});

it("bounds cached text revisions instead of retaining every changing message", async () => {
  const { canvas, measure } = recordingCanvas(),
    original = { ...frame, alerts: [{ text: "Original", instruction: undefined }] };
  await drawOverlay(canvas, original, "alerts");
  await drawOverlay(
    canvas,
    {
      ...frame,
      alerts: Array.from({ length: 65 }, (_, index) => ({
        text: `HP ${index}`,
        instruction: undefined,
      })),
    },
    "alerts",
  );
  const measured = measure.mock.calls.length;
  await drawOverlay(canvas, original, "alerts");
  expect(measure.mock.calls.length).toBeGreaterThan(measured);
});
