import { expect, it, vi } from "vite-plus/test";

import { createTimelineDeliveryMeter, summarizeTimelineDelivery } from "./timeline-delivery";

vi.setConfig({ testTimeout: 5000 });
const sample = {
  width: 380,
  height: 440,
  preview: false,
  sourceId: "source",
  copyMs: 2,
  acknowledgementMs: 5,
};

it("uses frame intervals and keeps copying separate from acknowledgement", () => {
  expect(
    summarizeTimelineDelivery(
      [0, 16, 32, 64].map((atMs) => Object.assign({}, sample, { atMs })),
      0,
      5000,
    ),
  ).toEqual({
    frames: 4,
    width: 380,
    height: 440,
    fps: 0.8,
    durationMs: 5000,
    maxGapMs: 4936,
    intervalP95: 32,
    copyP95: 2,
    acknowledgementP95: 5,
  });
});

it("keeps a measurement within one size and stops collecting on abort", async () => {
  vi.useFakeTimers();
  try {
    const meter = createTimelineDeliveryMeter();
    const lifetime = new AbortController();
    const measured = meter.measure(lifetime.signal);
    const record = meter.recorder();
    record?.({ ...sample, atMs: 0 });
    await vi.advanceTimersByTimeAsync(100);
    record?.({ ...sample, width: 600, atMs: 100 });
    record?.({ ...sample, width: 600, atMs: 120 });
    await vi.advanceTimersByTimeAsync(5000);
    await expect(measured).resolves.toMatchObject({ frames: 2, durationMs: 5000, width: 600 });
    const cancelled = meter.measure(lifetime.signal);
    lifetime.abort();
    await expect(cancelled).resolves.toBeUndefined();
    expect(meter.recorder()).toBeUndefined();
  } finally {
    vi.useRealTimers();
  }
});

it("ignores acknowledgements that belong to a completed measurement", async () => {
  vi.useFakeTimers();
  try {
    const meter = createTimelineDeliveryMeter();
    const lifetime = new AbortController();
    const oldMeasure = meter.measure(lifetime.signal);
    const oldFrame = meter.recorder();
    const newMeasure = meter.measure(lifetime.signal);
    const newFrame = meter.recorder();
    newFrame?.({ ...sample, atMs: 100 });
    oldFrame?.({ ...sample, atMs: 102 });
    newFrame?.({ ...sample, atMs: 120 });
    await vi.advanceTimersByTimeAsync(5000);
    await expect(oldMeasure).resolves.toBeUndefined();
    await expect(newMeasure).resolves.toMatchObject({ frames: 2, fps: 0.4 });
  } finally {
    vi.useRealTimers();
  }
});

it("requires a measured interval before reporting frame statistics", () => {
  expect(summarizeTimelineDelivery([{ ...sample, atMs: 4999 }], 4999, 5000)).toBeUndefined();
});
