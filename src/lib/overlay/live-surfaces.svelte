<script lang="ts">
  import { type DiagnosticPreviewStatus, hostClient } from "$src/host/host-client";
  import { onMount } from "svelte";

  import { drawOverlay } from "./draw-overlay";
  import type { OverlayFrame } from "./overlay-frame";
  import { surfacePlan } from "./surface-plan";
  import { createSurfaceStream } from "./surface-stream";

  type Checkpoint = { sourceId: string; sequence: number; elapsedMs: number; revision: number };
  type Surface = "timeline" | "alerts";
  const {
    checkpoint,
    frame,
    demoFrame,
    preview,
    previewUntil,
    previewSurface,
    timelinePositioning,
    alertsPositioning,
    failed,
  }: {
    checkpoint: Checkpoint | undefined;
    frame: OverlayFrame;
    demoFrame?: OverlayFrame | undefined;
    preview: OverlayFrame;
    timelinePositioning: boolean;
    alertsPositioning: boolean;
    failed: () => void;
    previewUntil: number;
    previewSurface: Surface;
  } = $props();
  let snapshotAt = 0;
  let drawDiagnostic: (() => Promise<DiagnosticPreviewStatus>) | undefined;

  export async function previewDiagnostic(): Promise<DiagnosticPreviewStatus> {
    return (await drawDiagnostic?.()) ?? "unavailable";
  }
  $effect(() => {
    snapshotAt = checkpoint === undefined ? 0 : performance.now();
  });

  onMount(() => {
    type Settings = {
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
      sourceId: string;
      preview: boolean;
      refreshAt: number;
      nextFrameAt: number;
    };
    let settings: Settings | undefined,
      disposed = false,
      rendering = false,
      requested = false,
      cleared = false,
      render: () => Promise<void>,
      timer: ReturnType<typeof setTimeout> | undefined;
    const cached = new Map<Surface, Cached>(),
      canvases = {
        timeline: document.createElement("canvas"),
        alerts: document.createElement("canvas"),
      },
      schedule = (at: number) => {
        globalThis.clearTimeout(timer);
        timer = globalThis.setTimeout(
          () => render().catch(failed),
          Math.max(0, at - performance.now()),
        );
      },
      wake = () => {
        if (disposed) {
          return;
        }
        requested = true;
        if (!rendering) {
          schedule(performance.now());
        }
      },
      stream = createSurfaceStream(failed, wake);

    drawDiagnostic = async () => {
      const canvas = document.createElement("canvas");
      await drawOverlay(canvas, $state.snapshot(preview));
      return disposed ? "unavailable" : stream.previewDiagnostic(canvas);
    };

    $effect(() => {
      // Track nested settings before async drawing so resize, opacity and localization wake the renderer.
      settings = {
        current: checkpoint,
        live: $state.snapshot(frame),
        preview: $state.snapshot(preview),
        demo: $state.snapshot(demoFrame),
        until: previewUntil,
        surface: previewSurface,
        positions: { timeline: timelinePositioning, alerts: alertsPositioning },
      };
      wake();
    });

    const prepareSurface = (surface: Surface, configuration: Settings, now: number) => {
      const current = configuration.current,
        age = now - snapshotAt,
        positioning =
          configuration.demo !== undefined ||
          configuration.positions[surface] ||
          (surface === configuration.surface && now < configuration.until);
      if (!positioning && (current === undefined || age > 3000)) {
        return undefined;
      }
      const value =
          configuration.demo ?? (positioning ? configuration.preview : configuration.live),
        display = {
          ...value,
          positioning: configuration.positions[surface],
          timeOffsetMs: positioning ? 0 : Math.max(0, age),
        };
      return {
        configuration,
        current,
        positioning,
        display,
        sourceId: current?.sourceId ?? "preview",
        plan: surfacePlan(surface, display, display.timeOffsetMs, positioning),
      };
    };
    type Work = NonNullable<ReturnType<typeof prepareSurface>>;

    const publishSurface = async (
      surface: Surface,
      work: Work,
      now: number,
      pixelsChanged: boolean,
    ) => {
      const canvas = canvases[surface];
      let hadFailure = false;
      if (pixelsChanged) {
        hadFailure = await drawOverlay(canvas, work.display, surface);
      }
      if (disposed || settings !== work.configuration || work.current !== checkpoint) {
        // The canvas may hold pixels from a stale frame even if its cache key returns.
        cached.delete(surface);
        return false;
      }
      if (hadFailure) {
        failed();
      }
      stream.send(
        surface,
        canvas,
        {
          sourceId: work.sourceId,
          sequence: work.current?.sequence ?? 0,
          expiresMs: work.positioning ? null : (work.current?.elapsedMs ?? 0) + 3000,
          preview: work.positioning,
        },
        pixelsChanged,
      );
      cached.set(surface, {
        key: work.plan.key,
        sourceId: work.sourceId,
        preview: work.positioning,
        refreshAt: now + work.plan.refreshMs,
        nextFrameAt: now + 1000 / 60,
      });
      return true;
    };

    const renderSurface = async (
      surface: Surface,
      configuration: Settings,
      now: number,
    ): Promise<number> => {
      if (!stream.ready(surface)) {
        return Infinity;
      }
      const work = prepareSurface(surface, configuration, now);
      if (work === undefined) {
        return Infinity;
      }
      const { plan, sourceId, positioning } = work,
        previous = cached.get(surface),
        changed =
          previous?.key !== plan.key ||
          previous.sourceId !== sourceId ||
          previous.preview !== positioning,
        next = plan.nextChangeMs === undefined ? Infinity : now + plan.nextChangeMs;
      if (plan.animated && previous !== undefined && now < previous.nextFrameAt) {
        return Math.min(next, previous.nextFrameAt);
      }
      const pixelsChanged = changed || plan.animated;
      if (pixelsChanged || now >= (previous?.refreshAt ?? Infinity)) {
        if (!(await publishSurface(surface, work, now, pixelsChanged))) {
          return Infinity;
        }
      }
      return Math.min(
        next,
        plan.animated ? now + 1000 / 60 : (cached.get(surface)?.refreshAt ?? Infinity),
      );
    };

    const sourceDeadline = (configuration: Settings, now: number): number => {
      let next = Infinity;
      if (configuration.current === undefined || now - snapshotAt > 3000) {
        if (!cleared) {
          hostClient.clearOverlays();
          cached.clear();
        }
        cleared = true;
      } else {
        cleared = false;
        next = snapshotAt + 3001;
      }
      return Math.min(next, configuration.until > now ? configuration.until + 1 : Infinity);
    };

    render = async () => {
      if (disposed || settings === undefined) {
        return;
      }
      const configuration = settings,
        now = performance.now();
      rendering = true;
      requested = false;
      let next = Infinity;
      try {
        next = sourceDeadline(configuration, now);
        const deadlines = await Promise.all([
          renderSurface("timeline", configuration, now),
          renderSurface("alerts", configuration, now),
        ]);
        next = Math.min(next, ...deadlines, stream.deadline() ?? Infinity);
      } catch {
        if (!disposed) {
          hostClient.clearOverlays();
          failed();
        }
      } finally {
        rendering = false;
        if (!disposed && (requested || Number.isFinite(next))) {
          schedule(requested ? performance.now() : Math.max(performance.now() + 1, next));
        }
      }
    };
    wake();
    return () => {
      disposed = true;
      drawDiagnostic = undefined;
      globalThis.clearTimeout(timer);
      stream.dispose();
    };
  });
</script>
