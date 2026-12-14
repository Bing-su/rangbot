<script lang="ts">
  import { yieldToBrowser } from "$src/lib/yield-to-browser";

  import { drawOverlay } from "./draw-overlay";
  import { type OverlayFrame, playbackOffset } from "./overlay-frame";
  import { previewDeadline } from "./surface-plan";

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
  let latest: OverlayFrame | undefined;
  let wake: (() => void) | undefined;

  function display(target: HTMLCanvasElement, scratch: HTMLCanvasElement) {
    const context = target.getContext("2d");
    if (context === null) {
      throw new Error("Canvas is unavailable");
    }
    if (target.width !== scratch.width || target.height !== scratch.height) {
      target.width = scratch.width;
      target.height = scratch.height;
    }
    context.clearRect(0, 0, target.width, target.height);
    context.drawImage(scratch, 0, 0);
  }

  $effect(() => {
    latest = $state.snapshot(presentation);
    wake?.();
  });

  $effect(() => {
    const target = canvas,
      selected = surface;
    let cancelled = false;
    let rendering = false;
    let animation = 0;
    let deadline: number | undefined;
    if (target !== undefined) {
      let render: (now: number) => Promise<void>;
      const scratch = document.createElement("canvas"),
        schedule = () => {
          if (!rendering && animation === 0) {
            animation = requestAnimationFrame((now) => {
              animation = 0;
              render(now).catch(() => {
                if (!cancelled) {
                  failed = true;
                }
              });
            });
          }
        };
      const readyToPaint = (current: OverlayFrame, now: number) => {
        if (current.playback?.playing === true) {
          const next = previewDeadline(now, current.timelineOptions?.fps ?? 60, deadline);
          if (next === undefined) {
            schedule();
            return false;
          }
          deadline = next;
        } else {
          deadline = undefined;
        }
        return true;
      };
      render = async (now: number) => {
        const current = latest;
        if (current === undefined || !readyToPaint(current, now)) {
          return;
        }
        rendering = true;
        try {
          const assetFailed = await drawOverlay(
            scratch,
            {
              ...current,
              renderAtMs: now,
              timeOffsetMs: playbackOffset(current, now),
            },
            selected,
            { current: () => !cancelled && latest === current },
          );
          if (!cancelled && latest === current) {
            display(target, scratch);
            failed = assetFailed;
          }
        } catch {
          if (!cancelled) {
            target.getContext("2d")?.clearRect(0, 0, target.width, target.height);
            failed = true;
          }
        } finally {
          rendering = false;
          if (
            !cancelled &&
            (latest !== current || (selected === "timeline" && current.playback?.playing === true))
          ) {
            schedule();
          }
        }
      };
      wake = schedule;
      yieldToBrowser()
        .then(() => {
          if (!cancelled) {
            schedule();
          }
          return undefined;
        })
        .catch(() => {
          if (!cancelled) {
            failed = true;
          }
        });
    }
    return () => {
      cancelled = true;
      cancelAnimationFrame(animation);
      wake = undefined;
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
