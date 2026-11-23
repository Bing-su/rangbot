<script lang="ts">
  import { diagram } from "$src/content/instructions";
  import { world } from "$src/engine/world/world";
  import Activity from "@lucide/svelte/icons/activity";
  import Info from "@lucide/svelte/icons/info";
  import Settings from "@lucide/svelte/icons/settings";
  import Swords from "@lucide/svelte/icons/swords";
  import type { i18n as I18n } from "i18next";
  import { onMount } from "svelte";

  import logo from "./assets/rangbot.svg";
  import { diagnostics } from "./diagnostics";
  import { hostClient } from "./host/host-client";
  import { diagnosticController } from "./lib/diagnostics/diagnostic-controller.svelte";
  import InfoPanel from "./lib/diagnostics/info-panel.svelte";
  import { createLiveConnection } from "./lib/live/live-connection.svelte";
  import type { RecordInput, RoutedFrame } from "./lib/live/live-connection.svelte";
  import { liveOutput } from "./lib/live/live-output.svelte";
  import LiveSurfaces from "./lib/overlay/live-surfaces.svelte";
  import type { OverlayFrame } from "./lib/overlay/overlay-frame";
  import { overlayModel } from "./lib/overlay/overlay-model";
  import SettingSelect from "./lib/settings/setting-select.svelte";
  import { settingsController } from "./lib/settings/settings-controller.svelte";
  import type { SampleStatus } from "./lib/settings/settings-controller.svelte";
  import SettingsPanel from "./lib/settings/settings-panel.svelte";
  import {
    Tabs,
    TabsContent,
    List as TabsList,
    TabsTrigger,
  } from "./lib/shadcn/components/ui/tabs";
  import TimelineList from "./lib/timeline/timeline-list.svelte";
  import { actDiagnostics } from "./settings/act-diagnostics";
  import type { Run } from "./settings/act-diagnostics";
  import { sound } from "./sound";
  import { speech } from "./speech";

  type PreviewKind = "overlay" | "speech" | "sound";
  type PreviewReport = (status: Run["results"][number]["status"], code: string) => void;

  let primaryTab = $state("settings");

  let diagnosticEntries: ReturnType<typeof diagnostics.append> = $state([]),
    trainingFrame: OverlayFrame | undefined = $state();

  const logDiagnostic = (kind: ReturnType<typeof diagnostics.append>[number]["kind"]) => {
    diagnosticEntries = diagnostics.append(diagnosticEntries, kind, Date.now());
  };

  const { alertDurationMs } = liveOutput,
    {
      i18n,
      liveI18n,
      liveEncounter,
      liveDescriptionKey = "live.noContent",
      liveContentId = "primary",
      liveZoneIds,
      liveAlternatives = [],
    }: {
      i18n: I18n;
      liveI18n: I18n;
      liveEncounter?: unknown;
      liveDescriptionKey?: string | undefined;
      liveContentId?: string | undefined;
      liveZoneIds?: readonly string[] | undefined;
      liveAlternatives?: {
        id: string;
        encounter: unknown;
        i18n: I18n;
        descriptionKey: string;
        zoneIds?: readonly string[];
      }[];
    } = $props(),
    primaryLiveContent = $derived({
      descriptionKey: liveDescriptionKey,
      encounter: liveEncounter,
      i18n: liveI18n,
      id: liveContentId,
      zoneIds: liveZoneIds,
    }),
    liveContents = $derived(
      liveEncounter === undefined ? liveAlternatives : [primaryLiveContent, ...liveAlternatives],
    ),
    connection = createLiveConnection(),
    preferences = settingsController.create({
      diagnostic: (kind) => logDiagnostic(kind),
      languages: () => ({ uiLanguage: i18n.language, contentLanguage: liveI18n.language }),
      hasHost: () => connection.counts !== undefined,
      hasInput: () => connection.state !== undefined,
      setContext: connection.setContext,
    }),
    trainingActive = $derived(
      primaryTab === "settings" && preferences.state.settingsTab === "overlay",
    ),
    demoFrame = $derived(trainingActive ? trainingFrame : undefined),
    liveState = $derived(connection.state),
    liveFailed = $derived(connection.failed),
    observed = $derived(connection.observed),
    activeLiveContent = $derived(
      liveContents.find((entry) => entry.id === liveState?.selectedId) ?? primaryLiveContent,
    ),
    contentFor = (id: string | undefined) =>
      liveContents.find((entry) => entry.id === id) ?? activeLiveContent,
    activeUiLanguage = $derived(preferences.state.uiLanguage ?? i18n.language),
    activeContentLanguage = $derived(preferences.state.contentLanguage ?? liveI18n.language),
    uiTranslate = $derived(i18n.getFixedT(activeUiLanguage)),
    timeNumbers = $derived(new Intl.NumberFormat(activeUiLanguage)),
    output = liveOutput.create({
      preferences,
      contentFor,
      contentLanguage: () => activeContentLanguage,
      demoFrame: () => demoFrame,
      diagnostic: logDiagnostic,
    }),
    setupConnectionLost = $derived(
      liveFailed || (observed.disconnected && observed.lostSource === observed.inputSource),
    ),
    diagnosticFrame = (): OverlayFrame => ({
      surfaceOpacity: preferences.state.opacitySettings,
      surfaceSizes: preferences.state.surfaceSizes,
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
      scale: preferences.state.overlayScale,
      style: preferences.state.overlayStyle,
      title: uiTranslate("overlay.timelineLabel"),
      language: activeUiLanguage,
      timeline: Array.from({ length: 12 }, (_, index) => ({
        label: uiTranslate("overlay.timelineLabel"),
        active: index === 0,
        durationMs: 10_000,
        remaining: "",
        remainingMs: 5000 + index * 4000,
        ...(index % 2 === 0 ? { icon: "mechanic.raidwide" as const } : {}),
      })),
      timelineDensity: preferences.state.timelineDensity,
    }),
    settingsPreviewFrame = (): OverlayFrame => {
      const frame = diagnosticFrame();
      return {
        ...frame,
        timeline: preferences.state.overlayTimeline ? frame.timeline : [],
        timelineVisible: preferences.state.overlayTimeline,
        alerts: preferences.state.overlayAlerts ? frame.alerts : [],
      };
    },
    runPreview = async (kind: PreviewKind, report: PreviewReport, frame?: OverlayFrame) => {
      try {
        if (kind === "overlay") {
          const { image } = await actDiagnostics.overlayImage(frame ?? diagnosticFrame());
          const probe = await hostClient.probe(image);
          if (probe.status !== "received" || probe.evidence.preview !== "Displayed") {
            const unavailable =
              probe.status === "unavailable" ||
              (probe.status === "received" && probe.evidence.preview === "Unavailable");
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
            onStatus: output.recordSpeechStatus,
          });
        } else if (kind === "sound" && sound.canPreview()) {
          report("manual", "SOUND_REQUESTED");
          await sound.play("powerUp", () => report("failed", "SOUND_ERROR"));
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
    openConnectionDiagnostics = () => {
      diagnosticModel.state.tab = "test";
      primaryTab = "diagnostics";
    },
    previewSetting = async (kind: PreviewKind) => {
      if (kind === "overlay") {
        preferences.state.surfacePreviewTarget = preferences.state.selectedSurface;
        preferences.state.overlaySample = "idle";
        if (hostClient.previewSurface(preferences.state.selectedSurface)) {
          preferences.state.surfacePreviewUntil = performance.now() + 4000;
        } else {
          preferences.state.overlaySample = "unavailable";
        }
        return;
      }
      preferences.state.settingsPreviewBusy = true;
      try {
        await runPreview(kind, (status) => {
          let sample: SampleStatus = "failed";
          if (status === "manual") {
            sample = "requested";
          } else if (status === "unavailable") {
            sample = "unavailable";
          }
          if (kind === "speech") {
            preferences.state.speechSample = sample;
          } else {
            preferences.state.soundSample = sample;
          }
        });
      } finally {
        preferences.state.settingsPreviewBusy = false;
      }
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
          contentFor: (id) => contentFor(id).i18n,
        },
        {
          overlayAlerts: preferences.state.overlayAlerts,
          overlayTimeline: preferences.state.overlayTimeline,
          alertDurationMs,
          scale: preferences.state.overlayScale,
          style: preferences.state.overlayStyle,
          timelineDensity: preferences.state.timelineDensity,
          surfaceSizes: preferences.state.surfaceSizes,
          surfaceOpacity: preferences.state.opacitySettings,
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
    const stopOverlay = hostClient.listenOverlay((ok) => {
        if (ok) {
          preferences.state.overlayFailed = false;
        } else {
          preferences.failOverlay();
        }
      }),
      stopPosition = hostClient.listenPosition((status) =>
        preferences.receivePosition("timeline", status),
      ),
      stopPositionRestore = hostClient.listenPositionRestore((ok) => {
        preferences.state.positionRestoreFailed.timeline = !ok;
        preferences.state.setupPositionConfirmed =
          ok &&
          preferences.state.settingsWritable &&
          !preferences.state.settingsFailed &&
          preferences.state.surfacePositions.timeline !== undefined;
        if (!ok) {
          logDiagnostic("overlayError");
        }
      }),
      stopAlertsPosition = hostClient.listenPosition(
        (status) => preferences.receivePosition("alerts", status),
        "alerts",
      ),
      stopAlertsRestore = hostClient.listenPositionRestore((ok) => {
        preferences.state.positionRestoreFailed.alerts = !ok;
        if (!ok) {
          logDiagnostic("overlayError");
        }
      }, "alerts"),
      stopPreview = hostClient.listenSurfacePreview((surface, ok) => {
        if (surface === preferences.state.surfacePreviewTarget) {
          preferences.state.overlaySample = ok ? "requested" : "unavailable";
          if (!ok) {
            preferences.state.surfacePreviewUntil = 0;
          }
        }
      }),
      stopScale = hostClient.listenScale((ok) => {
        preferences.state.overlayScaleFailed = !ok;
        if (!ok) {
          logDiagnostic("overlayError");
        }
      }),
      stopConnection = connection.start({
        contentLanguage: () => activeContentLanguage,
        encounters: liveContents.map(({ id, encounter, zoneIds }) => ({
          id,
          encounter,
          zoneIds,
        })),
        context: () => ({
          logLanguage: preferences.state.logLanguage,
          options: preferences.state.triggerOptions,
        }),
        diagnostic: (kind) => logDiagnostic(kind),
        connected: () => connectLiveOutput(),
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
      stopPosition();
      stopPositionRestore();
      stopAlertsPosition();
      stopAlertsRestore();
      stopPreview();
      stopScale();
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
      <p>{uiTranslate(activeLiveContent.descriptionKey)}</p>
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
    {#if liveFailed}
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
      <p role="status">{uiTranslate("connection.waitingForAct")}</p>
    {/if}
  </section>
{/snippet}

<!-- Keep long panels, such as diagnostics, from pushing navigation below the viewport. -->
<main class="flex h-svh flex-col overflow-hidden p-3 sm:p-4">
  <LiveSurfaces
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
  {#if preferences.state.settingsFailed || preferences.state.setupStorageFailed}<p role="status">
      {uiTranslate("settings.failed")}
    </p>{/if}
  {#if preferences.state.overlayFailed}<p role="status">
      {uiTranslate("overlay.updateFailed")}
    </p>{/if}
  <Tabs
    bind:value={primaryTab}
    orientation="vertical"
    class="min-h-0 flex-1 gap-3 sm:gap-6"
    onValueChange={diagnosticModel.showPluginInfo}
  >
    <aside class="flex w-24 shrink-0 flex-col overflow-y-auto border-r pr-2 sm:w-36 sm:pr-3">
      <h1 class="mb-6 px-2"><img src={logo} alt="Rangbot" class="size-10" /></h1>
      <TabsList
        aria-label={uiTranslate("navigation.label")}
        class="w-full flex-1 items-stretch justify-start gap-1 bg-transparent p-0 data-vertical:h-auto"
      >
        <TabsTrigger value="common" class="nav-item">
          <Settings aria-hidden="true" />{uiTranslate("navigation.common")}
        </TabsTrigger>
        <TabsTrigger value="settings" class="nav-item"
          ><Swords aria-hidden="true" />{uiTranslate("navigation.encounter")}</TabsTrigger
        >
        <TabsTrigger value="diagnostics" class="nav-item mt-auto"
          ><Activity aria-hidden="true" />{uiTranslate("navigation.diagnostics")}</TabsTrigger
        >
        <TabsTrigger value="info" class="nav-item"
          ><Info aria-hidden="true" />{uiTranslate("navigation.info")}</TabsTrigger
        >
      </TabsList>
      <div class="mt-3 border-t pt-3 text-xs text-muted-foreground">
        <p role="status">
          {uiTranslate(
            setupConnectionLost
              ? "connection.lost"
              : liveState
                ? "connection.ready"
                : "connection.waiting",
          )}
        </p>
      </div>
    </aside>
    <TabsContent value="common" class="min-h-0 min-w-0 flex-1 overflow-y-auto space-y-4">
      <h2 class="flex items-center gap-2 font-semibold">
        <Settings class="size-4" aria-hidden="true" />{uiTranslate("navigation.common")}
      </h2>
      <SettingSelect
        id={"ui-language"}
        label={uiTranslate("language.interface")}
        value={activeUiLanguage}
        options={[
          { value: "en", label: "English", lang: "en" },
          { value: "ko", label: "한국어", lang: "ko" },
        ]}
        change={(value) => {
          if (value === "en" || value === "ko") {
            preferences.state.uiLanguage = value;
            preferences.saveSettings();
          }
        }}
      />
    </TabsContent>
    <SettingsPanel
      {preferences}
      {output}
      {connection}
      {uiTranslate}
      {activeUiLanguage}
      {activeContentLanguage}
      {openConnectionDiagnostics}
      {previewSetting}
      {settingsPreviewFrame}
      currentEncounterId={liveState?.selectedId}
      {trainingActive}
      onFrame={(frame) => (trainingFrame = frame)}
    />
    {#if primaryTab === "diagnostics"}
      <!-- Load diagnostic controls on demand; live input and all encounters are already prepared. -->
      {#await import("./lib/diagnostics/diagnostics-panel.svelte")}
        <TabsContent value="diagnostics"
          ><p role="status">{uiTranslate("diagnostics.result.pending")}</p></TabsContent
        >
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
        />
      {:catch}
        <TabsContent value="diagnostics"
          ><p role="alert">{uiTranslate("diagnosticLog.error")}</p></TabsContent
        >
      {/await}
    {/if}
    <InfoPanel {diagnosticModel} {uiTranslate} {openConnectionDiagnostics} />
  </Tabs>
</main>
