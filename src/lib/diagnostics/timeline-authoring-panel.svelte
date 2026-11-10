<script lang="ts">
  import example from "$src/content/encounters/07-dt/raids/r12s/timeline.kdl?raw";
  import type { CompiledTimeline } from "$src/engine/timeline/timeline-document";
  import { timelineInspection } from "$src/engine/timeline/timeline-inspection";
  import { recordingSchema } from "$src/engine/timeline/timeline-recording";
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import { Input } from "$src/lib/shadcn/components/ui/input";
  import type { TFunction } from "i18next";
  import { z } from "zod";

  let {
    source,
    translate,
  }: { source?: string | CompiledTimeline | undefined; translate: TFunction } = $props();
  let useExample = $state(false);
  let filter = $state("");
  let recording = $state<ReturnType<typeof recordingSchema.parse>>();
  let cutoff = $state(0);
  let failure = $state("");
  let loadVersion = 0;
  let recordedSource: string | CompiledTimeline | undefined;
  const projectionSchema = z.object({
    version: z.literal(1),
    timeline_sha256: z.string().regex(/^[0-9a-f]{64}$/),
    recording: recordingSchema,
  });
  const activeSource = $derived(useExample ? example : source);
  const plan = $derived(
    activeSource === undefined ? undefined : timelineInspection.inspect(activeSource),
  );
  const replay = $derived(
    activeSource === undefined || recording === undefined
      ? undefined
      : timelineInspection.replay(activeSource, recording, cutoff),
  );
  const rows = $derived(
    plan?.rows.filter((row) =>
      `${row.id} ${row.name} ${row.authored?.path ?? ""}`
        .toLowerCase()
        .includes(filter.toLowerCase()),
    ) ?? [],
  );
  $effect(() => {
    if (recordedSource !== activeSource) {
      recordedSource = activeSource;
      recording = undefined;
      failure = "";
    }
  });
  async function readRecording(file: File, expectedSource: string | CompiledTimeline | undefined) {
    if (file.size > 20_000_000) {
      throw new Error(translate("timelineAuthoring.tooLarge"));
    }
    const value = JSON.parse(await file.text()) as unknown;
    const projection = projectionSchema.safeParse(value);
    if (!projection.success) {
      return recordingSchema.parse(value);
    }
    const digest = await crypto.subtle.digest(
      "SHA-256",
      new TextEncoder().encode(
        typeof expectedSource === "string" ? expectedSource : (expectedSource?.source ?? ""),
      ),
    );
    const hash = Array.from(new Uint8Array(digest), (byte) =>
      byte.toString(16).padStart(2, "0"),
    ).join("");
    if (hash !== projection.data.timeline_sha256) {
      throw new Error(translate("timelineAuthoring.wrongTimeline"));
    }
    return projection.data.recording;
  }
  async function loadRecording(event: Event) {
    const file = (event.target as HTMLInputElement).files?.[0];
    if (file === undefined) {
      return;
    }
    loadVersion += 1;
    const version = loadVersion;
    const expectedSource = activeSource;
    try {
      const next = await readRecording(file, expectedSource);
      if (expectedSource !== activeSource || version !== loadVersion) {
        return;
      }
      recording = next;
      cutoff = 0;
      failure = "";
    } catch (error) {
      if (version !== loadVersion || expectedSource !== activeSource) {
        return;
      }
      recording = undefined;
      failure = error instanceof Error ? error.message : String(error);
    }
  }
</script>

<section class="min-w-0 space-y-4" aria-label={translate("timelineAuthoring.title")}>
  <div class="space-y-1">
    <h2 class="text-base font-semibold">{translate("timelineAuthoring.title")}</h2>
    <p class="text-sm text-muted-foreground">{translate("timelineAuthoring.description")}</p>
  </div>
  <div class="flex flex-wrap gap-2">
    <Button
      variant="outline"
      onclick={() => {
        useExample = !useExample;
        recording = undefined;
        failure = "";
      }}>{translate(useExample ? "timelineAuthoring.current" : "timelineAuthoring.example")}</Button
    >
    <p class="self-center text-sm text-muted-foreground">
      {translate(
        replay === undefined ? "timelineAuthoring.planMode" : "timelineAuthoring.replayMode",
      )}
    </p>
  </div>
  {#if plan === undefined}
    <p role="status" class="text-sm text-muted-foreground">
      {translate("timelineAuthoring.empty")}
    </p>
  {:else}
    <div class="grid gap-3 sm:grid-cols-2">
      <label class="space-y-1 text-sm"
        >{translate("timelineAuthoring.filter")}<Input bind:value={filter} /></label
      >
      <label class="space-y-1 text-sm"
        >{translate("timelineAuthoring.recording")}<Input
          type="file"
          accept=".json,application/json"
          onchange={loadRecording}
        /></label
      >
    </div>
    {#if failure}<p role="alert" class="text-sm text-destructive">{failure}</p>{/if}
    {#if recording}
      <label class="block space-y-1 text-sm"
        >{translate("timelineAuthoring.cutoff")}<Input
          type="number"
          min="0"
          max={recording.end_ms}
          value={cutoff}
          onchange={(event) => {
            const value = Number(event.currentTarget.value);
            if (Number.isFinite(value) && value >= 0 && value <= (recording?.end_ms ?? 0))
              cutoff = value;
          }}
        /></label
      >
    {/if}
    <!-- svelte-ignore a11y_no_noninteractive_tabindex (Keyboard users must be able to scroll the declaration table.) -->
    <div
      class="max-h-[36rem] overflow-auto rounded-md border"
      tabindex="0"
      role="region"
      aria-label={translate("timelineAuthoring.rows")}
    >
      <table class="w-full text-left text-xs">
        <thead class="sticky top-0 bg-background"
          ><tr>
            <th class="p-2">{translate("timelineAuthoring.event")}</th><th class="p-2"
              >{translate("timelineAuthoring.time")}</th
            ><th class="p-2">{translate("timelineAuthoring.sync")}</th><th class="p-2"
              >{translate("timelineAuthoring.exit")}</th
            >
          </tr></thead
        >
        <tbody
          >{#each rows as row (row.key)}<tr class="border-t align-top">
              <td class="max-w-80 break-words p-2"
                ><p class="font-medium">{row.name}</p>
                <code class="break-all">{row.id}</code>
                {#if row.owner}<p class="break-all text-muted-foreground">{row.owner}</p>{/if}
                <p class="text-muted-foreground">
                  {row.authored?.path} · {translate("timelineAuthoring.line", {
                    line: row.authored?.line,
                  })}
                </p>
              </td>
              <td class="whitespace-nowrap p-2"
                ><p>{translate("timelineAuthoring.relative")} {row.authored?.relativeMs} ms</p>
                <p>{translate("timelineAuthoring.expanded")} {row.atMs} ms</p>
                <p>{translate("timelineAuthoring.duration")} {row.durationMs} ms</p></td
              >
              <td class="p-2"
                >{#each row.syncs as sync}<p class="whitespace-nowrap">
                    [{sync.startMs}, {sync.endMs}) ms · {sync.kind}
                  </p>
                  <code class="break-all">{JSON.stringify(sync.fields)}</code>{/each}</td
              >
              <td class="p-2"
                >{#each row.exits as exit}<p>{exit.target} · {exit.atMs} ms</p>{/each}</td
              >
            </tr>{/each}</tbody
        >
      </table>
      {#if rows.length === 0}<p role="status" class="p-3 text-sm">
          {translate("timelineAuthoring.noRows")}
        </p>{/if}
    </div>
    {#if replay}
      <p class="text-sm">
        {translate("timelineAuthoring.phase")}
        {replay.frame.phaseId ?? "—"} · {cutoff} ms
      </p>
      <p class="text-xs text-muted-foreground">{translate("timelineAuthoring.traceHelp")}</p>
      <!-- svelte-ignore a11y_no_noninteractive_tabindex (Keyboard users must be able to scroll the observation evidence.) -->
      <div
        class="max-h-80 overflow-auto rounded-md border p-2 text-xs"
        tabindex="0"
        role="region"
        aria-label={translate("timelineAuthoring.trace")}
      >
        {#each replay.trace.filter((row) => row.operations.length > 0 || row.diagnostics.length > 0) as row}
          <p>
            {row.atMs} ms · #{row.sourceEventIndex ?? "—"} · {row.kind}
            {JSON.stringify(row.fields)} · {row.phase}
            {#if row.changedPhase}
              · {translate("timelineAuthoring.changedPhase")}{/if}
            {#if row.corrected}
              · {translate("timelineAuthoring.corrected")}{/if}
            · {translate("timelineAuthoring.cancelled")}
            {row.cancelled.length}
            {#if row.diagnostics.length > 0}<code>{JSON.stringify(row.diagnostics)}</code>{/if}
            {#each row.operations as operation}
              <code class="block"
                >{operation.atMs} ms · {operation.kind} · {operation.id}{operation.kind === "sync"
                  ? ` · ${operation.previousOriginMs} → ${operation.originMs}`
                  : ""}</code
              >
            {/each}
          </p>
        {/each}
        {#each replay.finalOperations as operation}
          <p><code>{operation.atMs} ms · {operation.kind} · {operation.id}</code></p>
        {/each}
      </div>
    {/if}
  {/if}
</section>
