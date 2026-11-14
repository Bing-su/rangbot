<script lang="ts">
  import type { createLiveConnection } from "$src/lib/live/live-connection.svelte";
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import type { TFunction } from "i18next";
  import { onDestroy } from "svelte";

  import { prepareReplayExport } from "./replay-export";
  import ReplayInspectionPanel from "./replay-inspection-panel.svelte";

  let {
    connection,
    translate,
  }: {
    connection: ReturnType<typeof createLiveConnection>;
    translate: TFunction;
  } = $props();
  let failure = $state<"exportFailed">();
  let saving = $state(false);
  const exportLifetime = new AbortController();
  onDestroy(() => exportLifetime.abort());
  const active = $derived(["armed", "recording"].includes(connection.recording.status));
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

<section class="space-y-4 text-sm" aria-label={translate("replayRecording.title")}>
  <p class="max-w-prose text-muted-foreground">{translate("replayRecording.description")}</p>
  <div class="space-y-1">
    <p role="status">{translate(`replayRecording.${connection.recording.status}`)}</p>
    <p class="text-xs text-muted-foreground tabular-nums">
      {translate("replayRecording.size", { bytes: connection.recording.bytes })}
    </p>
  </div>
  <div class="flex flex-wrap gap-2">
    <Button disabled={active} onclick={() => connection.recordNextSession()}>
      {translate("replayRecording.arm")}
    </Button>
    <Button variant="outline" disabled={!active} onclick={() => connection.stopRecording()}>
      {translate("replayRecording.stop")}
    </Button>
  </div>
  <div class="space-y-2 border-t pt-4">
    <p id="replay-raw-warning" class="max-w-prose text-muted-foreground">
      {translate("replayRecording.privacy")}
    </p>
    <div class="flex flex-wrap gap-2">
      <Button
        variant="outline"
        disabled={saving || connection.recording.bytes === 0}
        aria-describedby="replay-raw-warning"
        onclick={save}
      >
        {translate("replayRecording.save")}
      </Button>
      <Button
        variant="ghost"
        disabled={saving || (!active && connection.recording.bytes === 0)}
        onclick={() => connection.discardRecording()}
      >
        {translate("replayRecording.discard")}
      </Button>
    </div>
    {#if saving}<p role="status">{translate("replayRecording.saving")}</p>{/if}
    {#if failure}<p role="alert" class="text-destructive">
        {translate(`replayRecording.${failure}`)}
      </p>{/if}
  </div>
</section>
<ReplayInspectionPanel {translate} />
