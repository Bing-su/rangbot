import { drawOverlay } from "./draw-overlay";
import { type OverlayFrame, playbackOffset } from "./overlay-frame";
import { nextTimelineFrame, surfacePlan } from "./surface-plan";
import type { Surface, SurfaceStream } from "./surface-stream";
import { timelineViewport } from "./timeline-layout";
import { timelineMotionActive, timelineMotionDeadline } from "./timeline-motion";
import { timelineOptions } from "./timeline-options";

const sourceLifetimeMs = 3000;

type Checkpoint = { sourceId: string; sequence: number; elapsedMs: number; revision: number };

type SurfaceSettings = {
  snapshotAt: number;
  current: Checkpoint | undefined;
  live: OverlayFrame;
  preview: OverlayFrame;
  demo: OverlayFrame | undefined;
  until: number;
  surface: Surface;
  positions: Record<Surface, boolean>;
};
type Cached = {
  key: string;
  rowKey: string;
  sourceId: string;
  preview: boolean;
  refreshAt: number;
  nextFrameAt: number;
};

function sourceExpired(settings: SurfaceSettings, now: number): boolean {
  return settings.current === undefined || now - settings.snapshotAt > sourceLifetimeMs;
}

function selectFrame(surface: Surface, configuration: SurfaceSettings, now: number) {
  const { current, demo, snapshotAt } = configuration;
  const age = now - snapshotAt;
  const preview =
    demo !== undefined ||
    configuration.positions[surface] ||
    (surface === configuration.surface && now < configuration.until);
  if (!preview && sourceExpired(configuration, now)) {
    return undefined;
  }
  const value = demo ?? (preview ? configuration.preview : configuration.live);
  const liveAge = preview ? 0 : Math.max(0, age);
  return {
    display: {
      ...value,
      positioning: configuration.positions[surface],
      timeOffsetMs: demo === undefined ? liveAge : playbackOffset(value, now),
      renderAtMs: now,
    },
    paused: preview && value.playback?.playing !== true,
    checkpoint: {
      sourceId: current?.sourceId ?? "preview",
      sequence: current?.sequence ?? 0,
      expiresMs: preview ? null : (current?.elapsedMs ?? 0) + sourceLifetimeMs,
      preview,
    },
  };
}

type SurfaceRenderer = {
  invalidate: () => void;
  render: (configuration: SurfaceSettings, now: number, current: () => boolean) => Promise<number>;
};

function createSurfaceRenderer(
  surface: Surface,
  stream: SurfaceStream,
  failed: () => void,
): SurfaceRenderer {
  const canvas = document.createElement("canvas");
  let cached: Cached | undefined;

  function prepare(configuration: SurfaceSettings, now: number) {
    const frame = selectFrame(surface, configuration, now);
    if (frame === undefined) {
      return undefined;
    }
    const { display, paused } = frame;
    const viewport = surface === "timeline" ? timelineViewport(canvas, display) : undefined;
    const motion = surface === "timeline" && timelineMotionActive(canvas, now);
    const plan = surfacePlan(
      surface,
      display,
      display.timeOffsetMs,
      paused,
      motion,
      viewport?.visible,
    );
    return { ...frame, viewport, plan };
  }
  type Work = NonNullable<ReturnType<typeof prepare>>;

  function nextPaintAt(work: Work, now: number) {
    if (cached === undefined || work.plan.empty || work.paused) {
      return Infinity;
    }
    if (surface === "alerts") {
      return cached.refreshAt;
    }
    if (work.plan.animated || timelineMotionActive(canvas, now)) {
      return cached.nextFrameAt;
    }
    return Math.min(cached.refreshAt, timelineMotionDeadline(canvas));
  }

  async function publish(work: Work, now: number, pixelsChanged: boolean, current: () => boolean) {
    const { display, plan, checkpoint, viewport } = work;
    const hadFailure =
      pixelsChanged && (await drawOverlay(canvas, display, surface, { viewport, current }));
    if (!current()) {
      // The canvas may hold pixels from a stale frame even if its cache key returns.
      cached = undefined;
      return false;
    }
    if (hadFailure) {
      failed();
    }
    stream.send(surface, canvas, checkpoint, pixelsChanged);
    const fps = display.timelineOptions?.fps ?? timelineOptions.defaults.fps;
    cached = {
      key: plan.key,
      rowKey: plan.rowKey,
      sourceId: checkpoint.sourceId,
      preview: checkpoint.preview,
      refreshAt: now + plan.refreshMs,
      nextFrameAt: nextTimelineFrame(now, fps, cached?.nextFrameAt),
    };
    return true;
  }

  async function render(
    configuration: SurfaceSettings,
    now: number,
    current: () => boolean,
  ): Promise<number> {
    if (!stream.ready(surface)) {
      return Infinity;
    }
    const work = prepare(configuration, now);
    if (work === undefined) {
      // An expired source cannot keep a previously displayed positioning or training frame.
      cached = undefined;
      return Infinity;
    }
    const { plan, checkpoint } = work;
    const next = now + (plan.nextChangeMs ?? Infinity);
    if (plan.animated && cached !== undefined && now < cached.nextFrameAt) {
      return Math.min(next, cached.nextFrameAt);
    }
    const pixelsChanged =
      plan.animated ||
      cached === undefined ||
      cached.key !== plan.key ||
      cached.rowKey !== plan.rowKey ||
      cached.sourceId !== checkpoint.sourceId ||
      cached.preview !== checkpoint.preview;
    if (pixelsChanged || now >= (cached?.refreshAt ?? Infinity)) {
      if (!(await publish(work, now, pixelsChanged, current))) {
        return Infinity;
      }
    }
    return Math.min(next, nextPaintAt(work, now));
  }
  return {
    render,
    invalidate: () => {
      cached = undefined;
    },
  };
}
export { createSurfaceRenderer, sourceExpired, sourceLifetimeMs };
export type { Checkpoint, SurfaceSettings };
