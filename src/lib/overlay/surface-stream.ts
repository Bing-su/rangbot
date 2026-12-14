import {
  type DiagnosticPreviewStatus,
  type SurfaceChannel,
  hostClient,
} from "$src/host/host-client";

import type {
  PresentedTimelineFrame,
  TimelineDeliveryMeter,
  TimelineFrameRecorder,
} from "./timeline-delivery";

type Surface = "timeline" | "alerts";
interface PixelSource {
  width: number;
  height: number;
  getContext(kind: "2d"): {
    getImageData(x: number, y: number, width: number, height: number): { data: Uint8ClampedArray };
  } | null;
}

type Checkpoint = {
  sourceId: string;
  sequence: number;
  expiresMs: number | null;
  preview: boolean;
};
type SurfaceState = {
  buffer: Uint8Array;
  pending:
    | {
        id: number;
        at: number;
        diagnostic?: PreviewReply | undefined;
        sample?:
          | {
              record: TimelineFrameRecorder;
              copy: Omit<PresentedTimelineFrame, "atMs" | "acknowledgementMs">;
            }
          | undefined;
      }
    | undefined;
  empty: boolean;
  dimensions: { width: number; height: number } | undefined;
  waiting: boolean;
};
type PreviewReply = (status: DiagnosticPreviewStatus) => void;

interface SurfaceStream {
  dispose: () => void;
  ready: (surface: Surface) => boolean;
  send: (
    surface: Surface,
    canvas: PixelSource,
    checkpoint: Checkpoint,
    pixelsChanged?: boolean,
  ) => void;
  deadline: () => number | undefined;
  previewDiagnostic: (canvas: PixelSource) => Promise<DiagnosticPreviewStatus>;
}

function copyPixels(
  state: SurfaceState,
  canvas: PixelSource,
  changed: boolean,
  diagnostic: boolean,
) {
  const { width, height } = canvas;
  const context = canvas.getContext("2d");
  if (context === null || width * height * 4 > state.buffer.byteLength) {
    return false;
  }
  if (changed || state.dimensions?.width !== width || state.dimensions.height !== height) {
    const pixels = context.getImageData(0, 0, width, height).data;
    if (diagnostic && !pixels.some((byte, index) => index % 4 === 3 && byte !== 0)) {
      return false;
    }
    state.buffer.set(pixels);
    state.dimensions = { width, height };
  }
  return true;
}

const createSurfaceStream = (
  fail: () => void,
  wake?: () => void,
  measurement?: Pick<TimelineDeliveryMeter, "recorder">,
): SurfaceStream => {
  const surfaces = new Map<SurfaceChannel, SurfaceState>();
  let serial = 0;
  const disable = (surface: Surface) => {
    surfaces.delete(surface);
    // Stop showing the last alert even if another surface keeps the shared input alive.
    hostClient.clearOverlays(surface);
    fail();
  };
  const rejectFrame = (surface: SurfaceChannel, state: SurfaceState, diagnostic?: PreviewReply) => {
    if (surface === "diagnostic") {
      state.pending = undefined;
      diagnostic?.("failed");
    } else {
      disable(surface);
    }
  };
  const writable = (surface: SurfaceChannel) => {
    const state = surfaces.get(surface);
    if (state?.pending !== undefined) {
      state.waiting = true;
      if (surface !== "diagnostic" && performance.now() - state.pending.at > 3000) {
        disable(surface);
      }
      return undefined;
    }
    return state;
  };
  const disconnect = hostClient.connectSurfaces(
    (surface, buffer) => {
      surfaces.get(surface)?.pending?.diagnostic?.("failed");
      surfaces.set(surface, {
        buffer: new Uint8Array(buffer),
        pending: undefined,
        dimensions: undefined,
        empty: false,
        waiting: false,
      });
      wake?.();
    },
    (surface, frameId, ok, diagnostic) => {
      const state = surfaces.get(surface);
      if (state?.pending?.id !== frameId) {
        return;
      }
      const waiting = state.waiting;
      const { sample, at } = state.pending;
      if (ok && sample !== undefined) {
        const atMs = performance.now();
        sample.record({ ...sample.copy, atMs, acknowledgementMs: atMs - at });
      }
      state.pending.diagnostic?.(ok ? (diagnostic ?? "failed") : "failed");
      state.pending = undefined;
      state.waiting = false;
      if (surface !== "diagnostic" && !ok) {
        disable(surface);
      }
      if (waiting || !ok) {
        wake?.();
      }
    },
    fail,
  );
  const send = (
    surface: SurfaceChannel,
    canvas: PixelSource,
    checkpoint: Checkpoint,
    pixelsChanged = true,
    diagnostic?: PreviewReply,
  ) => {
    const state = writable(surface);
    if (state === undefined) {
      diagnostic?.("unavailable");
      return;
    }
    if (canvas.height <= 2 && (state.empty || surface === "diagnostic")) {
      diagnostic?.("failed");
      return;
    }
    const record =
      surface === "timeline" && pixelsChanged && canvas.height > 2
        ? measurement?.recorder()
        : undefined;
    const timing = record === undefined ? 0 : performance.now();
    if (!copyPixels(state, canvas, pixelsChanged, surface === "diagnostic")) {
      rejectFrame(surface, state, diagnostic);
      return;
    }
    // One unacknowledged frame per surface prevents both torn reads and an IPC backlog.
    serial += 1;
    const at = performance.now();
    const sample =
      record === undefined
        ? undefined
        : {
            record,
            copy: {
              copyMs: at - timing,
              width: canvas.width,
              height: canvas.height,
              preview: checkpoint.preview,
              sourceId: checkpoint.sourceId,
            },
          };
    state.pending = { id: serial, at, diagnostic, sample };
    const posted = hostClient.postSurface({
      ...checkpoint,
      surface,
      frameId: serial,
      width: canvas.width,
      height: canvas.height,
    });
    state.empty = canvas.height <= 2;
    if (posted !== true) {
      rejectFrame(surface, state, diagnostic);
    }
  };
  return {
    dispose: () => {
      for (const state of surfaces.values()) {
        state.pending?.diagnostic?.("unavailable");
      }
      surfaces.clear();
      disconnect();
    },
    // Check backpressure and its timeout before the caller spends time drawing a canvas.
    ready: (surface: Surface) => writable(surface) !== undefined,
    deadline: () => {
      const deadlines = [...surfaces].flatMap(([surface, state]) =>
        surface === "diagnostic" || state.pending === undefined ? [] : [state.pending.at + 3001],
      );
      return deadlines.length === 0 ? undefined : Math.min(...deadlines);
    },
    send,
    previewDiagnostic: async (canvas) =>
      new Promise((resolve) => {
        // A missing reply times out the UI only. The host may still be reading this buffer.
        const timer = globalThis.setTimeout(() => resolve("failed"), 3000);
        send(
          "diagnostic",
          canvas,
          { sourceId: "diagnostic", sequence: 0, expiresMs: null, preview: true },
          true,
          (status) => {
            globalThis.clearTimeout(timer);
            resolve(status);
          },
        );
      }),
  };
};

export { createSurfaceStream };
export type { Surface, SurfaceStream };
