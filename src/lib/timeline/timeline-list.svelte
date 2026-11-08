<script lang="ts">
  // The measured width determines whether alternative lanes fit.
  import GitFork from "@lucide/svelte/icons/git-fork";
  import GitMerge from "@lucide/svelte/icons/git-merge";

  import { timelineLayout } from "./timeline-layout";
  import TimelineRow from "./timeline-row.svelte";

  let width = $state(340);
  const {
      entries,
      label,
      alternatives = [],
      afterMerge = [],
      selectionLabel = "",
      mergeLabel = "",
    }: {
      entries: Parameters<typeof timelineLayout.fit>[0]["entries"];
      label: string;
      alternatives?: Parameters<typeof timelineLayout.fit>[0]["alternatives"];
      afterMerge?: Parameters<typeof timelineLayout.fit>[0]["afterMerge"];
      selectionLabel?: string;
      mergeLabel?: string;
    } = $props(),
    visible = $derived(timelineLayout.fit({ afterMerge, alternatives, entries, width }));
</script>

<ol
  aria-label={label}
  bind:clientWidth={width}
  class="w-[340px] max-w-full space-y-0.5 rounded-md bg-slate-950/90 p-1 text-slate-50"
>
  {#each visible.entries as entry}
    <TimelineRow {entry} />
  {/each}
  {#if visible.alternatives.length > 0}
    <li>
      <div class="flex h-[18px] items-center justify-center gap-2 text-[11px] text-slate-300">
        <span aria-hidden="true" class="grow border-t border-dashed border-slate-500"></span>
        <span role="img" aria-label={selectionLabel}
          ><GitFork aria-hidden="true" class="size-3.5" /></span
        >
        <span aria-hidden="true" class="grow border-t border-dashed border-slate-500"></span>
      </div>
      <div
        class="grid gap-x-1 gap-y-0.5"
        style:grid-template-columns={`repeat(${visible.columns}, minmax(0, 1fr))`}
      >
        {#each visible.alternatives as option}
          <ol
            aria-label={option.label}
            class="min-w-0 space-y-0.5 border-l border-dashed border-slate-500 pl-1"
          >
            {#each option.entries as entry}<TimelineRow {entry} />{/each}
          </ol>
        {/each}
      </div>
    </li>
  {/if}
  {#if visible.afterMerge.length > 0}
    <li>
      <div class="flex h-[18px] items-center justify-center gap-2 text-[11px] text-slate-300">
        <span aria-hidden="true" class="grow border-t border-dashed border-slate-500"></span>
        <span role="img" aria-label={mergeLabel}
          ><GitMerge aria-hidden="true" class="size-3.5" /></span
        >
        <span aria-hidden="true" class="grow border-t border-dashed border-slate-500"></span>
      </div>
      <ol aria-label={mergeLabel} class="space-y-0.5">
        {#each visible.afterMerge as entry}<TimelineRow {entry} />{/each}
      </ol>
    </li>
  {/if}
</ol>
