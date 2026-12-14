import { expect, it, vi } from "vite-plus/test";

import type { DrawingContext } from "./canvas-context";
import { createOverlayRenderer } from "./draw-overlay";
import type { OverlayFrame, TimelineChoice, TimelineRow } from "./overlay-frame";
import type { IconLoader } from "./overlay-icons";
import { surfaceOpacity } from "./surface-opacity";
import { surfacePlan } from "./surface-plan";
import { surfaceSize } from "./surface-size";
import { timelineViewport } from "./timeline-layout";
import { timelineOptions } from "./timeline-options";
import { visibleAlerts } from "./visible-alerts";

vi.setConfig({ testTimeout: 5000 });
// SAFETY: The recording canvas records the image passed to drawImage without accessing DOM image properties.
// oxlint-disable-next-line typescript/no-unsafe-type-assertion
const decodedIcon = { complete: true } as HTMLImageElement;
const loadIcon = vi.fn<IconLoader>(async () => decodedIcon);
const drawOverlay = createOverlayRenderer(loadIcon);

const recordingCanvas = (
    textWidth: (text: string, font: string) => number = (text) => text.length * 8,
  ) => {
    const labels: { text: string; color: string }[] = [],
      positions: { text: string; x: number; y: number; maxWidth: number | undefined }[] = [],
      alignments: string[] = [],
      fonts: string[] = [],
      rectangles: { x: number; y: number; width: number; height: number; color: string }[] = [],
      context = {
        fillStyle: "",
        textAlign: "left" as const,
        textBaseline: "alphabetic" as const,
        font: "",
        globalAlpha: 1,
        globalCompositeOperation: "source-over" as const,
        lineCap: "butt" as const,
        lineJoin: "miter" as const,
        lineWidth: 1,
        strokeStyle: "",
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
        closePath: vi.fn<() => void>(),
        moveTo: vi.fn<() => void>(),
        lineTo: vi.fn<() => void>(),
        arc: vi.fn<() => void>(),
        roundRect: vi.fn<DrawingContext["roundRect"]>(),
        fill: vi.fn<() => void>(),
        stroke: vi.fn<() => void>(),
        strokeText: vi.fn<() => void>(),
        strokeRect: vi.fn<() => void>(),
        drawImage: vi.fn<() => void>(),
        fillText(text: string, x: number, y: number, maxWidth?: number) {
          labels.push({ text, color: this.fillStyle });
          positions.push({ text, x, y, maxWidth });
          alignments.push(this.textAlign);
          fonts.push(this.font);
        },
        measureText: vi.fn<(this: { font: string }, text: string) => { width: number }>(
          function (text) {
            return { width: textWidth(text, this.font) };
          },
        ),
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
      canvas: stub,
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
    scale: 100,
    style: "dark",
    timelineDensity: "compact",
  };

it("moves a surviving occurrence without retaining a cancelled prediction as history", async () => {
  const { canvas, positions } = recordingCanvas();
  const drawAt = async (input: OverlayFrame) => {
    positions.length = 0;
    await drawOverlay(canvas, input);
  };
  const yOf = (label: string) => positions.find(({ text }) => text === label)?.y;
  const old = {
    kind: "event",
    id: "old",
    label: "Completed hit",
    remaining: "",
    remainingMs: 100,
  } as const;
  const cancelled = { ...old, id: "cancelled", label: "Cancelled prediction", remainingMs: 3000 };
  const next = { ...old, id: "next", label: "Next hit", remainingMs: 4000 };
  const encounter = {
    ...frame,
    title: "Fight",
    timelineKey: "encounter",
    renderAtMs: 0,
    timeline: [old, cancelled, next],
    timelineStatus: {
      nowLabel: "Now",
      gapLabel: "· {time} s ·",
      clockKey: "fight",
      originMs: 0,
      synchronizationLabel: "Resynchronized {time} s",
      completed: {},
      signals: [],
    },
  } satisfies OverlayFrame;
  await drawAt(encounter);
  const originalY = yOf("Next hit") ?? 0;
  const after = {
    ...encounter,
    timeline: [{ ...next, remainingMs: 3800 }],
    timelineStatus: {
      ...encounter.timelineStatus,
      completed: { old: { age: 100, label: old.label } },
    },
  };
  await drawAt({ ...after, renderAtMs: 200 });
  expect(yOf("Next hit")).toBe(originalY);
  expect(yOf("Completed hit")).toBeLessThan(yOf("Now") ?? 0);
  await drawAt({ ...after, renderAtMs: 300, timeOffsetMs: 100 });
  const animatedY = yOf("Next hit") ?? 0;
  expect(animatedY).toBeLessThan(originalY);
  expect(positions.at(-1)?.text).toBe("3.7");
  await drawAt({ ...after, renderAtMs: 600, timeOffsetMs: 400 });
  expect(yOf("Next hit")).toBeLessThan(animatedY);
  expect(yOf("Cancelled prediction")).toBeUndefined();
});

it("keeps simultaneous authored mechanics separate while sharing their timer", async () => {
  const { canvas, labels, rectangles } = recordingCanvas();
  const timer = {
    remaining: "",
    remainingMs: 5500,
    displayGroup: "overlap",
    countdownLabel: "Impact",
  };
  await drawOverlay(canvas, {
    ...frame,
    timeline: [
      { ...timer, label: "Raidwide" },
      { ...timer, label: "Spread" },
      { ...timer, label: "Move", remainingMs: 6000 },
    ],
  });
  expect(labels.map(({ text }) => text).filter((label) => label !== "")).toEqual([
    "Raidwide",
    "Impact 5.5",
    "Spread",
    "Move",
    "Impact 6.0",
  ]);
  expect(rectangles.filter(({ height }) => height === 2)).toHaveLength(2);
});

function choice(
  id: string,
  actions: readonly string[],
  firstFollowUp?: TimelineRow,
  icon?: TimelineRow["icon"],
): TimelineChoice {
  return {
    kind: "choice",
    id,
    options: actions.map((label, index) => {
      const first: TimelineRow = {
        kind: "event",
        label,
        icon,
        relative: true,
        remainingMs: 2500,
        remaining: "",
      };
      return {
        label: `Path ${index + 1}`,
        actions: index === 0 && firstFollowUp !== undefined ? [first, firstFollowUp] : [first],
        omitted: 0,
      };
    }),
  };
}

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

it("keeps an active mechanic and counts hidden paths in the header when no row fits", async () => {
  const { canvas, labels } = recordingCanvas();
  await drawOverlay(canvas, {
    ...frame,
    title: "Fight",
    scale: 150,
    timelineDensity: "comfortable",
    surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 380, height: 120 } },
    timeline: [
      { label: "Active", remaining: "", active: true, durationMs: 4000, remainingMs: 2000 },
      choice("first", ["Left", "Right"]),
    ],
  });
  expect(labels.map(({ text }) => text)).toEqual(["Fight", "00:00", "… (+2)", "Active", "2.0"]);
});

it.each([
  { swap: false, remainingMs: 1000, timer: "1.0" },
  { swap: true, remainingMs: 1000, timer: "1.0" },
  { swap: false, remainingMs: 11000, timer: "11" },
  { swap: true, remainingMs: 11000, timer: "11" },
])(
  "gives the only row to the nearest action at $remainingMs ms (swap $swap)",
  async ({ swap, remainingMs, timer }) => {
    const { canvas, labels } = recordingCanvas();
    const selected = {
      kind: "event",
      label: "Selected path",
      route: "selected",
      remaining: "",
      remainingMs: 12500,
    } as const;
    const nearest = {
      kind: "event",
      label: "Dodge now",
      route: "common",
      remaining: "",
      remainingMs,
    } as const;
    await drawOverlay(canvas, {
      ...frame,
      title: "Fight",
      scale: 150,
      timelineDensity: "comfortable",
      surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 380, height: 120 } },
      timeline: swap ? [nearest, selected] : [selected, nearest],
    });
    expect(labels.map(({ text }) => text)).toEqual(["Fight", "00:00", "Dodge now", timer]);
  },
);

it("wraps the complete active mechanic and retains its countdown at the minimum surface size", async () => {
  const { canvas, positions } = recordingCanvas();
  await drawOverlay(canvas, {
    ...frame,
    title: "Fight",
    scale: 150,
    timelineDensity: "comfortable",
    surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 240, height: 120 } },
    timeline: [
      {
        kind: "event",
        label: "Serpentine Scourge Left",
        icon: "mechanic.move",
        remaining: "",
        remainingMs: 2800,
        durationMs: 4000,
        active: true,
      },
    ],
  });
  const mechanic = positions.slice(2);
  expect(mechanic.map(({ text }) => text)).toEqual(["Serpentine", "Scourge Left", "2.8"]);
  expect(mechanic.every(({ maxWidth }) => maxWidth === undefined)).toBe(true);
  expect(mechanic[0]?.y).toBeLessThan(mechanic[1]?.y ?? 0);
  expect(mechanic[1]?.y).toBe(mechanic[2]?.y);
});

it("prioritizes the same confirmed action on both fresh and interpolated countdowns", async () => {
  for (const offset of [0, 2000]) {
    const { canvas, labels } = recordingCanvas();
    // The display clock can advance without receiving another combat input.
    // oxlint-disable-next-line no-await-in-loop
    await drawOverlay(canvas, {
      ...frame,
      title: "Fight",
      elapsedMs: 3000 - offset,
      timeOffsetMs: offset,
      surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 400, height: 160 } },
      timeline: [
        choice("first", ["Left", "Right"]),
        { label: "Next action", remaining: "", remainingMs: 9000 + offset },
      ],
    });
    expect(labels.slice(2, 4).map(({ text }) => text)).toEqual(["Next action", "9.0"]);
  }
});

it("reserves space for every imminent action ahead of candidates", async () => {
  const { canvas, labels } = recordingCanvas();
  await drawOverlay(canvas, {
    ...frame,
    title: "Fight",
    timelineDensity: "comfortable",
    surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 500, height: 160 } },
    timeline: [
      { label: "First attack", remaining: "", remainingMs: 2000 },
      choice("dodge", ["Left", "Right"]),
      { label: "Second attack", remaining: "", remainingMs: 8000 },
    ],
  });
  expect(labels.map(({ text }) => text)).toEqual([
    "Fight",
    "00:00",
    "First attack",
    "2.0",
    "Second attack",
    "8.0",
    "… (+2)",
  ]);
});

it("keeps the layout between frames and promotes a mechanic at the imminent boundary", async () => {
  const { canvas, labels } = recordingCanvas();
  const snapshot: OverlayFrame = {
    ...frame,
    title: "Fight",
    surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 400, height: 160 } },
    timeline: [
      choice("first", ["Left", "Right"]),
      { label: "Next action", remaining: "", remainingMs: 10200, originBasis: "scheduled" },
    ],
  };
  await drawOverlay(canvas, snapshot);
  expect(labels[2]?.text).not.toBe("Next action");
  labels.length = 0;
  await drawOverlay(canvas, { ...snapshot, timeOffsetMs: 201 });
  expect(labels.slice(2, 4)).toEqual([
    { text: "Next action", color: "#f8fafc" },
    { text: "~10.0", color: "#aecaf3" },
  ]);
});

it("spends spare height on follow-ups after reserving space for later first actions", async () => {
  const { canvas, labels } = recordingCanvas();
  const followUp = {
    kind: "event",
    relative: true,
    remaining: "",
    remainingMs: 6000,
  } as const;
  await drawOverlay(canvas, {
    ...frame,
    title: "Fight",
    timelineDensity: "comfortable",
    surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 500, height: 182 } },
    timeline: [
      choice("first", ["Left", "Right"], { ...followUp, label: "Dodge" }),
      choice("second", ["Inside", "Outside"], { ...followUp, label: "Spread" }),
    ],
  });
  expect(labels.map(({ text }) => text)).toEqual([
    "Fight",
    "00:00",
    "Path 1",
    "Left",
    "+2.5",
    "Dodge",
    "+6.0",
    "Path 2",
    "Right",
    "+2.5",
    "Path 1 (+1)",
    "Inside",
    "+2.5",
    "Path 2",
    "Outside",
    "+2.5",
  ]);
});

it("lets narrow candidates wrap at full glyph width and places their timers on a separate line", async () => {
  const { canvas, positions } = recordingCanvas();
  const timeline = [
    choice(
      "scourge",
      ["Serpentine Scourge Left", "Serpentine Scourge Right", "Serpentine Scourge Ahead"],
      undefined,
      "mechanic.stack",
    ),
  ];
  await drawOverlay(canvas, {
    ...frame,
    scale: 150,
    surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 240, height: 450 } },
    timeline,
  });
  const timers = positions.filter(({ text }) => text === "+2.5");
  const directions = positions.filter(({ text }) => / (Left|Right|Ahead)$/.test(text));
  expect(directions.map(({ text }) => text.split(" ").at(-1))).toEqual(["Left", "Right", "Ahead"]);
  expect(
    directions.every(
      ({ maxWidth }, index) =>
        maxWidth === undefined && (timers[index]?.y ?? 0) > (directions[index]?.y ?? 0),
    ),
  ).toBe(true);
});

it("reuses choice text measurements across animated frames even for offscreen groups", async () => {
  const { canvas, measure } = recordingCanvas();
  const dense = {
    ...frame,
    surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 500, height: 160 } },
    timeline: Array.from({ length: 100 }, (_, index) => choice(String(index), ["Left", "Right"])),
  };
  await drawOverlay(canvas, dense);
  const measured = measure.mock.calls.length;
  expect(measured).toBeGreaterThan(0);
  await drawOverlay(canvas, { ...dense, timeOffsetMs: 750 });
  expect(measure).toHaveBeenCalledTimes(measured);
  await drawOverlay(canvas, { ...dense, timeline: structuredClone(dense.timeline) });
  expect(measure).toHaveBeenCalledTimes(measured);
  await drawOverlay(canvas, { ...dense, scale: 125 });
  expect(measure.mock.calls.length).toBeGreaterThan(measured);
});

it("keeps the first action of three candidates ahead of distant regular rows", async () => {
  const { canvas, labels } = recordingCanvas();
  await drawOverlay(canvas, {
    ...frame,
    title: "Fight",
    timelineDensity: "comfortable",
    surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 320, height: 240 } },
    timeline: [
      { label: "Soon", remaining: "", remainingMs: 2500 },
      ...Array.from({ length: 5 }, (_, index) => ({
        label: `Distant ${index}`,
        remaining: "",
        remainingMs: 15_000 + index * 1000,
      })),
      choice("later", ["Move to the north", "Spread", "Stack"]),
    ],
  });
  expect(labels.map(({ text }) => text)).toEqual([
    "Fight",
    "00:00",
    "Soon",
    "2.5",
    "Path 1",
    "Move to the north",
    "+2.5",
    "Path 2",
    "Spread",
    "+2.5",
    "Path 3",
    "Stack",
    "+2.5",
  ]);
});

it("keeps three short paths when a wider path starts fitting in two columns", () => {
  const { canvas } = recordingCanvas();
  const timeline = [choice("paths", ["Left", "Back", "Move", "A".repeat(17)])];
  for (const width of [420, 423, 424, 450]) {
    const { visible } = timelineViewport(canvas, {
      ...frame,
      title: "Fight",
      timelineDensity: "comfortable",
      surfaceSizes: { ...frame.surfaceSizes, timeline: { width, height: 120 } },
      timeline,
    });
    const hits = visible.entries.filter((item) => item.kind === "event");
    expect(hits.map((item) => item.label)).toEqual(["Left", "Back", "Move"]);
  }
});

const namedStatus = {
  phase: "Opening",
  nowLabel: "Now",
  gapLabel: "Gap",
  clockKey: "fight",
  originMs: 0,
  synchronizationLabel: "Sync",
  signals: [],
  completed: {},
};

it("preserves visible path count across consecutive choices and header changes", () => {
  const { canvas } = recordingCanvas();
  const timeline = [
    choice("first", ["A".repeat(70), "B".repeat(70)]),
    choice("next", ["Left", "Back"]),
  ];
  const count = (width: number, height: number) => {
    const { visible } = timelineViewport(canvas, {
      ...frame,
      title: "Fight",
      timelineStatus: namedStatus,
      timelineDensity: "comfortable",
      surfaceSizes: { ...frame.surfaceSizes, timeline: { width, height } },
      timeline,
    });
    expect(visible.rows.every((row) => row.top + row.height <= height - 8)).toBe(true);
    return visible.entries.filter((item) => item.kind === "option").length;
  };
  expect(count(240, 142)).toBe(2);
  expect(count(240, 144)).toBe(2);
  expect(count(300, 128)).toBe(2);
  expect(count(304, 128)).toBe(2);
  let previous = 0;
  for (let height = 120; height <= 400; height += 1) {
    const paths = count(240, height);
    expect(paths).toBeGreaterThanOrEqual(previous);
    previous = paths;
  }
  expect(previous).toBe(4);
});

it("counts omitted candidates across successive choices in one place", async () => {
  const { canvas, labels } = recordingCanvas();
  await drawOverlay(canvas, {
    ...frame,
    title: "Fight",
    surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 750, height: 120 } },
    timeline: [
      choice("first", ["Left", "Right"]),
      choice("second", ["North", "South"]),
      choice("third", ["Inside", "Outside"]),
    ],
  });
  expect(labels.map(({ text }) => text)).toEqual([
    "Fight",
    "00:00",
    "Path 1",
    "Left",
    "+2.5",
    "Path 2",
    "Right",
    "+2.5",
    "… (+4)",
  ]);
});

it("uses the header count if an omission row would replace a candidate's first action", async () => {
  const { canvas, labels } = recordingCanvas();
  await drawOverlay(canvas, {
    ...frame,
    title: "Fight",
    timelineDensity: "comfortable",
    surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 250, height: 152 } },
    timeline: [
      choice("first", ["Move to the north", "Move to the south"]),
      choice("second", ["Move to the east", "Move to the west"]),
    ],
  });
  expect(labels.map(({ text }) => text)).toEqual([
    "Fight",
    "00:00",
    "… (+2)",
    "Path 1",
    "Move to the north",
    "+2.5",
    "Path 2",
    "Move to the south",
    "+2.5",
  ]);
});

it("keeps physical bounds as rows disappear and uses distinct full-row timer tracks", async () => {
  const { labels, rectangles, canvas } = recordingCanvas(),
    sized = {
      ...frame,
      surfaceSizes: { timeline: { width: 640, height: 520 }, alerts: { width: 700, height: 300 } },
      timeline: [
        { label: "Active", remaining: "", active: true, durationMs: 10_000, remainingMs: 5000 },
        { label: "Next", remaining: "", remainingMs: 5000 },
        { label: "Later", remaining: "", remainingMs: 45_000 },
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
    { width: 628 * (1 / 3), color: "#7ddcdf" },
  ]);
  expect(labels.map(({ text }) => text)).toContain("+4.2");
  await drawOverlay(canvas, { ...sized, title: "Still running", timeline: [] });
  expect([canvas.width, canvas.height]).toEqual([640, 520]);
  await drawOverlay(canvas, { ...sized, scale: 150 });
  expect([canvas.width, canvas.height]).toEqual([640, 520]);
});

it("prioritizes severity, expires alerts and reports overflow", async () => {
  const { labels, canvas } = recordingCanvas();
  await drawOverlay(
    canvas,
    {
      ...frame,
      maximumHeight: 190,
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
    { text: "Alarm", color: "#ff9692" },
    { text: "Warning", color: "#ffe08a" },
    { text: "Info", color: "#f1f5f9" },
  ]);
  expect(labels.map(({ text }) => text)).toEqual(["Alarm", "Warning", "Info", "Later 0", "… (+9)"]);
  expect(canvas.height).toBeLessThanOrEqual(200);
});

it("uses the full height when all alerts fit without an overflow count", async () => {
  const { labels, canvas } = recordingCanvas();
  await drawOverlay(canvas, { ...frame, maximumHeight: 124 }, "alerts");
  expect(labels.map(({ text }) => text)).toEqual(["info", "alert", "alarm"]);
  expect(canvas.height).toBeLessThanOrEqual(124);
});

it("keeps two fitting combat actions when the next info message would need an overflow label", async () => {
  const { labels, canvas } = recordingCanvas();
  await drawOverlay(
    canvas,
    {
      ...frame,
      surfaceSizes: { ...frame.surfaceSizes, alerts: { width: 360, height: 120 } },
      alerts: [
        {
          text: "An extended danger warning for this attack",
          severity: "alarm",
          instruction: undefined,
          icon: "status.warning",
        },
        { text: "Gather here", severity: "info", instruction: undefined },
        { text: "Training note", severity: "info", instruction: undefined },
      ],
    },
    "alerts",
  );
  expect(labels.map(({ text }) => text)).toEqual([
    "An extended danger warning for this",
    "attack",
    "Gather here",
  ]);
});

it("does not give an omitted alarm's space to an info alert", async () => {
  const { labels, canvas } = recordingCanvas();
  await drawOverlay(
    canvas,
    {
      ...frame,
      scale: 150,
      surfaceSizes: { ...frame.surfaceSizes, alerts: { width: 240, height: 164 } },
      alerts: [
        { text: "Look away", severity: "alarm", instruction: undefined },
        {
          text: "Move to the northeast edge to prepare for the final attack",
          severity: "alarm",
          instruction: undefined,
        },
        { text: "Ready", severity: "info", instruction: undefined },
      ],
    },
    "alerts",
  );
  expect(labels.map(({ text }) => text)).toEqual(["Look away", "… (+2)"]);
});

it.each([120, 140, 160, 200])(
  "preserves both urgent actions at %dpx alert height",
  async (height) => {
    const { canvas, labels } = recordingCanvas(
      (text, font) => text.length * (font.includes("20px") ? 10 : 7.5),
    );
    const text = "Move to the northeast section of the arena and gather at the edge";
    await drawOverlay(
      canvas,
      {
        ...frame,
        surfaceSizes: { ...frame.surfaceSizes, alerts: { width: 240, height } },
        alerts: [
          { text, severity: "alarm", instruction: undefined },
          { text: "Spread", severity: "alarm", instruction: undefined },
        ],
      },
      "alerts",
    );
    expect(labels.at(-1)?.text).toBe("Spread");
    expect(
      labels
        .slice(0, -1)
        .map((line) => line.text)
        .join(" "),
    ).toBe(text);
  },
);

it("reserves the urgent countdown before an informational row", async () => {
  const { canvas, labels } = recordingCanvas();
  await drawOverlay(
    canvas,
    {
      ...frame,
      scale: 150,
      surfaceSizes: { ...frame.surfaceSizes, alerts: { width: 240, height: 165 } },
      alerts: [
        {
          text: "Stop Moving => Spread",
          severity: "alarm",
          countdownRemainingMs: 2000,
          instruction: undefined,
        },
        { text: "Ready", severity: "info", instruction: undefined },
      ],
    },
    "alerts",
  );
  const text = labels.map((label) => label.text);
  expect(text.slice(0, text.indexOf("2.0")).join(" ")).toBe("Stop Moving => Spread");
  expect(text).not.toContain("Ready");
});

it("drops a decorative icon before an actionable countdown", async () => {
  const { canvas, labels, images } = recordingCanvas();
  await drawOverlay(
    canvas,
    {
      ...frame,
      scale: 150,
      surfaceSizes: { ...frame.surfaceSizes, alerts: { width: 240, height: 120 } },
      alerts: [
        {
          text: "Look away from the glowing eyes",
          severity: "alarm",
          icon: "status.warning",
          countdownRemainingMs: 9000,
          instruction: undefined,
        },
      ],
    },
    "alerts",
  );
  expect(labels.map(({ text }) => text)).toEqual(["Look away from", "the glowing eyes", "9.0"]);
  expect(images).toHaveBeenCalledTimes(1);
});

it("puts the countdown below the entire action in a narrow short window", async () => {
  const { labels, canvas } = recordingCanvas();
  await drawOverlay(
    canvas,
    {
      ...frame,
      scale: 150,
      surfaceSizes: { ...frame.surfaceSizes, alerts: { width: 240, height: 120 } },
      alerts: [
        {
          text: "Stop Moving => Spread",
          instruction: undefined,
          countdownRemainingMs: 2000,
        },
      ],
    },
    "alerts",
  );
  expect(labels.map(({ text }) => text)).toEqual(["Stop Moving =>", "Spread", "2.0"]);
});

it("joins a diagram only to the same action at the same time", () => {
  const instruction: NonNullable<OverlayFrame["alerts"][number]["instruction"]> = {
    reference: { kind: "screen" },
    elements: [{ kind: "marker", role: "safe", position: { x: 0.25, y: 0.5 }, radius: 0.1 }],
  };
  const text = {
    actionKey: "gather",
    text: "Safe spot",
    severity: "alarm",
    issuedAtMs: 3000,
    instruction: undefined,
  } as const;
  const diagram = { ...text, severity: "alert", issuedAtMs: 1000, instruction } as const;
  expect(visibleAlerts({ ...frame, alerts: [diagram, text] })).toEqual([text, diagram]);
  expect(visibleAlerts({ ...frame, alerts: [{ ...diagram, issuedAtMs: 3000 }, text] })).toEqual([
    { ...text, instruction },
  ]);
});

it("compacts the highest severity message at the smallest window with enlarged text", async () => {
  const { labels, canvas, fonts } = recordingCanvas();
  await drawOverlay(
    canvas,
    {
      ...frame,
      scale: 150,
      surfaceSizes: { ...frame.surfaceSizes, alerts: { width: 240, height: 120 } },
      alerts: [
        {
          text: "Danger: move out of the marked area",
          severity: "alarm",
          instruction: undefined,
          icon: "status.warning",
        },
        { text: "Stack", severity: "alert", instruction: undefined },
      ],
    },
    "alerts",
  );
  expect(labels.map(({ text }) => text).join(" ")).toBe("Danger: move out of the marked area");
  expect(labels.every(({ color }) => color === "#ff9692")).toBe(true);
  expect(fonts.every((font) => font.startsWith("600 16px"))).toBe(true);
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
  expect(fonts.slice(0, 2).every((font) => font.startsWith("700 "))).toBe(true);
  expect(fonts.slice(2, 4).every((font) => font.startsWith("600 "))).toBe(true);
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
      maximumHeight: 72,
      alerts: frame.alerts.map((alert) => Object.assign({}, alert, { remainingMs: 10000 })),
    },
    "alerts",
  );
  expect(measured).toBeGreaterThan(0);
  expect(measure).toHaveBeenCalledTimes(measured);
  expect(canvas.width).toBe(560);
  expect(labels.at(-1)?.text).toBe("… (+2)");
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
    Array.from({ length: 3 }, () => [
      '600 20px "Inter Variable", "Malgun Gothic", sans-serif',
      '600 18px "Inter Tabular", "Inter Variable", "Malgun Gothic", sans-serif',
    ]).flat(),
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
  loadIcon.mockResolvedValueOnce(undefined);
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

it("shows the merge together with a repeat starting on the same frame", async () => {
  const { canvas, labels } = recordingCanvas();
  const scene = { ...frame, title: "Fight", timelineKey: "fight", timelineStatus: namedStatus };
  await drawOverlay(canvas, { ...scene, renderAtMs: 0 });
  await drawOverlay(canvas, {
    ...scene,
    renderAtMs: 100,
    timelineStatus: {
      ...namedStatus,
      signals: [
        { id: "joined", icon: "structure.merge", label: "Merge" },
        {
          id: "repeat",
          icon: "structure.loop",
          label: "Repeat 1 / 3",
          iteration: 1,
          persistent: true,
        },
      ],
    },
  });
  expect(labels.map(({ text }) => text)).toEqual(expect.arrayContaining(["Merge", "Repeat 1 / 3"]));
});

it("keeps a distant mechanic visible at maximum scale in the smallest window", async () => {
  const { canvas, labels } = recordingCanvas();
  await drawOverlay(canvas, {
    ...frame,
    title: "Fight",
    scale: 150,
    timelineDensity: "comfortable",
    surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 240, height: 120 } },
    timeline: [{ label: "Later", remaining: "", remainingMs: 18000 }],
  });
  expect(labels.map((item) => item.text)).toContain("Later");
});
it("moves a localized countdown below a label when both would overlap", async () => {
  const { canvas, positions } = recordingCanvas();
  await drawOverlay(canvas, {
    ...frame,
    surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 240, height: 120 } },
    timeline: [
      {
        label: "Long action name",
        remaining: "",
        countdownLabel: "Impact",
        originBasis: "scheduled",
        remainingMs: 9500,
      },
    ],
  });
  const timer = positions.find((item) => item.text === "Impact ~9.5");
  expect(timer?.y).toBeGreaterThan(
    positions.find((item) => item.text === "Long action name")?.y ?? Infinity,
  );
});
it.each([0, 1, 2] as const)(
  "keeps all visible paths as Now and %i history slots become available",
  (history) => {
    const { canvas } = recordingCanvas();
    const labels = [
      "Serpentine Scourge Left",
      "Serpentine Scourge Right",
      "Raptor Knuckles Northeast",
    ];
    const scene: OverlayFrame = {
      ...frame,
      title: "Fight",
      timelineStatus: namedStatus,
      timelineDensity: "compact",
      timelineOptions: { ...timelineOptions.defaults, history },
      timeline: [{ label: "Soon", remaining: "", remainingMs: 2000 }, choice("routes", labels)],
    };
    const view = (height: number) =>
      timelineViewport(canvas, {
        ...scene,
        surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 380, height } },
      }).visible;
    for (let height = 219; height <= 272; height += 1) {
      const visible = view(height);
      expect(
        visible.entries.filter((entry) => entry.kind === "event").map((entry) => entry.label),
      ).toEqual(labels);
      expect(visible.rows.every((row) => row.top + row.height <= height - 8)).toBe(true);
    }
    expect(view(235).showNow).toBe(false);
    expect(view(236).showNow).toBe(true);
    expect(view(272).pastSlots).toBe(history);
  },
);

it.each([219, 220])("keeps five distant events with a %ipx viewport", (height) => {
  const { canvas } = recordingCanvas();
  const view = timelineViewport(canvas, {
    ...frame,
    title: "Fight",
    timelineStatus: namedStatus,
    timelineDensity: "comfortable",
    surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 380, height } },
    timeline: Array.from({ length: 5 }, (_, i) => ({
      label: "Later " + i,
      remaining: "",
      remainingMs: 11000 + i * 2000,
    })),
  });
  expect(view.visible.entries).toHaveLength(5);
});
it.each([219, 220])(
  "keeps five imminent rows when crossing the history threshold at %ipx",
  async (height) => {
    const { canvas, labels } = recordingCanvas();
    await drawOverlay(canvas, {
      ...frame,
      title: "Fight",
      timelineKey: "fight",
      renderAtMs: 0,
      timelineStatus: namedStatus,
      timelineDensity: "comfortable",
      surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 380, height } },
      timeline: Array.from({ length: 6 }, (_, i) => ({
        label: "Attack " + i,
        remainingMs: 3000,
        remaining: "",
      })),
    });
    expect(labels.filter(({ text }) => text.startsWith("Attack"))).toHaveLength(5);
  },
);
it("reserves the hidden candidate count even with a phase and a repeat label", async () => {
  const { canvas, labels } = recordingCanvas();
  await drawOverlay(canvas, {
    ...frame,
    title: "Fight",
    timelineKey: "fight",
    renderAtMs: 0,
    timelineStatus: {
      ...namedStatus,
      signals: [{ id: "loop", icon: "structure.loop", persistent: true, label: "Repeat 1 / 3" }],
    },
    timelineDensity: "comfortable",
    surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 380, height: 120 } },
    timeline: [
      { label: "First", remainingMs: 2000, remaining: "" },
      { label: "Second", remainingMs: 3000, remaining: "" },
      choice("first", ["Left", "Right"]),
    ],
  });
  expect(labels.map(({ text }) => text)).toEqual(
    expect.arrayContaining(["… (+2)", "Opening", "Repeat 1 / 3", "First", "Second"]),
  );
});

it("shows the nearest countdown and wakes when its ten-second bar starts", () => {
  const { canvas } = recordingCanvas();
  const scene = {
    ...frame,
    title: "Fight",
    surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 380, height: 120 } },
    scale: 150,
    timelineOptions: { ...timelineOptions.defaults, progressSeconds: 10 as const },
    timeline: [
      { label: "Far", remaining: "", remainingMs: 30000 },
      { label: "Soon", remaining: "", remainingMs: 10500 },
    ],
  };
  const { visible } = timelineViewport(canvas, scene);
  expect(visible.entries.map((entry) => entry.label)).toEqual(["Soon"]);
  expect(surfacePlan("timeline", scene, 0, false, false, visible)).toMatchObject({
    animated: false,
    nextChangeMs: 500,
  });
  const later = timelineViewport(canvas, { ...scene, timeOffsetMs: 500 });
  expect(later.visible.entries.map((entry) => entry.label)).toEqual(["Soon"]);
  expect(surfacePlan("timeline", scene, 500, false, false, later.visible).animated).toBe(true);
});

it("keeps the Now line clear when a spare history slot appears", async () => {
  const { canvas, positions } = recordingCanvas();
  const timeline = Array.from({ length: 5 }, (_, i) => ({
    id: String(i),
    label: "Hit " + i,
    kind: "event" as const,
    remaining: "",
    remainingMs: 3000,
  }));
  const scene = {
    ...frame,
    timeline,
    timelineKey: "fight",
    timelineStatus: namedStatus,
    title: "Fight",
    surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 380, height: 220 } },
  };
  await drawOverlay(canvas, { ...scene, renderAtMs: 0 });
  const checkClearance = async (renderAtMs: number) => {
    positions.length = 0;
    await drawOverlay(canvas, { ...scene, timeline: timeline.slice(0, 4), renderAtMs });
    const now = positions.find(({ text }) => text === "Now");
    const hit = positions.find(({ text }) => text === "Hit 0");
    expect((hit?.y ?? 0) - (now?.y ?? Infinity)).toBeGreaterThanOrEqual(20);
  };
  await checkClearance(100);
  await checkClearance(125);
  await checkClearance(200);
  await checkClearance(400);
});

it("keeps the route and repetition numbers when full names cannot fit", async () => {
  const { canvas, labels } = recordingCanvas();
  await drawOverlay(canvas, {
    ...frame,
    title: "Fight",
    timelineKey: "seek",
    renderAtMs: 0,
    scale: 150,
    surfaceSizes: { ...frame.surfaceSizes, timeline: { width: 240, height: 240 } },
    timelineStatus: {
      ...namedStatus,
      signals: [
        {
          id: "choice",
          icon: "structure.selected",
          persistent: true,
          label: "Long name for path two",
          compactLabel: "#2",
        },
        {
          id: "repeat",
          icon: "structure.loop",
          persistent: true,
          label: "Repeat 2 of 3",
          iteration: 2,
          compactLabel: "2/3",
        },
      ],
    },
  });
  expect(labels.map((item) => item.text)).toEqual(expect.arrayContaining(["#2", "2/3"]));
});
it("restores both an active route and its iteration after a seek", async () => {
  const { canvas, labels } = recordingCanvas();
  await drawOverlay(canvas, {
    ...frame,
    title: "Fight",
    timelineKey: "seek",
    renderAtMs: 0,
    timelineStatus: {
      ...namedStatus,
      signals: [
        { id: "choice", icon: "structure.selected", persistent: true, label: "Left" },
        {
          id: "repeat",
          icon: "structure.loop",
          persistent: true,
          label: "Repeat 2 / 3",
          iteration: 2,
        },
      ],
    },
  });
  expect(labels.map(({ text }) => text)).toEqual(expect.arrayContaining(["Left", "Repeat 2 / 3"]));
});

it.each([
  { style: "light", focus: "#a45806", progress: "#227a83", selected: "#7040b8" },
  { style: "dark", focus: "#ffbd76", progress: "#7ddcdf", selected: "#c4a7ff" },
] as const)(
  "highlights simultaneous confirmed actions independently of route selection in $style",
  async ({ style, focus, progress, selected }) => {
    const { canvas, rectangles, labels, fonts } = recordingCanvas();
    const event = { remaining: "", remainingMs: 3500, kind: "event" } as const;
    await drawOverlay(canvas, {
      ...frame,
      style,
      title: "Fight",
      timelineKey: "fight",
      renderAtMs: 0,
      timelineStatus: {
        ...namedStatus,
        signals: [
          {
            id: "route",
            icon: "structure.selected",
            confirmedOption: "left",
            persistent: true,
            label: "Left",
          },
        ],
      },
      timeline: [
        { ...event, label: "Possible", route: "unresolved" },
        { ...event, label: "Spread", displayGroup: "one" },
        { ...event, label: "Stack", displayGroup: "one" },
        { ...event, label: "Hit", countdownLabel: "Impact" },
        { ...event, label: "Later", remainingMs: 4500 },
        { ...event, label: "Offset", relative: true },
      ],
    });
    expect(labels).toContainEqual({ text: "Left", color: selected });
    expect(rectangles.filter((rect) => rect.width === 3 && rect.color === focus)).toHaveLength(3);
    expect(rectangles.filter((rect) => rect.height === 2).map((rect) => rect.color)).toEqual([
      focus,
      focus,
      progress,
    ]);
    for (const text of ["Spread", "Stack", "Hit", "Impact 3.5"]) {
      expect(fonts[labels.findIndex((label) => label.text === text)]).toMatch(/^700 /);
    }
  },
);

it.each([
  { style: "light", accent: "#7040b8", fill: "#8b5cf624" },
  { style: "dark", accent: "#c4a7ff", fill: "#ac86ff30" },
] as const)(
  "uses the $style transition palette for repeat and merge markers and notices",
  async ({ style, accent, fill }) => {
    const { canvas, labels, rectangles } = recordingCanvas();
    const scene: OverlayFrame = {
      ...frame,
      style,
      title: "Fight",
      timelineKey: "fight",
      renderAtMs: 0,
      timelineStatus: namedStatus,
      timeline: [
        { kind: "loop", label: "Iteration", remaining: "" },
        { kind: "merge", label: "Join", remaining: "" },
        { kind: "option", label: "Possible", remaining: "" },
      ],
    };
    await drawOverlay(canvas, scene);
    expect(labels).toContainEqual({ text: "Iteration", color: accent });
    expect(labels).toContainEqual({ text: "Join", color: accent });
    expect(labels).not.toContainEqual({ text: "Possible", color: accent });
    await drawOverlay(canvas, {
      ...scene,
      renderAtMs: 100,
      timelineStatus: {
        ...namedStatus,
        signals: [
          { id: "branch", icon: "structure.merge", label: "Merge" },
          { id: "repeat", icon: "structure.loop", label: "Repeat 2", persistent: true },
        ],
      },
    });
    expect(labels).toContainEqual({ text: "Merge", color: accent });
    expect(labels).toContainEqual({ text: "Repeat 2", color: accent });
    expect(rectangles.filter((rect) => rect.color === fill)).toHaveLength(2);
  },
);
