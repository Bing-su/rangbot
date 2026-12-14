<script lang="ts">
  import type { createLiveConnection } from "$src/lib/live/live-connection.svelte";
  import type { OverlayAppearance } from "$src/lib/overlay/overlay-model";
  import * as Accordion from "$src/lib/shadcn/components/ui/accordion";
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import Download from "@lucide/svelte/icons/download";
  import FileJson from "@lucide/svelte/icons/file-json";
  import Radio from "@lucide/svelte/icons/radio";
  import type { TFunction } from "i18next";
  import { onDestroy } from "svelte";

  import { prepareReplayExport } from "./replay-export";
  import ReplayInspectionPanel from "./replay-inspection-panel.svelte";

  let {
    connection,
    translate,
    language,
    appearance,
  }: {
    connection: ReturnType<typeof createLiveConnection>;
    translate: TFunction;
    language: string;
    appearance: OverlayAppearance;
  } = $props();
  let failure = $state<"exportFailed">();
  let saving = $state(false);
  const exportLifetime = new AbortController();
  onDestroy(() => exportLifetime.abort());
  const active = $derived(["armed", "recording"].includes(connection.recording.status));
  const numbers = $derived(new Intl.NumberFormat(language));
  const save = async () => {
    failure = undefined;
    saving = true;
    let url: string | undefined;
    try {
      const recording = connection.recordingSnapshot();
      if (recording === undefined) {
        return;
      }
      const blob = await prepareReplayExport(recording, exportLifetime.signal);
      exportLifetime.signal.throwIfAborted();
      url = URL.createObjectURL(blob);
      const link = document.createElement("a");
      link.href = url;
      link.download = "rangbot-replay-raw.json";
      link.click();
    } catch {
      failure = "exportFailed";
    } finally {
      saving = false;
      // Let the browser consume the download URL before releasing its retained bytes.
      if (url !== undefined) {
        const savedUrl = url;
        setTimeout(() => URL.revokeObjectURL(savedUrl), 1000);
      }
    }
  };
</script>

<ReplayInspectionPanel {translate} {appearance} uiLanguage={language}>
  {#snippet recorder()}
    <section class="space-y-2 border-b pb-3" aria-label={translate("replay.recording.title")}>
      <div class="flex flex-wrap gap-2">
        <Button
          variant="outline"
          class="h-auto min-h-9 max-w-full py-2 text-left whitespace-normal"
          disabled={active}
          onclick={connection.recordNextSession}
        >
          <Radio aria-hidden="true" />{translate("replay.recording.arm")}
        </Button>
        {#if active}<Button variant="outline" onclick={connection.stopRecording}>
            {translate("replay.recording.stop")}
          </Button>{/if}

        <Button
          variant="outline"
          disabled={saving || connection.recording.bytes === 0}
          aria-describedby="replay-raw-warning"
          onclick={save}
        >
          <Download aria-hidden="true" />{translate("replay.recording.save")}
        </Button>
        {#if active || connection.recording.bytes > 0}
          <Button variant="ghost" disabled={saving} onclick={connection.discardRecording}>
            {translate("replay.recording.discard")}
          </Button>
        {/if}
      </div>
      <p role="status">{translate(`replay.recording.status.${connection.recording.status}`)}</p>
      {#if connection.recording.bytes > 0}
        <p class="flex items-center gap-1.5 text-xs text-muted-foreground tabular-nums">
          <FileJson class="size-4" aria-hidden="true" />
          <span class="sr-only">{translate("replay.inspection.file")}</span>
          {numbers.format(connection.recording.bytes)} B
        </p>
      {/if}
      <p
        id="replay-raw-warning"
        class="max-w-prose text-xs text-muted-foreground"
        class:sr-only={connection.recording.bytes === 0}
      >
        {translate("replay.recording.privacy")}
      </p>
      <Accordion.Root type="single" class="max-w-prose text-muted-foreground">
        <Accordion.Item value="recording" class="border-0">
          <Accordion.Trigger class="gap-2 py-1"
            >{translate("replay.recording.details")}</Accordion.Trigger
          >
          <Accordion.Content class="space-y-2 pb-1">
            <p>{translate("replay.recording.description")}</p>
            {#if connection.recording.bytes === 0}
              <p>{translate("replay.recording.privacy")}</p>
            {/if}
          </Accordion.Content>
        </Accordion.Item>
      </Accordion.Root>
      {#if saving}<p role="status">{translate("replay.recording.saving")}</p>{/if}
      {#if failure}<p role="alert" class="text-destructive">
          {translate(`replay.recording.${failure}`)}
        </p>{/if}
    </section>
  {/snippet}
</ReplayInspectionPanel>
