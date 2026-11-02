<script lang="ts">
  /* oxlint-disable no-ternary -- Fixed checkpoints make the authored example repeatable. */
  import type { i18n as I18n, TFunction } from "i18next";
  import { onMount } from "svelte";

  import hydaelynPreview from "../content/encounters/06-endwalker/trials/hydaelyn-ex/preview";
  import content from "../engine/content";
  import { Button } from "./shadcn/components/ui/button";
  import TimelineList from "./timeline-list.svelte";

  let optionId: string | undefined = $state(),
    elapsedMs = $state(20_000),
    merged = $state(false),
    playing = $state(false);
  const {
      catalog,
      language,
      translate,
    }: { catalog: I18n; language: string; translate: TFunction } = $props(),
    numbers = $derived(
      new Intl.NumberFormat(language, { maximumFractionDigits: 1, minimumFractionDigits: 1 }),
    ),
    frame = $derived(hydaelynPreview.frame(elapsedMs, optionId, merged)),
    text = (id: string) => {
      const result = content.translate(catalog, id, { language });
      if (result.kind === "translated") {
        return { label: result.text, lang: result.language };
      }
      return { label: translate("app.missingTranslation", { key: id }), lang: undefined };
    },
    confirmed = $derived(
      frame.confirmed.map((event) => ({
        ...text(event.id),
        remaining: numbers.format(event.remainingMs / 1000),
        remainingMs: event.remainingMs,
      })),
    ),
    relative = (entries: typeof frame.afterMerge) =>
      entries.map((event) => ({
        ...text(event.id),
        remaining: `+${numbers.format(event.relativeMs / 1000)}`,
      })),
    alternatives = $derived(
      frame.alternatives.map((option) => ({
        entries: relative(option.entries),
        label: text(option.entries[0]?.id ?? option.id).label,
      })),
    ),
    select = (id?: string) => {
      optionId = id;
      elapsedMs = id === undefined ? 20_000 : hydaelynPreview.selectedAtMs + 1000;
      merged = false;
      playing = false;
    };

  onMount(() => {
    const interval = globalThis.setInterval(() => {
      if (playing) {
        // Stop before an unobserved choice or merge rather than invent its signal.
        const limit = optionId === undefined ? 42_300 : (frame.mergeAtMs ?? 0) - 2500;
        elapsedMs = Math.min(elapsedMs + 100, merged ? 130_000 : limit);
        if (elapsedMs >= (merged ? 130_000 : limit)) {
          playing = false;
        }
      }
    }, 100);
    return () => globalThis.clearInterval(interval);
  });
</script>

<div class="space-y-3">
  <p>{translate("app.branchPreviewDescription")}</p>
  <div role="group" aria-label={translate("app.branchPreviewState")} class="flex flex-wrap gap-2">
    <Button variant="outline" aria-pressed={optionId === undefined} onclick={() => select()}
      >{translate("app.branchBefore")}</Button
    >
    {#each hydaelynPreview.options as option}
      <Button
        variant="outline"
        aria-pressed={optionId === option.id && !merged}
        onclick={() => select(option.id)}
      >
        {text(option.events[0]?.id ?? option.id).label}
      </Button>
    {/each}
    <Button
      variant="outline"
      disabled={optionId === undefined}
      aria-pressed={merged}
      onclick={() => {
        elapsedMs = (frame.mergeAtMs ?? 0) + 1000;
        merged = true;
        playing = false;
      }}>{translate("app.branchMerge")}</Button
    >
    <Button
      variant="outline"
      aria-pressed={playing}
      onclick={() => {
        playing = !playing;
      }}>{translate(playing ? "app.previewPause" : "app.previewPlay")}</Button
    >
  </div>
  <div class="min-h-[340px] rounded-md bg-slate-200 p-4">
    <TimelineList
      entries={confirmed}
      {alternatives}
      afterMerge={relative(frame.afterMerge)}
      label={translate("app.branchPreview")}
      selectionLabel={translate("app.branchRelative")}
      mergeLabel={translate("app.mergeRelative")}
    />
  </div>
</div>
