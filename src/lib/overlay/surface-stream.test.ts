import {
  type DiagnosticPreviewStatus,
  type SurfaceChannel,
  hostClient,
} from "$src/host/host-client";
import { afterEach, expect, it, vi } from "vite-plus/test";

import { createSurfaceStream } from "./surface-stream";

vi.setConfig({ testTimeout: 5000 });
afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
});

const setup = () => {
    // Capacity is validated by the bridge; these tests need only enough bytes for their pixels.
    const buffers = {
        timeline: new ArrayBuffer(64),
        alerts: new ArrayBuffer(64),
        diagnostic: new ArrayBuffer(64),
      },
      failed = vi.fn<() => void>(),
      disposed = vi.fn<() => void>(),
      cleared = vi.spyOn(hostClient, "clearOverlays").mockReturnValue(true),
      posted = vi.spyOn(hostClient, "postSurface").mockReturnValue(true);
    let acknowledge: Parameters<typeof hostClient.connectSurfaces>[1] | undefined;
    vi.spyOn(hostClient, "connectSurfaces").mockImplementation((receive, ack) => {
      receive("timeline", buffers.timeline);
      receive("alerts", buffers.alerts);
      receive("diagnostic", buffers.diagnostic);
      acknowledge = ack;
      return disposed;
    });
    return {
      buffers,
      failed,
      disposed,
      posted,
      cleared,
      stream: createSurfaceStream(failed),
      ack: (surface: SurfaceChannel, id: number, ok = true, diagnostic?: DiagnosticPreviewStatus) =>
        acknowledge?.(surface, id, ok, diagnostic),
    };
  },
  checkpoint = { sourceId: "test", sequence: 1, expiresMs: 3000, preview: false },
  canvas = (
    height = 3,
    read: () => { data: Uint8ClampedArray } = () => ({
      data: new Uint8ClampedArray(height * 4).fill(128),
    }),
  ) => ({
    width: 1,
    height,
    getContext: () => ({
      getImageData: read,
    }),
  });

it("copies pixels once per acknowledgement and ignores acknowledgements for other frames", () => {
  const { stream, buffers, posted, ack, disposed } = setup(),
    source = canvas();
  stream.send("timeline", source, checkpoint);
  stream.send("timeline", source, checkpoint);
  ack("timeline", 99);
  stream.send("timeline", source, checkpoint);
  expect(posted).toHaveBeenCalledTimes(1);
  expect([...new Uint8Array(buffers.timeline).slice(0, 4)]).toEqual([128, 128, 128, 128]);
  stream.send("alerts", source, checkpoint);
  ack("timeline", 1);
  stream.send("timeline", source, checkpoint);
  expect(posted.mock.calls.map(([frame]) => frame)).toMatchObject([
    { surface: "timeline", frameId: 1 },
    { surface: "alerts", frameId: 2 },
    { surface: "timeline", frameId: 3 },
  ]);
  stream.dispose();
  expect(disposed).toHaveBeenCalledOnce();
  expect(stream.ready("timeline")).toBe(false);
});

it("stops a rejected surface while the other surface remains available", () => {
  const { stream, failed, posted, ack, cleared } = setup();
  stream.send("alerts", canvas(), checkpoint);
  ack("alerts", 1, false);
  stream.send("alerts", canvas(), checkpoint);
  expect(stream.ready("alerts")).toBe(false);
  expect(stream.ready("timeline")).toBe(true);
  expect(failed).toHaveBeenCalledOnce();
  expect(posted).toHaveBeenCalledOnce();
  expect(cleared).toHaveBeenCalledExactlyOnceWith("alerts");
});

it("keeps pending diagnostic and live frames on separate buffers", async () => {
  const { stream, buffers, posted, ack } = setup();
  const live = canvas();
  stream.send("timeline", live, checkpoint);
  ack("timeline", 1);
  const sample = stream.previewDiagnostic(
    canvas(3, () => ({ data: new Uint8ClampedArray(12).fill(64) })),
  );
  stream.send("timeline", live, checkpoint, false);
  expect(posted.mock.calls.map(([frame]) => frame.surface)).toEqual([
    "timeline",
    "diagnostic",
    "timeline",
  ]);
  expect(new Uint8Array(buffers.diagnostic)[0]).toBe(64);
  expect(new Uint8Array(buffers.timeline)[0]).toBe(128);
  ack("diagnostic", 2, true, "displayed");
  await expect(sample).resolves.toBe("displayed");
});

it("keeps the live surface usable when the host cannot display a diagnostic preview", async () => {
  const { stream, ack, failed } = setup();
  const sample = stream.previewDiagnostic(canvas());
  ack("diagnostic", 1, true, "unavailable");
  await expect(sample).resolves.toBe("unavailable");
  expect(stream.ready("timeline")).toBe(true);
  expect(failed).not.toHaveBeenCalled();
});

it("keeps sending live frames when a diagnostic acknowledgement never arrives", async () => {
  vi.useFakeTimers();
  const { stream, posted, ack, cleared, failed } = setup();
  const sample = stream.previewDiagnostic(canvas());
  await vi.advanceTimersByTimeAsync(3001);
  await expect(sample).resolves.toBe("failed");
  stream.send("timeline", canvas(), checkpoint);
  expect(posted.mock.calls.map(([frame]) => frame.surface)).toEqual(["diagnostic", "timeline"]);
  expect(stream.deadline()).toBeDefined();
  expect(cleared).not.toHaveBeenCalled();
  expect(failed).not.toHaveBeenCalled();
  // The diagnostic buffer still belongs to the host until it acknowledges that exact frame.
  await expect(stream.previewDiagnostic(canvas())).resolves.toBe("unavailable");
  ack("diagnostic", 1, true, "displayed");
  const retry = stream.previewDiagnostic(canvas());
  ack("diagnostic", 3, true, "displayed");
  await expect(retry).resolves.toBe("displayed");
});

it("allows another diagnostic and live frame after a diagnostic send failure", async () => {
  const { stream, posted, ack, cleared, failed } = setup();
  posted.mockReturnValueOnce(false);
  await expect(stream.previewDiagnostic(canvas())).resolves.toBe("failed");
  stream.send("timeline", canvas(), checkpoint);
  const sample = stream.previewDiagnostic(canvas());
  ack("diagnostic", 3, true, "displayed");
  await expect(sample).resolves.toBe("displayed");
  expect(posted.mock.calls.map(([frame]) => frame.surface)).toEqual([
    "diagnostic",
    "timeline",
    "diagnostic",
  ]);
  expect(cleared).not.toHaveBeenCalled();
  expect(failed).not.toHaveBeenCalled();
});

it("times out even an empty pending frame and suppresses repeated acknowledged clears", () => {
  let now = 0;
  vi.spyOn(performance, "now").mockImplementation(() => now);
  const { stream, failed, posted, ack, cleared } = setup();
  stream.send("timeline", canvas(1), checkpoint);
  ack("timeline", 1);
  stream.send("timeline", canvas(1), checkpoint);
  expect(posted).toHaveBeenCalledOnce();
  stream.send("alerts", canvas(1), checkpoint);
  now = 3001;
  stream.send("alerts", canvas(1), checkpoint);
  expect(stream.ready("alerts")).toBe(false);
  expect(failed).toHaveBeenCalledOnce();
  expect(cleared).toHaveBeenCalledExactlyOnceWith("alerts");
});

it("reports a pending surface as not ready before the next canvas is drawn", () => {
  const { stream, ack } = setup();
  expect(stream.ready("timeline")).toBe(true);
  stream.send("timeline", canvas(), checkpoint);
  expect(stream.ready("timeline")).toBe(false);
  expect(stream.ready("alerts")).toBe(true);
  ack("timeline", 1);
  expect(stream.ready("timeline")).toBe(true);
});

it("detects a missing acknowledgement while checking readiness", () => {
  let now = 0;
  vi.spyOn(performance, "now").mockImplementation(() => now);
  const { stream, cleared, failed } = setup();
  stream.send("alerts", canvas(), checkpoint);
  now = 3001;
  expect(stream.ready("alerts")).toBe(false);
  expect(cleared).toHaveBeenCalledExactlyOnceWith("alerts");
  expect(failed).toHaveBeenCalledOnce();
});

it("renews a static image checkpoint without reading or rewriting its pixels", () => {
  const { stream, ack, posted } = setup(),
    read = vi.fn<() => { data: Uint8ClampedArray }>(() => ({ data: new Uint8ClampedArray(12) })),
    source = canvas(3, read);
  stream.send("alerts", source, checkpoint);
  ack("alerts", 1);
  read.mockImplementation(() => {
    throw new Error("Unchanged pixels were read again");
  });
  stream.send("alerts", source, { ...checkpoint, sequence: 2, expiresMs: 4000 }, false);
  expect(read).toHaveBeenCalledOnce();
  expect(posted.mock.calls.at(-1)?.[0]).toMatchObject({ frameId: 2, sequence: 2, expiresMs: 4000 });
  expect(stream.deadline()).toBeDefined();
});
