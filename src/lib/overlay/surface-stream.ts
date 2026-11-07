import { hostSpike } from "$src/host/host-spike";

type Surface = "timeline" | "alerts";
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
};

interface SurfaceStream {
  dispose: () => void;
  ready: (surface: Surface) => boolean;
  send: (surface: Surface, canvas: HTMLCanvasElement, checkpoint: Checkpoint) => void;
}

const createSurfaceStream = (fail: () => void): SurfaceStream => {
  const surfaces = new Map<Surface, SurfaceState>();
  let serial = 0;
  const disable = (surface: Surface) => {
    surfaces.delete(surface);
    // Stop showing the last alert even if another surface keeps the shared input alive.
    hostSpike.clearOverlays(surface);
    fail();
  };
  const writable = (surface: Surface) => {
    const state = surfaces.get(surface);
    if (state?.pending !== undefined) {
      if (performance.now() - state.pending.at > 3000) {
        disable(surface);
      }
      return undefined;
    }
    return state;
  };
  const disconnect = hostSpike.connectSurfaces(
    (surface, buffer) =>
      surfaces.set(surface, { buffer: new Uint8Array(buffer), pending: undefined, empty: false }),
    (surface, frameId, ok) => {
      const state = surfaces.get(surface);
      if (state?.pending?.id !== frameId) {
        return;
      }
      state.pending = undefined;
      if (!ok) {
        disable(surface);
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
    send: (surface: Surface, canvas: HTMLCanvasElement, checkpoint: Checkpoint) => {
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
      state.buffer.set(context.getImageData(0, 0, canvas.width, canvas.height).data);
      serial += 1;
      state.pending = { id: serial, at: performance.now() };
      state.empty = canvas.height <= 2;
      if (
        hostSpike.postSurface({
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
