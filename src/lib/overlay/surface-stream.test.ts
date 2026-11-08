import { hostClient } from "$src/host/host-client";
import { afterEach, expect, it, vi } from "vite-plus/test";

import { createSurfaceStream } from "./surface-stream";

vi.setConfig({ testTimeout: 5000 });
afterEach(() => vi.restoreAllMocks());

const setup = () => {
    // Capacity is validated by the bridge; these tests need only enough bytes for their pixels.
    const buffers = { timeline: new ArrayBuffer(64), alerts: new ArrayBuffer(64) },
      failed = vi.fn<() => void>(),
      disposed = vi.fn<() => void>(),
      cleared = vi.spyOn(hostClient, "clearOverlays").mockReturnValue(true),
      posted = vi.spyOn(hostClient, "postSurface").mockReturnValue(true);
    let acknowledge: Parameters<typeof hostClient.connectSurfaces>[1] | undefined;
    vi.spyOn(hostClient, "connectSurfaces").mockImplementation((receive, ack) => {
      receive("timeline", buffers.timeline);
      receive("alerts", buffers.alerts);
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
      ack: (surface: "timeline" | "alerts", id: number, ok = true) =>
        acknowledge?.(surface, id, ok),
    };
  },
  checkpoint = { sourceId: "test", sequence: 1, expiresMs: 3000, preview: false },
  canvas = (
    height = 3,
    read: () => { data: Uint8ClampedArray } = () => ({
      data: new Uint8ClampedArray(height * 4).fill(128),
    }),
  ) => {
    const stub = {
      width: 1,
      height,
      getContext: () => ({
        getImageData: read,
      }),
    };
    // Only pixel reading is used at the transport boundary.
    // oxlint-disable-next-line typescript/no-unsafe-type-assertion
    return stub as unknown as HTMLCanvasElement;
  };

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
