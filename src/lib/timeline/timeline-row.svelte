<script lang="ts">
  // Infer the already-validated row contract from the shared layout helper.
  import { timelineLayout } from "./timeline-layout";

  const { entry }: { entry: Parameters<typeof timelineLayout.fraction>[0] } = $props(),
    fill = $derived(timelineLayout.fraction(entry));
</script>

<li
  class="relative flex h-[22px] min-w-0 items-center justify-between gap-1 overflow-hidden rounded-[3px] bg-slate-800/75 px-1.5 text-xs leading-none text-slate-50"
>
  {#if fill !== undefined}
    <span
      aria-hidden="true"
      class="absolute inset-y-0 left-0 bg-cyan-800/90"
      style:width={`${fill * 100}%`}
    ></span>
  {/if}
  <span lang={entry.lang} title={entry.label} class="relative min-w-0 truncate">{entry.label}</span>
  <span class="relative shrink-0 tabular-nums">{entry.remaining}</span>
</li>
