<script lang="ts">
  import type { Instruction } from "$src/engine/instruction";

  import { drawInstruction } from "./draw-instruction";

  const {
    instruction,
    errorText,
    lang,
    text,
  }: {
    instruction: Instruction;
    errorText: string;
    lang?: string;
    text: string;
  } = $props();

  let canvas: HTMLCanvasElement | undefined = $state(),
    failed = $state(false);

  $effect(() => {
    const target = canvas,
      currentInstruction = instruction;
    if (target !== undefined) {
      let generation = 0;
      // Publish only the newest completed image.
      const render = async () => {
          generation += 1;
          const current = generation,
            scratch = document.createElement("canvas");
          target.getContext("2d")?.clearRect(0, 0, target.width, target.height);
          try {
            await drawInstruction(scratch, currentInstruction);
            if (current === generation) {
              target.width = scratch.width;
              target.height = scratch.height;
              target.getContext("2d")?.drawImage(scratch, 0, 0);
              failed = false;
            }
          } catch {
            if (current === generation) {
              failed = true;
            }
          }
        },
        redraw = () => {
          render().catch(() => {
            failed = true;
          });
        };
      redraw();
      globalThis.addEventListener("resize", redraw);
      return () => {
        generation += 1;
        globalThis.removeEventListener("resize", redraw);
      };
    }
    return undefined;
  });
</script>

<div class="flex max-w-xs items-center gap-3 rounded-md bg-slate-950/90 p-3 text-slate-50">
  <canvas bind:this={canvas} aria-hidden="true" class="h-28 w-28 shrink-0"></canvas>
  <div>
    <p {lang} class="min-w-0 text-sm font-medium leading-snug [overflow-wrap:anywhere]">{text}</p>
    {#if failed}<p role="status">{errorText}</p>{/if}
  </div>
</div>
