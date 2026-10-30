<script lang="ts">
  const {
    entries,
    label,
  }: {
    entries: { label: string; lang?: string; remaining: string }[];
    label: string;
  } = $props();
</script>

<ol
  aria-label={label}
  class="w-64 max-w-full space-y-1 rounded-md bg-slate-950/90 p-2 text-slate-50"
>
  {#each entries as entry}
    <li
      class="flex items-baseline justify-between gap-4 rounded-sm bg-slate-800/70 px-3 py-2 text-sm"
    >
      <span lang={entry.lang} class="min-w-0 [overflow-wrap:anywhere]">{entry.label}</span>
      <span class="shrink-0 font-medium tabular-nums">{entry.remaining}</span>
    </li>
  {/each}
</ol>
