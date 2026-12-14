<script lang="ts">
  import type { diagnostics } from "$src/diagnostics";
  import type { CompiledTimeline } from "$src/engine/timeline/timeline-document";
  import type { createLiveConnection } from "$src/lib/live/live-connection.svelte";
  import type { liveOutput } from "$src/lib/live/live-output.svelte";
  import type { OverlayAppearance } from "$src/lib/overlay/overlay-model";
  import {
    Tabs,
    TabsContent,
    List as TabsList,
    TabsTrigger,
  } from "$src/lib/shadcn/components/ui/tabs";
  import Activity from "@lucide/svelte/icons/activity";
  import ClipboardList from "@lucide/svelte/icons/clipboard-list";
  import FileText from "@lucide/svelte/icons/file-text";
  import type { i18n as I18n } from "i18next";
  import type { Snippet } from "svelte";

  import FullTest from "./diagnostic-checks.svelte";
  import type { diagnosticController } from "./diagnostic-controller.svelte";
  import LiveDiagnostics from "./diagnostic-log.svelte";
  import PacketCapturePanel from "./packet-capture-panel.svelte";
  import ReplayRecordingPanel from "./replay-recording-panel.svelte";
  import TimelineAuthoringPanel from "./timeline-authoring-panel.svelte";
  let {
    diagnosticModel,
    connection,
    output,
    uiTranslate,
    activeUiLanguage,
    diagnosticEntries,
    openConnectionDiagnostics,
    live,
    timelineSource,
    overlayAppearance,
  }: {
    diagnosticModel: ReturnType<typeof diagnosticController.create>;
    connection: ReturnType<typeof createLiveConnection>;
    output: ReturnType<typeof liveOutput.create>;
    uiTranslate: I18n["t"];
    activeUiLanguage: string;
    diagnosticEntries: ReturnType<typeof diagnostics.append>;
    openConnectionDiagnostics: () => void;
    live: Snippet;
    timelineSource?: string | CompiledTimeline | undefined;
    overlayAppearance: OverlayAppearance;
  } = $props();
  const hostCounts = $derived(connection.counts);
</script>

<TabsContent value="diagnostics" class="min-h-0 min-w-0 flex-1 overflow-y-auto">
  <Tabs bind:value={diagnosticModel.state.tab}>
    <TabsList
      aria-label={uiTranslate("navigation.diagnostics")}
      variant="line"
      class="max-w-full flex-wrap justify-start border-b data-horizontal:h-auto"
    >
      <TabsTrigger value="test"
        ><Activity aria-hidden="true" />{uiTranslate("navigation.fullTest")}</TabsTrigger
      >
      <TabsTrigger value="log"
        ><FileText aria-hidden="true" />{uiTranslate("navigation.log")}</TabsTrigger
      >
      <TabsTrigger value="capture"
        ><ClipboardList aria-hidden="true" />{uiTranslate("packetCapture.title")}</TabsTrigger
      >
      <TabsTrigger value="timeline">{uiTranslate("timelineAuthoring.title")}</TabsTrigger>
      <TabsTrigger value="replay">{uiTranslate("replay.recording.title")}</TabsTrigger>
    </TabsList>
    <TabsContent value="test" class="space-y-4 pt-2">
      <section
        class="space-y-1 rounded-md bg-muted p-3 text-sm"
        aria-label={uiTranslate("diagnostics.check.input")}
      >
        {#if connection.failed}
          <p class="font-medium">{uiTranslate("diagnostics.next.connection")}</p>
        {:else if !hostCounts}
          <p class="font-medium">{uiTranslate("connection.waitingForAct")}</p>
        {:else if connection.observed.inputSequence === undefined}
          <p class="font-medium">{uiTranslate("setup.waitingInput")}</p>
          <p>{uiTranslate("diagnostics.next.input")}</p>
        {/if}
        {#if hostCounts}
          <p class="text-xs text-muted-foreground">
            {uiTranslate("diagnostics.inputStatus.counts", hostCounts)}
          </p>
          {#if hostCounts.captureCounts}<p>
              {uiTranslate("diagnostics.inputStatus.shapes", hostCounts.captureCounts)}
            </p>{/if}
          {#if hostCounts.packetProfile}<p>
              {uiTranslate(`packetCapture.profile.${hostCounts.packetProfile}`)}
            </p>{/if}
        {/if}
      </section>
      <FullTest
        runs={diagnosticModel.state.runs}
        running={diagnosticModel.state.running}
        execute={diagnosticModel.executeDiagnostic}
        showLog={diagnosticModel.showDiagnosticLog}
        showPackets={() => (diagnosticModel.state.tab = "capture")}
        preview={diagnosticModel.previewDiagnostic}
        confirm={(runId, result) =>
          diagnosticModel.recordDiagnosticAction(runId, {
            ...result,
            actual: { ...result.actual, userConfirmed: true },
            code: "USER_CONFIRMED",
            status: "passed",
          })}
        translate={uiTranslate}
      />
      {@render live()}
    </TabsContent>
    <TabsContent value="log" class="space-y-4 pt-2">
      <LiveDiagnostics
        bind:recordExecution={diagnosticModel.state.recordExecution}
        {activeUiLanguage}
        {diagnosticEntries}
        hostLogEntries={diagnosticModel.state.hostLogEntries}
        recentAlerts={output.state.recentAlerts}
        {uiTranslate}
        runs={diagnosticModel.state.runs}
        filter={diagnosticModel.state.logFilter}
        clearFilter={() => (diagnosticModel.state.logFilter = undefined)}
      />
    </TabsContent>
    <TabsContent value="capture" class="pt-2">
      <PacketCapturePanel
        translate={uiTranslate}
        language={activeUiLanguage}
        showDiagnostics={openConnectionDiagnostics}
      />
    </TabsContent>
    <TabsContent value="replay" class="pt-2">
      {#if diagnosticModel.state.tab === "replay"}<ReplayRecordingPanel
          {connection}
          translate={uiTranslate}
          language={activeUiLanguage}
          appearance={overlayAppearance}
        />{/if}
    </TabsContent>
    <TabsContent value="timeline" class="min-w-0 pt-2"
      ><TimelineAuthoringPanel source={timelineSource} translate={uiTranslate} /></TabsContent
    >
  </Tabs>
</TabsContent>
