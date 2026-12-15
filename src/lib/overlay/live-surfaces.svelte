<script lang="ts">
  import { type DiagnosticPreviewStatus, hostClient } from "$src/host/host-client";
  import { onMount } from "svelte";

  import { drawOverlay, prepareOverlayFonts } from "./draw-overlay";
  import type { OverlayFrame } from "./overlay-frame";
  import {
    type Checkpoint,
    type SurfaceSettings,
    createSurfaceRenderer,
    sourceExpired,
    sourceLifetimeMs,
  } from "./surface-renderer";
  import { type Surface, createSurfaceStream } from "./surface-stream";
  import { type TimelineDelivery, createTimelineDeliveryMeter } from "./timeline-delivery";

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
  let drawDiagnostic: (() => Promise<DiagnosticPreviewStatus>) | undefined;
  let measureDelivery: ((signal: AbortSignal) => Promise<TimelineDelivery | undefined>) | undefined;

  export async function measureTimeline(
    signal: AbortSignal,
  ): Promise<TimelineDelivery | undefined> {
    return measureDelivery?.(signal);
  }

  export async function previewDiagnostic(): Promise<DiagnosticPreviewStatus> {
    return (await drawDiagnostic?.()) ?? "unavailable";
  }

  onMount(() => {
    let settings: SurfaceSettings | undefined,
      disposed = false,
      rendering = false,
      requested = false,
      cleared = false,
      render: () => Promise<void>,
      timer: ReturnType<typeof setTimeout> | undefined;
    const schedule = (at: number) => {
        globalThis.clearTimeout(timer);
        timer = globalThis.setTimeout(
          () => render().catch(failed),
          Math.max(0, Math.ceil(at - performance.now())),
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
      meter = createTimelineDeliveryMeter(),
      stream = createSurfaceStream(failed, wake, meter);

    const timeline = createSurfaceRenderer("timeline", stream, failed);
    const alerts = createSurfaceRenderer("alerts", stream, failed);
    measureDelivery = meter.measure;

    drawDiagnostic = async () => {
      const canvas = document.createElement("canvas");
      await drawOverlay(canvas, $state.snapshot(preview));
      return disposed ? "unavailable" : stream.previewDiagnostic(canvas);
    };

    $effect(() => {
      // Track nested settings before async drawing so resize, opacity and localization wake the renderer.
      // Preference changes must not restart the live countdown.
      const snapshotAt =
        settings !== undefined && settings.current === checkpoint
          ? settings.snapshotAt
          : performance.now();
      // A new preview lease needs pixels even if the host cleared an identical paused sample.
      if (previewUntil > 0 && settings?.until !== previewUntil) {
        const renderer = previewSurface === "timeline" ? timeline : alerts;
        renderer.invalidate();
      }
      settings = {
        current: checkpoint,
        snapshotAt,
        live: $state.snapshot(frame),
        preview: $state.snapshot(preview),
        demo: $state.snapshot(demoFrame),
        until: previewUntil,
        surface: previewSurface,
        positions: { timeline: timelinePositioning, alerts: alertsPositioning },
      };
      wake();
    });

    const sourceDeadline = (configuration: SurfaceSettings, now: number): number => {
      let next = Infinity;
      if (sourceExpired(configuration, now)) {
        if (!cleared) {
          hostClient.clearOverlays();
          timeline.invalidate();
          alerts.invalidate();
        }
        cleared = true;
      } else {
        cleared = false;
        next = configuration.snapshotAt + sourceLifetimeMs + 1;
      }
      return Math.min(next, configuration.until > now ? configuration.until + 1 : Infinity);
    };

    render = async () => {
      if (disposed || settings === undefined) {
        return;
      }
      rendering = true;
      requested = false;
      let next = Infinity;
      try {
        await prepareOverlayFonts();
        if (disposed) {
          return;
        }
        const configuration = settings,
          now = performance.now();
        next = sourceDeadline(configuration, now);
        const current = () =>
          !disposed && settings === configuration && configuration.current === checkpoint;
        const deadlines = await Promise.all([
          timeline.render(configuration, now, current),
          alerts.render(configuration, now, current),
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
      measureDelivery = undefined;
      meter.dispose();
      drawDiagnostic = undefined;
      globalThis.clearTimeout(timer);
      stream.dispose();
    };
  });
</script>
