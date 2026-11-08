<script lang="ts">
  import { yieldToBrowser } from "$src/lib/yield-to-browser";

  import { drawOverlay } from "./draw-overlay";
  import type { OverlayFrame } from "./overlay-frame";

  const {
    errorText,
    label,
    presentation,
    surface = "timeline",
  }: {
    errorText: string;
    label: string;
    presentation: OverlayFrame;
    surface?: "timeline" | "alerts";
  } = $props();
  let canvas: HTMLCanvasElement | undefined = $state(),
    failed = $state(false);

  $effect(() => {
    const target = canvas,
      { overflowLabel, ...frame } = presentation,
      // Track nested settings before yielding, and preserve the formatter as a callable value.
      current = { ...$state.snapshot(frame), overflowLabel },
      selected = surface;
    let cancelled = false;
    if (target !== undefined) {
      const scratch = document.createElement("canvas"),
        render = async () => {
          try {
            // Optional font/canvas work must not extend the first settings layout task.
            await yieldToBrowser();
            if (cancelled) {
              return;
            }
            const assetFailed = await drawOverlay(scratch, current, selected);
            if (!cancelled) {
              const context = target.getContext("2d");
              if (context === null) {
                throw new Error("Canvas is unavailable");
              }
              target.width = scratch.width;
              target.height = scratch.height;
              context.drawImage(scratch, 0, 0);
              failed = assetFailed;
            }
          } catch {
            if (!cancelled) {
              target.getContext("2d")?.clearRect(0, 0, target.width, target.height);
              failed = true;
            }
          }
        };
      render().catch(() => {
        if (!cancelled) {
          failed = true;
        }
      });
    }
    return () => {
      cancelled = true;
    };
  });
</script>

<div role="img" aria-label={label} class="max-h-[28rem] overflow-auto">
  <canvas
    bind:this={canvas}
    aria-hidden="true"
    style:width={`${presentation.surfaceSizes[surface].width}px`}
    class="h-auto max-w-full rounded-md bg-slate-300"
  ></canvas>
</div>
{#if failed}<p role="status">{errorText}</p>{/if}
