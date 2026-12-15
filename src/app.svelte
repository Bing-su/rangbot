<script lang="ts">
  import { diagram } from "$src/content/instructions";
  import { world } from "$src/engine/world/world";
  import Activity from "@lucide/svelte/icons/activity";
  import Settings from "@lucide/svelte/icons/settings";
  import Swords from "@lucide/svelte/icons/swords";
  import type { i18n as I18n } from "i18next";
  import { onMount, tick } from "svelte";

  import { diagnostics } from "./diagnostics";
  import type { Run } from "./lib/diagnostics/act-diagnostics";
  import { diagnosticController } from "./lib/diagnostics/diagnostic-controller.svelte";
  import EncounterPanel from "./lib/encounters/encounter-panel.svelte";
  import OverlaySettings from "./lib/encounters/overlay-settings.svelte";
  import { createLiveConnection } from "./lib/live/live-connection.svelte";
  import type { RecordInput, RoutedFrame } from "./lib/live/live-connection.svelte";
  import { liveOutput } from "./lib/live/live-output.svelte";
  import LiveSurfaces from "./lib/overlay/live-surfaces.svelte";
  import type { OverlayFrame } from "./lib/overlay/overlay-frame";
  import { overlayModel } from "./lib/overlay/overlay-model";
  import AppSettings from "./lib/settings/app-settings.svelte";
  import { settingsController } from "./lib/settings/settings-controller.svelte";
  import AppShell from "./lib/shell/app-shell.svelte";
  import TimelineList from "./lib/timeline/timeline-list.svelte";
  import { sound } from "./sound";
  import { speech } from "./speech";

  type PreviewKind = "overlay" | "speech" | "sound";
  type PreviewReport = (status: Run["results"][number]["status"], code: string) => void;

  let diagnosticsStart: HTMLDivElement | undefined = $state();
  let primaryTab = $state("encounter");
  let encounterTab = $state("overlay");

  let diagnosticEntries: ReturnType<typeof diagnostics.append> = $state([]),
    trainingFrame: OverlayFrame | undefined = $state(),
    liveSurfaces: ReturnType<typeof LiveSurfaces> | undefined = $state();

  const logDiagnostic = (
    kind: ReturnType<typeof diagnostics.append>[number]["kind"],
    detail?: string,
  ) => {
    diagnosticEntries = diagnostics.append(diagnosticEntries, kind, Date.now(), detail);
  };

  const { alertDurationMs } = liveOutput,
    {
      i18n,
      liveContents,
    }: {
      i18n: I18n;
      liveContents: readonly {
        id: string;
        encounter: unknown;
        getI18n: () => I18n;
        zoneIds?: readonly string[];
      }[];
    } = $props(),
    connection = createLiveConnection(),
    preferences = settingsController.create({
      diagnostic: logDiagnostic,
      detectedLogLanguage: () => connection.detectedLogLanguage,
      hasHost: () => connection.canControlOverlays,
      hasInput: () => connection.state !== undefined,
      setContext: connection.setContext,
    }),
    viewingOverlaySettings = $derived(primaryTab === "encounter" && encounterTab === "overlay"),
    demoFrame = $derived(viewingOverlaySettings ? trainingFrame : undefined),
    liveState = $derived(connection.state),
    observed = $derived(connection.observed),
    activeLiveContent = $derived(
      liveContents.find((entry) => entry.id === liveState?.selectedId) ?? liveContents[0],
    ),
    contentFor = (id: string | undefined) =>
      liveContents.find((entry) => entry.id === id)?.getI18n() ??
      activeLiveContent?.getI18n() ??
      i18n,
    activeUiLanguage = $derived(
      preferences.state.uiLanguage === "system" ? i18n.language : preferences.state.uiLanguage,
    ),
    activeContentLanguage = $derived(
      preferences.state.contentLanguage === "followUi"
        ? activeUiLanguage
        : preferences.state.contentLanguage,
    ),
    uiTranslate = $derived(i18n.getFixedT(activeUiLanguage)),
    statusLabel = $derived(uiTranslate(`connection.${connection.status}`)),
    timeNumbers = $derived(new Intl.NumberFormat(activeUiLanguage)),
    output = liveOutput.create({
      preferences,
      contentFor,
      contentLanguage: () => activeContentLanguage,
      demoFrame: () => demoFrame,
      diagnostic: logDiagnostic,
    }),
    diagnosticFrame = (): OverlayFrame => ({
      ...preferences.appearance,
      alerts: [
        {
          instruction: undefined,
          severity: "info",
          icon: "status.info",
          text: uiTranslate("overlay.alerts"),
        },
        {
          instruction: undefined,
          severity: "alert",
          icon: "mechanic.stack",
          text: uiTranslate("overlay.alerts"),
        },
        {
          instruction: diagram.grid3x3({ column: 1, row: 1, north: "top" }),
          severity: "alarm",
          icon: "status.warning",
          text: uiTranslate("overlay.alerts"),
        },
      ],
      title: uiTranslate("overlay.timelineLabel"),
      language: activeUiLanguage,
      timeline: Array.from({ length: 12 }, (_, index) => {
        const row = {
          label: uiTranslate("overlay.timelineLabel"),
          active: index === 0,
          durationMs: 10_000,
          remaining: "",
          remainingMs: 5000 + index * 4000,
        };
        return index % 2 === 0 ? { ...row, icon: "mechanic.raidwide" as const } : row;
      }),
    }),
    settingsPreviewFrame = (): OverlayFrame => {
      const frame = diagnosticFrame();
      const { overlayTimeline, overlayAlerts } = preferences.visibility;
      return {
        ...frame,
        timeline: overlayTimeline ? frame.timeline : [],
        timelineVisible: overlayTimeline,
        alerts: overlayAlerts ? frame.alerts : [],
      };
    },
    runPreview = async (kind: PreviewKind, report: PreviewReport) => {
      try {
        if (kind === "overlay") {
          const result = await liveSurfaces?.previewDiagnostic();
          if (result !== "displayed") {
            const unavailable = result === undefined || result === "unavailable";
            report(
              unavailable ? "unavailable" : "failed",
              unavailable ? "OVERLAY_PREVIEW_UNAVAILABLE" : "OVERLAY_PREVIEW_FAILED",
            );
            return;
          }
          report("manual", "NATIVE_PREVIEW_SHOWN");
        } else if (kind === "speech" && speech.canPreview()) {
          report("manual", "SPEECH_REQUESTED");
          speech.speak(uiTranslate("overlay.alerts"), activeUiLanguage, {
            onError: () => report("failed", "SPEECH_ERROR"),
            owner: undefined,
          });
        } else if (kind === "sound" && sound.canPreview()) {
          report("manual", "SOUND_REQUESTED");
          await sound.play("info", () => report("failed", "SOUND_ERROR"));
        } else {
          report("unavailable", "AUDIO_PREVIEW_UNAVAILABLE");
        }
      } catch {
        report("failed", "PREVIEW_ERROR");
      }
    },
    diagnosticModel = diagnosticController.create({
      preferences,
      observations: () => observed,
      frame: diagnosticFrame,
      preview: runPreview,
    }),
    selectPage = (page: string) => {
      if (page !== primaryTab && viewingOverlaySettings) {
        preferences.leaveOverlay();
      }
      primaryTab = page;
    },
    openConnectionDiagnostics = async () => {
      diagnosticModel.state.tab = "test";
      selectPage("diagnostics");
      await tick();
      diagnosticsStart?.focus({ preventScroll: true });
      diagnosticsStart?.scrollIntoView({ block: "start" });
    },
    presentTraining = (frame: OverlayFrame | undefined) => {
      if (frame && !trainingFrame) {
        preferences.stopSurfacePreview();
      }
      trainingFrame = frame;
    },
    livePresentation = $derived(
      overlayModel.create(
        liveState,
        output.state.alerts,
        {
          uiLanguage: activeUiLanguage,
          contentLanguage: activeContentLanguage,
          translate: uiTranslate,
          numbers: timeNumbers,
          contentFor,
        },
        {
          ...preferences.appearance,
          ...preferences.visibility,
          alertDurationMs,
        },
      ),
    ),
    checkpoint = $derived(
      liveState?.session.sequence === undefined
        ? undefined
        : {
            sourceId: liveState.sourceId,
            sequence: liveState.session.sequence,
            elapsedMs: liveState.session.elapsedMs,
            revision: connection.revision,
          },
    );

  const connectLiveOutput = (): void => {
    output.state.alerts = [];
    output.cancelLiveAudio();
    preferences.restoreOverlays();
  };

  const observeTransition = (next: RoutedFrame, event: RecordInput): void => {
    diagnosticEntries = diagnostics.appendExecution(
      diagnosticEntries,
      next.state.session,
      Date.now(),
      diagnosticModel.state.recordExecution,
    );
    const timelineDiagnostics = next.state.timelineDiagnostics;
    // Log this receipt once before a following observation can clear its transient issues.
    if (
      world
        .queries(next.state.session.world, event.elapsedMs)
        .jobDiagnostics()
        .some((issue) => issue.sequence === event.sequence)
    ) {
      logDiagnostic("inputError");
    }
    if (next.state.session.cleared) {
      output.state.alerts = [];
      output.cancelLiveAudio();
    } else if (next.state.clearedContentIds.length > 0) {
      output.clearContentAlerts(next.state.clearedContentIds);
    }
    if (next.outcome === "discontinuity" || event.kind === "sourceLost") {
      logDiagnostic("inputLost");
    }
    if (timelineDiagnostics.some((item) => item.kind === "unresolved")) {
      logDiagnostic("timelineUnresolved");
    }
    if (timelineDiagnostics.some((item) => item.kind === "skipped")) {
      logDiagnostic("timelineSkipped");
    }
    if (
      timelineDiagnostics.some(
        (item) => item.kind === "violation" || (item.kind === "ambiguous" && item.id !== "sync"),
      )
    ) {
      logDiagnostic("timelineError");
    }
  };

  onMount(() => {
    preferences.load();
    const stopHostLog = diagnosticModel.start();
    const stopOverlay = preferences.listenOverlays();
    const stopConnection = connection.start({
      contentLanguage: () => activeContentLanguage,
      encounters: () =>
        liveContents.map((entry) => ({
          id: entry.id,
          get encounter() {
            return entry.encounter;
          },
          zoneIds: entry.zoneIds,
        })),
      context: preferences.context,
      diagnostic: logDiagnostic,
      connected: connectLiveOutput,
      cleared: () => {
        output.state.alerts = [];
        output.cancelLiveAudio();
      },
      frame: (next, event) => {
        observeTransition(next, event);
        output.presentLiveAlerts(next, event.elapsedMs);
      },
    });
    // Clean up every subscription and output when the tab is destroyed.
    return () => {
      stopConnection();
      stopHostLog();
      stopOverlay();
      speech.cancel();
      sound.cancel();
    };
  });

  $effect(() => {
    document.documentElement.lang = activeUiLanguage;
  });
</script>

{#snippet liveStatus()}
  <section class="space-y-2" aria-labelledby="live-title">
    <h2 id="live-title" class="text-sm font-semibold">{uiTranslate("live.alerts")}</h2>
    {#if liveState === undefined || liveState.session.zoneId === undefined || liveState.selectedId !== undefined}
      <p>{uiTranslate(activeLiveContent === undefined ? "live.noContent" : "live.description")}</p>
    {/if}
    {#if liveState}
      <p>
        {uiTranslate("live.localRole", {
          role: uiTranslate(`live.role.${liveState.session.role ?? "unknown"}`),
        })}
      </p>
    {/if}
    {#if livePresentation.timeline.length > 0}
      <TimelineList entries={livePresentation.timeline} label={uiTranslate("live.timeline")} />
    {/if}
    {#if connection.status === "lost"}
      <p role="status">{uiTranslate("live.failed")}</p>
    {:else if output.state.alerts.length > 0}
      <div role="status">
        {#each livePresentation.alerts as { alert, translation }}
          {#if alert.severity}
            <span class="sr-only">{uiTranslate(`live.severity.${alert.severity}`)}</span>
          {/if}
          {#if translation.kind === "translated"}
            <p lang={translation.language}>{translation.text}</p>
          {:else}
            <p>{uiTranslate("live.missingTranslation", { key: alert.messageKey })}</p>
          {/if}
        {/each}
      </div>
    {:else if liveState && liveState.session.zoneId === undefined}
      <p role="status">{uiTranslate("live.zoneWaiting")}</p>
    {:else if liveState && liveContents.length > 0 && liveState.selectedId === undefined}
      <p role="status">{uiTranslate("live.wrongZone")}</p>
    {:else if liveState}
      <p role="status">{uiTranslate("live.ready")}</p>
    {:else}
      <p role="status">{statusLabel}</p>
    {/if}
  </section>
{/snippet}

<!-- Keep long panels, such as diagnostics, from pushing navigation below the viewport. -->
<main class="flex h-svh flex-col overflow-hidden p-3 sm:p-4">
  <LiveSurfaces
    bind:this={liveSurfaces}
    {checkpoint}
    frame={livePresentation.frame}
    {demoFrame}
    preview={diagnosticFrame()}
    previewUntil={preferences.state.surfacePreviewUntil}
    previewSurface={preferences.state.surfacePreviewTarget}
    timelinePositioning={preferences.state.surfacePositioning.timeline}
    alertsPositioning={preferences.state.surfacePositioning.alerts}
    failed={preferences.failOverlay}
  />
  {#if preferences.state.settingsFailed}<p role="status">
      {uiTranslate("settings.failed")}
    </p>{/if}
  {#if preferences.state.overlayFailed}<p role="status">
      {uiTranslate("overlay.updateFailed")}
    </p>{/if}
  <AppShell
    selected={primaryTab}
    select={selectPage}
    label={uiTranslate("navigation.label")}
    status={connection.status}
    {statusLabel}
    diagnosticsLabel={uiTranslate("navigation.diagnostics")}
    {openConnectionDiagnostics}
    features={[
      {
        id: "encounter",
        label: uiTranslate("navigation.encounter"),
        icon: Swords,
        content: encounterPage,
      },
    ]}
    management={[
      {
        id: "settings",
        label: uiTranslate("navigation.appSettings"),
        icon: Settings,
        content: settingsPage,
      },
      {
        id: "diagnostics",
        label: uiTranslate("navigation.diagnostics"),
        icon: Activity,
        content: diagnosticsPage,
      },
    ]}
  />
</main>

{#snippet encounterPage()}
  <EncounterPanel
    bind:tab={encounterTab}
    currentEncounterId={liveState?.selectedId}
    {preferences}
    {output}
    {uiTranslate}
  >
    {#snippet overlay()}
      <OverlaySettings
        {preferences}
        canControlOverlays={connection.canControlOverlays}
        {uiTranslate}
        {activeUiLanguage}
        {activeContentLanguage}
        training={demoFrame !== undefined}
        preview={settingsPreviewFrame()}
        measureTimeline={async (signal) => liveSurfaces?.measureTimeline(signal)}
        onFrame={presentTraining}
      />
    {/snippet}
  </EncounterPanel>
{/snippet}

{#snippet settingsPage()}
  <AppSettings
    {preferences}
    translate={uiTranslate}
    uiLanguage={activeUiLanguage}
    detectedLogLanguage={connection.detectedLogLanguage}
  />
{/snippet}

{#snippet diagnosticsPage()}
  <div bind:this={diagnosticsStart} tabindex="-1">
    <!-- Load diagnostic controls on demand; live input and all encounters are already prepared. -->
    {#await import("./lib/diagnostics/diagnostics-panel.svelte")}
      <p role="status">{uiTranslate("diagnostics.result.pending")}</p>
    {:then { default: DiagnosticsPanel }}
      <DiagnosticsPanel
        {diagnosticModel}
        {connection}
        {output}
        {uiTranslate}
        {activeUiLanguage}
        {diagnosticEntries}
        {openConnectionDiagnostics}
        live={liveStatus}
        timelineSource={liveState?.session.encounter.timeline}
        overlayAppearance={preferences.appearance}
        measureTimeline={(signal) =>
          liveSurfaces?.measureTimeline(signal) ?? Promise.resolve(undefined)}
      />
    {:catch}
      <p role="alert">{uiTranslate("diagnosticLog.error")}</p>
    {/await}
  </div>
{/snippet}
