<script lang="ts">
  const {
    entries,
    label,
  }: {
    entries: { label: string; lang?: string; progress?: number | undefined; remaining: string }[];
    label: string;
  } = $props();
</script>

<ol
  aria-label={label}
  class="w-64 max-w-full space-y-1 rounded-md bg-slate-950/90 p-2 text-slate-50"
>
  {#each entries as entry}
    <li
      class="relative flex items-baseline justify-between gap-4 overflow-hidden rounded-sm bg-slate-800/70 px-3 py-2 text-sm"
    >
      <span lang={entry.lang} class="min-w-0 [overflow-wrap:anywhere]">{entry.label}</span>
      <span class="shrink-0 font-medium tabular-nums">{entry.remaining}</span>
      {#if entry.progress !== undefined}
        <span
          aria-hidden="true"
          class="absolute bottom-0 left-0 h-0.5 bg-slate-300"
          style:width={`${entry.progress * 100}%`}
        ></span>
      {/if}
    </li>
  {/each}
</ol>
