<script lang="ts">
  import { registry } from "$src/content/registry";
  import { content } from "$src/engine/content";
  import { replay } from "$src/engine/replay";
  import { replayRecordingSchema } from "$src/engine/replay-recording";
  import type { OverlayAppearance } from "$src/lib/overlay/overlay-model";
  import * as Accordion from "$src/lib/shadcn/components/ui/accordion";
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import { yieldToBrowser } from "$src/lib/yield-to-browser";
  import ChevronDown from "@lucide/svelte/icons/chevron-down";
  import FileUp from "@lucide/svelte/icons/file-up";
  import TriangleAlert from "@lucide/svelte/icons/triangle-alert";
  import type { TFunction } from "i18next";
  import type { Snippet } from "svelte";
  import { onDestroy } from "svelte";
  import { buildRevision } from "virtual:rangbot-build";

  import { createReplayInspection, emptyInspection } from "./replay-inspection";
  import type { Guidance } from "./replay-inspection";
  import { type ReplayTimeline, collectReplayTimeline } from "./replay-timeline";
  import ReplayTimelinePanel from "./replay-timeline-panel.svelte";

  type Catalogs = Map<string, Awaited<ReturnType<typeof content.createI18n>>>;
  let {
    translate,
    recorder,
    appearance,
    uiLanguage,
  }: {
    translate: TFunction;
    recorder: Snippet;
    appearance: OverlayAppearance;
    uiLanguage: string;
  } = $props();
  let fileName = $state("");
  let fileInput = $state<HTMLInputElement | null>(null);
  let expandedRow = $state<number>();
  let problemHeading = $state<HTMLHeadingElement>();
  let status = $state("empty");
  let report = $state.raw(emptyInspection());
  let catalogs: Catalogs = $state.raw(new Map());
  let recordedRevision = $state<string>();
  let playback = $state.raw<{ timeline: ReplayTimeline; contentLanguage: string }>();
  const { processed, failures, gaps, sourceLosses, timelineFaultCount, totalRows, firstProblem } =
    $derived(report);
  let version = 0;
  const stop = () => {
    version += 1;
    status = "cancelled";
  };
  const reset = () => {
    version += 1;
    status = "running";
    report = emptyInspection();
    playback = undefined;
    expandedRow = undefined;
    recordedRevision = undefined;
  };
  onDestroy(() => {
    version += 1;
  });

  function translateGuidance(row: Guidance) {
    if (row.kind === "withdrawn") {
      return { ...row, text: translate("replay.inspection.withdrawn"), speech: "" };
    }
    const { alert } = row;
    const catalog = catalogs.get(alert.contentId ?? "");
    const render = (key: string) => {
      if (catalog === undefined) {
        return translate("replay.inspection.missingTranslation");
      }
      const result = content.translate(catalog, key, { values: alert.values });
      return result.kind === "missing"
        ? translate("replay.inspection.missingTranslation")
        : result.text;
    };
    return {
      ...row,
      text: alert.display === false ? "" : render(alert.messageKey),
      speech: alert.speechKey === undefined ? "" : render(alert.speechKey),
    };
  }

  const rows = $derived(report.rows.map(translateGuidance));

  async function scanRecording(
    recording: ReturnType<typeof replayRecordingSchema.parse>,
    request: number,
  ): Promise<ReplayTimeline | undefined> {
    const inspection = createReplayInspection();
    const timeline = collectReplayTimeline(recording.inputs);
    try {
      let index = 0;
      for (const { input, frame } of replay.recordingFrames(registry, recording)) {
        // An input gap can also clear the source. Count recorded disconnections separately.
        inspection.append(frame, input.kind === "sourceLost");
        timeline.append(frame.state, input.elapsedMs);
        index += 1;
        if (index % 100 === 0) {
          report = inspection.snapshot();
          // Replay advances in order so the browser can render and handle a cancellation between batches.
          // oxlint-disable-next-line no-await-in-loop
          await yieldToBrowser();
          if (request !== version) {
            return;
          }
        }
      }
    } finally {
      if (request === version) {
        report = inspection.snapshot();
      }
    }
    return timeline.finish();
  }

  async function inspect(
    recording: ReturnType<typeof replayRecordingSchema.parse>,
    request: number,
  ) {
    const loadedCatalogs = new Map(
      await Promise.all(
        registry
          .filter(({ id }) => recording.encounterIds.includes(id))
          .map(
            async (entry) =>
              [
                entry.id,
                await content.createI18n(recording.contentLanguage, entry.catalogs),
              ] as const,
          ),
      ),
    );
    if (request !== version) {
      return;
    }
    catalogs = loadedCatalogs;
    const recordedTimeline = await scanRecording(recording, request);
    if (request !== version) {
      return;
    }
    if (recordedTimeline !== undefined) {
      playback = { timeline: recordedTimeline, contentLanguage: recording.contentLanguage };
    }
    status = "complete";
  }

  async function load() {
    const file = fileInput?.files?.[0];
    if (fileInput === null || file === undefined) {
      return;
    }
    fileInput.value = "";
    fileName = file.name;
    reset();
    const request = version;
    try {
      if (file.size > 20_000_000) {
        status = "tooLarge";
        return;
      }
      const recording = replayRecordingSchema.parse(JSON.parse(await file.text()));
      if (request !== version) {
        return;
      }
      recordedRevision = recording.revision;
      await inspect(recording, request);
    } catch {
      if (request === version) {
        status = "invalid";
      }
    }
  }
</script>

<section class="space-y-4 text-sm" aria-labelledby="replay-inspection-title">
  <div class="flex flex-wrap items-center justify-between gap-2">
    <h2 id="replay-inspection-title" class="font-semibold">
      {translate("replay.inspection.title")}
    </h2>
    <Button onclick={() => fileInput?.click()}>
      <FileUp aria-hidden="true" />{translate("replay.inspection.openFile")}
    </Button>
    <input
      bind:this={fileInput}
      class="hidden"
      aria-label={translate("replay.inspection.file")}
      type="file"
      accept=".json,application/json"
      onchange={load}
    />
  </div>
  {@render recorder()}
  <div class="space-y-2">
    {#if fileName !== ""}
      <h3 class="break-all font-medium">{fileName}</h3>
    {/if}
    {#if recordedRevision !== undefined && recordedRevision !== buildRevision}
      <div role="note" class="max-w-prose">
        <Accordion.Root type="single">
          <Accordion.Item value="build" class="border-0">
            <Accordion.Trigger level={4} class="gap-2 py-1 text-muted-foreground">
              {translate("replay.inspection.buildMismatch")}
            </Accordion.Trigger>
            <Accordion.Content class="pb-2">
              <p class="break-all">
                {translate("replay.inspection.differentBuild", {
                  recorded: recordedRevision,
                  current: buildRevision,
                })}
              </p>
            </Accordion.Content>
          </Accordion.Item>
        </Accordion.Root>
      </div>
    {/if}
    <div class="flex flex-wrap items-center gap-2">
      <p
        role="status"
        class={[
          "max-w-prose",
          status === "invalid" || status === "tooLarge"
            ? "text-destructive"
            : "text-muted-foreground",
        ]}
      >
        {translate(`replay.inspection.status.${status}`)}
      </p>
      {#if status === "running"}<Button variant="outline" onclick={stop}
          >{translate("replay.inspection.cancel")}</Button
        >{/if}
    </div>
    {#if processed > 0 || status === "complete"}
      <p class="tabular-nums">
        {translate("replay.inspection.summary", { processed, failures, gaps, count: totalRows })}
        {#if sourceLosses > 0}
          · {translate("replay.inspection.sourceLossSummary", { count: sourceLosses })}{/if}
        {#if timelineFaultCount > 0}
          · {translate("replay.inspection.timelineFaultSummary", {
            count: timelineFaultCount,
          })}{/if}
      </p>
    {/if}
    {#if firstProblem !== undefined}
      <Button variant="outline" size="sm" onclick={() => problemHeading?.focus()}>
        <TriangleAlert aria-hidden="true" />{translate("replay.inspection.jumpToProblem")}
      </Button>
    {/if}
  </div>
  {#if status === "empty"}
    <p class="max-w-prose text-muted-foreground">{translate("replay.inspection.description")}</p>
  {/if}
  {#if playback !== undefined}
    <ReplayTimelinePanel
      timeline={playback.timeline}
      contentLanguage={playback.contentLanguage}
      {appearance}
      {uiLanguage}
      {translate}
      {catalogs}
    />
  {/if}
  {#if rows.length > 0}
    <p class="text-xs text-muted-foreground">{translate("replay.inspection.retention")}</p>
    <table class="w-full table-fixed text-left text-xs">
      <thead>
        <tr>
          <th class="w-24 p-2">{translate("replay.inspection.time")}</th>
          <th class="p-2">{translate("replay.inspection.display")}</th>
        </tr>
      </thead>
      <tbody>
        {#each rows as row, index (totalRows - rows.length + index)}
          {@const id = totalRows - rows.length + index}
          <tr class="border-t align-top">
            <td class="p-2 tabular-nums">{(row.time / 1000).toFixed(3)}</td>
            <td class="p-1">
              <Button
                variant="ghost"
                class="h-auto min-h-8 w-full justify-between px-1 text-left whitespace-normal"
                aria-expanded={expandedRow === id}
                onclick={() => (expandedRow = expandedRow === id ? undefined : id)}
              >
                <span class="min-w-0 wrap-break-word"
                  >{row.text || translate("replay.inspection.noDisplay")}</span
                >
                <ChevronDown class={expandedRow === id ? "rotate-180" : ""} aria-hidden="true" />
              </Button>
            </td>
          </tr>
          {#if expandedRow === id}
            <tr class="bg-muted/50"
              ><td colspan="2" class="space-y-1 p-3">
                <p>{translate(`replay.inspection.change.${row.kind}`)}</p>
                <p class="wrap-break-word">
                  {translate("replay.inspection.speech")} · {row.speech || "—"}
                </p>
              </td></tr
            >
          {/if}
        {/each}
      </tbody>
    </table>
  {/if}
  {#if firstProblem !== undefined}
    <section class="space-y-2 border-t pt-3" aria-labelledby="replay-first-problem">
      <h3 id="replay-first-problem" class="font-semibold" tabindex="-1" bind:this={problemHeading}>
        {translate("replay.inspection.firstProblem", {
          time: (firstProblem.time / 1000).toFixed(3),
        })}
      </h3>
      {#if firstProblem.gap}
        <p>
          {translate("replay.inspection.gapEvidence", { sequence: firstProblem.sequence ?? "—" })}
        </p>
      {/if}
      {#if firstProblem.sourceLost}
        <p>
          {translate("replay.inspection.sourceLossEvidence", {
            sequence: firstProblem.sequence ?? "—",
          })}
        </p>
      {/if}
      {#each firstProblem.failures as failure}
        <p class="wrap-break-word">
          {translate(`replay.inspection.failure.${failure.reason}`)} ·
          {[failure.contentId, failure.hook, failure.messageKey].filter(Boolean).join(" · ")}
        </p>
      {/each}
      {#each firstProblem.timelineFaults as fault}
        <p class="wrap-break-word">
          {translate(`replay.inspection.timelineFault.${fault.kind}`)} · {fault.contentId} · {fault.id}
        </p>
      {/each}
      {#each [{ key: "before", rows: firstProblem.before }, { key: "after", rows: firstProblem.after }] as context (context.key)}
        <h4 class="text-xs font-medium text-muted-foreground">
          {translate(`replay.inspection.${context.key}`)}
        </h4>
        <ul class="text-xs">
          {#each context.rows.map(translateGuidance) as row}
            <li class="wrap-break-word">
              <span class="tabular-nums">{(row.time / 1000).toFixed(3)}</span> · {row.text ||
                row.speech}
            </li>
          {:else}<li class="text-muted-foreground">
              {translate("replay.inspection.noContext")}
            </li>{/each}
        </ul>
      {/each}
    </section>
  {/if}
</section>
