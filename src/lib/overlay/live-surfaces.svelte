<script lang="ts">
  import { hostSpike } from "$src/host/host-spike";
  import { onMount } from "svelte";

  import { drawOverlay } from "./draw-overlay";
  import type { OverlayFrame } from "./overlay-frame";
  import { createSurfaceStream } from "./surface-stream";

  type Checkpoint = { sourceId: string; sequence: number; elapsedMs: number; revision: number };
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
    previewSurface: "timeline" | "alerts";
  } = $props();
  let snapshotAt = 0;
  $effect(() => {
    snapshotAt = checkpoint === undefined ? 0 : performance.now();
  });
  const positions = $derived({ timeline: timelinePositioning, alerts: alertsPositioning }),
    isPreviewing = (surface: "timeline" | "alerts") =>
      demoFrame !== undefined ||
      positions[surface] ||
      (surface === previewSurface && performance.now() < previewUntil);

  onMount(() => {
    const stream = createSurfaceStream(failed),
      canvases = {
        timeline: document.createElement("canvas"),
        alerts: document.createElement("canvas"),
      };
    let disposed = false,
      timer: ReturnType<typeof setTimeout> | undefined,
      cleared = false;
    const renderSurface = async (
      surface: "timeline" | "alerts",
      current: Checkpoint | undefined,
      age: number,
    ) => {
      if (!stream.ready(surface)) {
        return;
      }
      const positioning = isPreviewing(surface);
      if (!positioning && (current === undefined || age > 3000)) {
        return;
      }
      const settings = demoFrame ?? (positioning ? preview : frame),
        canvas = canvases[surface],
        display = {
          ...settings,
          positioning: positions[surface],
          timeOffsetMs: positioning ? 0 : Math.max(0, age),
        };
      // Interpolate display time only; observations alone advance the encounter engine.
      const hadFailure = await drawOverlay(canvas, display, surface);
      if (
        disposed ||
        current !== checkpoint ||
        (!positioning && performance.now() - snapshotAt >= 3000)
      ) {
        return;
      }
      if (hadFailure) {
        failed();
      }
      stream.send(surface, canvas, {
        sourceId: current?.sourceId ?? "preview",
        sequence: current?.sequence ?? 0,
        expiresMs: positioning ? null : (current?.elapsedMs ?? 0) + 3000,
        preview: positioning,
      });
    };
    const render = async () => {
      const started = performance.now(),
        current = checkpoint,
        age = started - snapshotAt;
      try {
        if (current === undefined || age > 3000) {
          if (!cleared) {
            hostSpike.clearOverlays();
          }
          cleared = true;
        } else {
          cleared = false;
        }
        await Promise.all([
          renderSurface("timeline", current, age),
          renderSurface("alerts", current, age),
        ]);
      } catch {
        if (!disposed) {
          hostSpike.clearOverlays();
          failed();
        }
      } finally {
        if (!disposed) {
          timer = globalThis.setTimeout(
            () => render().catch(failed),
            Math.max(1, 1000 / 60 - (performance.now() - started)),
          );
        }
      }
    };
    render().catch(failed);
    return () => {
      disposed = true;
      globalThis.clearTimeout(timer);
      stream.dispose();
    };
  });
</script>
