import { hostClient } from "$src/host/host-client";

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
  pending: { id: number; at: number } | undefined;
  empty: boolean;
  width?: number;
  height?: number;
  waiting: boolean;
};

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
}

const createSurfaceStream = (fail: () => void, wake?: () => void): SurfaceStream => {
  const surfaces = new Map<Surface, SurfaceState>();
  let serial = 0;
  const disable = (surface: Surface) => {
    surfaces.delete(surface);
    // Stop showing the last alert even if another surface keeps the shared input alive.
    hostClient.clearOverlays(surface);
    fail();
  };
  const writable = (surface: Surface) => {
    const state = surfaces.get(surface);
    if (state?.pending !== undefined) {
      state.waiting = true;
      if (performance.now() - state.pending.at > 3000) {
        disable(surface);
      }
      return undefined;
    }
    return state;
  };
  const disconnect = hostClient.connectSurfaces(
    (surface, buffer) => {
      surfaces.set(surface, {
        buffer: new Uint8Array(buffer),
        pending: undefined,
        empty: false,
        waiting: false,
      });
      wake?.();
    },
    (surface, frameId, ok) => {
      const state = surfaces.get(surface);
      if (state?.pending?.id !== frameId) {
        return;
      }
      const waiting = state.waiting;
      state.pending = undefined;
      state.waiting = false;
      if (!ok) {
        disable(surface);
      }
      if (waiting || !ok) {
        wake?.();
      }
    },
    fail,
  );
  return {
    dispose: () => {
      surfaces.clear();
      disconnect();
    },
    // Check backpressure and its timeout before the caller spends time drawing a canvas.
    ready: (surface: Surface) => writable(surface) !== undefined,
    deadline: () => {
      const deadlines = [...surfaces.values()].flatMap((state) =>
        state.pending === undefined ? [] : [state.pending.at + 3001],
      );
      return deadlines.length === 0 ? undefined : Math.min(...deadlines);
    },
    send: (surface: Surface, canvas: PixelSource, checkpoint: Checkpoint, pixelsChanged = true) => {
      const state = writable(surface);
      if (state === undefined) {
        return;
      }
      if (canvas.height <= 2 && state.empty) {
        return;
      }
      const context = canvas.getContext("2d"),
        bytes = canvas.width * canvas.height * 4;
      if (context === null || bytes > state.buffer.byteLength) {
        disable(surface);
        return;
      }
      // One unacknowledged frame per surface prevents both torn reads and an IPC backlog.
      if (pixelsChanged || state.width !== canvas.width || state.height !== canvas.height) {
        state.buffer.set(context.getImageData(0, 0, canvas.width, canvas.height).data);
        state.width = canvas.width;
        state.height = canvas.height;
      }
      serial += 1;
      state.pending = { id: serial, at: performance.now() };
      state.empty = canvas.height <= 2;
      if (
        hostClient.postSurface({
          ...checkpoint,
          surface,
          frameId: serial,
          width: canvas.width,
          height: canvas.height,
        }) !== true
      ) {
        disable(surface);
      }
    },
  };
};

export { createSurfaceStream };
