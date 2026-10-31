<script lang="ts">
  /* oxlint-disable no-magic-numbers, max-statements -- Publish only the current completed canvas frame. */
  import drawOverlay from "./draw-overlay";
  import type OverlayFrame from "./overlay-frame";

  const {
    errorText,
    label,
    presentation,
  }: { errorText: string; label: string; presentation: OverlayFrame } = $props();
  let canvas: HTMLCanvasElement | undefined = $state(),
    failed = $state(false);

  $effect(() => {
    const target = canvas,
      current = presentation;
    let cancelled = false;
    if (target !== undefined) {
      const scratch = document.createElement("canvas"),
        render = async () => {
          try {
            await drawOverlay(scratch, current);
            if (!cancelled) {
              const context = target.getContext("2d");
              if (context === null) {
                throw new Error("Canvas is unavailable");
              }
              target.width = scratch.width;
              target.height = scratch.height;
              context.drawImage(scratch, 0, 0);
              failed = false;
            }
          } catch {
            if (!cancelled) {
              target.getContext("2d")?.clearRect(0, 0, target.width, target.height);
              failed = true;
            }
          }
        };
      void render();
    }
    return () => {
      cancelled = true;
    };
  });
</script>

<div role="img" aria-label={label}>
  <canvas bind:this={canvas} aria-hidden="true" class="max-w-full rounded-md bg-slate-300"></canvas>
</div>
{#if failed}<p role="status">{errorText}</p>{/if}
