<script lang="ts">
  import { registry } from "$src/content/registry";
  import { content } from "$src/engine/content";
  import { replay } from "$src/engine/replay";
  import { replayRecordingSchema } from "$src/engine/replay-recording";
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import { Input } from "$src/lib/shadcn/components/ui/input";
  import { yieldToBrowser } from "$src/lib/yield-to-browser";
  import type { TFunction } from "i18next";
  import { onDestroy } from "svelte";
  import { buildRevision } from "virtual:rangbot-build";

  type Frame = ReturnType<typeof replay.runRouted>["frames"][number];
  type Row = { time: number; text: string; speech: string };
  let { translate }: { translate: TFunction } = $props();
  let status = $state("empty");
  let processed = $state(0);
  let failures = $state(0);
  let gaps = $state(0);
  let totalRows = $state(0);
  let rows = $state<Row[]>([]);
  let recordedRevision = $state<string>();
  let version = 0;
  const stop = () => {
    version += 1;
    status = "cancelled";
  };
  const reset = () => {
    version += 1;
    status = "running";
    rows = [];
    recordedRevision = undefined;
    processed = 0;
    failures = 0;
    gaps = 0;
    totalRows = 0;
  };
  onDestroy(() => {
    version += 1;
  });

  function frameRows(
    frame: Frame,
    catalogs: Map<string, Awaited<ReturnType<typeof content.createI18n>>>,
  ) {
    const render = (
      id: string | undefined,
      key: string,
      values?: Record<string, string | number>,
    ) => {
      const catalog = catalogs.get(id ?? "");
      if (catalog === undefined) {
        throw new Error("Missing replay catalog");
      }
      const result = content.translate(catalog, key, { values });
      return result.kind === "missing"
        ? translate("replayInspection.missingTranslation")
        : result.text;
    };
    const row = (alert: Frame["state"]["session"]["alerts"][number]): Row => ({
      time: frame.state.session.elapsedMs,
      text: alert.display === false ? "" : render(alert.contentId, alert.messageKey, alert.values),
      speech:
        alert.speechKey === undefined ? "" : render(alert.contentId, alert.speechKey, alert.values),
    });
    return [
      ...frame.state.session.alerts.map(row),
      ...frame.state.session.alertChanges.map((change) =>
        change.kind === "upsert"
          ? row(change.alert)
          : {
              time: frame.state.session.elapsedMs,
              text: translate("replayInspection.withdrawn"),
              speech: "",
            },
      ),
    ];
  }

  function appendFrame(frame: Frame, catalogs: Parameters<typeof frameRows>[1]) {
    const added = frameRows(frame, catalogs);
    if (added.length > 0) {
      rows = [...rows, ...added].slice(-100);
    }
    totalRows += added.length;
    failures += frame.state.session.contentFailures.length;
    if (frame.outcome === "discontinuity") {
      gaps += 1;
    }
    processed += 1;
  }

  async function inspect(
    recording: ReturnType<typeof replayRecordingSchema.parse>,
    request: number,
  ) {
    const playback = replay.recordingFrames(registry, recording);
    // Validate registrations before spending time preparing translations.
    let next = playback.next();
    const catalogs = new Map(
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
    try {
      if (request !== version) {
        return;
      }
      while (next.done !== true) {
        appendFrame(next.value, catalogs);
        if (processed % 100 === 0) {
          // Yield between batches so file replacement and cancellation can interrupt playback.
          // eslint-disable-next-line no-await-in-loop
          await yieldToBrowser();
        }
        if (request !== version) {
          break;
        }
        next = playback.next();
      }
      if (request === version) {
        status = "complete";
      }
    } finally {
      playback.return(next.done === true ? next.value : next.value.state);
    }
  }

  async function load(event: Event) {
    const file = (event.target as HTMLInputElement).files?.[0];
    if (file === undefined) {
      return;
    }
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

<section class="mt-6 space-y-3 border-t pt-4 text-sm" aria-labelledby="replay-inspection-title">
  <h2 id="replay-inspection-title" class="font-semibold">{translate("replayInspection.title")}</h2>
  <p class="max-w-prose text-muted-foreground">{translate("replayInspection.description")}</p>
  {#if recordedRevision !== undefined && recordedRevision !== buildRevision}
    <p role="note" class="max-w-prose break-words">
      {translate("replayInspection.differentBuild", {
        recorded: recordedRevision,
        current: buildRevision,
      })}
    </p>
  {/if}
  <label class="block max-w-prose space-y-1"
    >{translate("replayInspection.file")}<Input
      type="file"
      accept=".json,application/json"
      onchange={load}
    /></label
  >
  <div class="flex flex-wrap items-center gap-2">
    <p role="status">{translate(`replayInspection.${status}`)}</p>
    <Button variant="outline" disabled={status !== "running"} onclick={stop}
      >{translate("replayInspection.cancel")}</Button
    >
  </div>
  <p>{translate("replayInspection.summary", { processed, failures, gaps, count: totalRows })}</p>
  {#if rows.length > 0}
    <p class="text-xs text-muted-foreground">{translate("replayInspection.retention")}</p>
    <table class="w-full table-fixed text-left text-xs">
      <thead
        ><tr
          ><th class="w-20 p-2">{translate("replayInspection.time")}</th><th class="p-2"
            >{translate("replayInspection.display")}</th
          ><th class="p-2">{translate("replayInspection.speech")}</th></tr
        ></thead
      >
      <tbody
        >{#each rows as row, index (index)}<tr class="border-t align-top"
            ><td class="p-2 tabular-nums">{(row.time / 1000).toFixed(3)}</td><td
              class="break-words p-2">{row.text || "—"}</td
            ><td class="break-words p-2">{row.speech || "—"}</td></tr
          >{/each}</tbody
      >
    </table>
  {/if}
</section>
