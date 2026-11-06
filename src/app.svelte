<script lang="ts">
  import { CircleCheck, Info, Moon, Settings, Sun } from "@lucide/svelte";
  import type { i18n as I18n } from "i18next";
  import { onMount } from "svelte";
  import { z } from "zod";

  import { diagnostics } from "./diagnostics";
  import { alertPresentation } from "./engine/alert-presentation";
  import { chatRules } from "./engine/chat/chat-rules";
  import { content } from "./engine/content";
  import { router as encounterRouter } from "./engine/encounter-router";
  import { inputAdapter } from "./engine/input/input-adapter";
  import { hostSpike } from "./host/host-spike";
  import FullTest from "./lib/full-test.svelte";
  import LiveDiagnostics from "./lib/live-diagnostics.svelte";
  import { drawOverlay } from "./lib/overlay/draw-overlay";
  import type { OverlayFrame } from "./lib/overlay/overlay-frame";
  import OverlayPreview from "./lib/overlay/overlay-preview.svelte";
  import { overlayScale as scaleDefinition } from "./lib/overlay/overlay-scale";
  import PacketCapturePanel from "./lib/packet-capture-panel.svelte";
  import { Button } from "./lib/shadcn/components/ui/button";
  import * as Select from "./lib/shadcn/components/ui/select";
  import { Switch } from "./lib/shadcn/components/ui/switch";
  import {
    Tabs,
    TabsContent,
    List as TabsList,
    TabsTrigger,
  } from "./lib/shadcn/components/ui/tabs";
  import TimelineList from "./lib/timeline/timeline-list.svelte";
  import { actDiagnostics } from "./settings/act-diagnostics";
  import type { Check, Observations, Result, Run } from "./settings/act-diagnostics";
  import { settingsStore } from "./settings/settings-store";
  import { sound } from "./sound";
  import { speech } from "./speech";

  type PreviewKind = "overlay" | "speech" | "sound";
  type PreviewReport = (status: Run["results"][number]["status"], code: string) => void;
  const setupStepSchema = z.enum(["preview", "position", "audio", "done"]);
  type SetupStep = z.infer<typeof setupStepSchema>;
  type SampleStatus = "idle" | "requested" | "unavailable" | "failed";

  let primaryTab = $state("settings"),
    settingsTab = $state("overlay"),
    setupStep: SetupStep = $state("preview"),
    settingsPreviewBusy = $state(false),
    overlaySample = $state<SampleStatus>("idle"),
    speechSample = $state<SampleStatus>("idle"),
    soundSample = $state<SampleStatus>("idle"),
    setupPositionConfirmed = $state(false),
    setupStorageFailed = $state(false),
    setupWritable = false;
  const setupStorageKey = "rangbot.act.setup";

  let liveState: ReturnType<typeof encounterRouter.create> | undefined = $state(),
    liveAlerts: Parameters<typeof alertPresentation.apply>[0] = $state([]),
    liveFailed = $state(false),
    diagnosticEntries: ReturnType<typeof diagnostics.append> = $state([]),
    hostLogEntries: Parameters<Parameters<typeof hostSpike.listenPluginLog>[0]>[0] = $state([]),
    recentAlerts: ReturnType<typeof diagnostics.appendAlert> = $state([]),
    diagnosticTab = $state("test"),
    diagnosticRuns: Run[] = $state([]),
    diagnosticRunning = $state(false),
    diagnosticHostInfo: Run["environment"] | undefined = $state(),
    diagnosticLogFilter: { runId: string; testId: string } | undefined = $state(),
    observed: Observations = $state({
      disconnected: false,
      firstProcessed: undefined,
      inputSequence: undefined,
      inputSource: undefined,
      lostSource: undefined,
      processedThrough: undefined,
      recovered: false,
      rejectedSequence: undefined,
    }),
    overlayFailed = $state(false),
    overlayAlerts = $state(true),
    overlayScale: (typeof scaleDefinition.values)[number] = $state(scaleDefinition.defaultValue),
    overlayScaleFailed = $state(false),
    overlayStyle: "light" | "dark" = $state("light"),
    overlayTimeline = $state(true),
    timelineDensity: "comfortable" | "compact" = $state("comfortable"),
    positioning = $state(false),
    positionRestoreFailed = $state(false),
    overlayPosition: { left: number; top: number } | undefined = $state(),
    settingsFailed = $state(false),
    soundEnabled = $state(true),
    soundFailed = $state(false),
    speechEnabled = $state(true),
    speechFailed = $state(false),
    uiLanguage: "en" | "ko" | undefined = $state(),
    contentLanguage: "en" | "ko" | undefined = $state(),
    logLanguage = $state("unknown"),
    triggerOptions: Record<string, string> = $state({}),
    hostCounts:
      | {
          imported: number;
          live: number;
          packetProfile?:
            | "Active"
            | "ProfileUnavailable"
            | "Unavailable"
            | "WaitingForBuild"
            | undefined;
          shapes?:
            | { networkCast: number; networkZone: number; parsedCast: number; parsedZone: number }
            | undefined;
        }
      | undefined = $state(),
    lastInputAt = 0,
    settingsWritable = false,
    inputRevision = 0,
    lastProximityRequest: { sourceId: string; watchId: number; elapsedMs: number } | undefined =
      undefined,
    reconnectPending = false,
    lastReconnectAttempt: number | undefined = undefined,
    connectingSince: number | undefined = undefined;

  const millisecondsPerSecond = 1000,
    emptyCount = 0,
    tickIntervalMs = 250,
    alertDurationMs = 4000,
    inputTimeoutMs = 3000,
    overlayScales = scaleDefinition.values,
    {
      i18n,
      liveI18n,
      liveEncounter,
      liveDescriptionKey = "app.noLiveContent",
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
    activeLiveContent = $derived(
      liveContents.find((entry) => entry.id === liveState?.selectedId) ?? primaryLiveContent,
    ),
    contentFor = (id: string | undefined) =>
      liveContents.find((entry) => entry.id === id) ?? activeLiveContent,
    activeUiLanguage = $derived(uiLanguage ?? i18n.language),
    activeContentLanguage = $derived(contentLanguage ?? liveI18n.language),
    uiTranslate = $derived(i18n.getFixedT(activeUiLanguage)),
    timeNumbers = $derived(new Intl.NumberFormat(activeUiLanguage)),
    setupConnectionLost = $derived(
      liveFailed || (observed.disconnected && observed.lostSource === observed.inputSource),
    ),
    logDiagnostic = (kind: ReturnType<typeof diagnostics.append>[number]["kind"]) => {
      diagnosticEntries = diagnostics.append(diagnosticEntries, kind, Date.now());
    },
    diagnosticFrame = (): OverlayFrame => ({
      alerts: [
        { instruction: undefined, severity: "alert", text: uiTranslate("app.overlayAlertsLabel") },
      ],
      northLabel: uiTranslate("app.north"),
      overflowLabel: (additional) => uiTranslate("app.moreAlerts", { additional }),
      scale: overlayScale,
      style: overlayStyle,
      timeline: [
        { label: uiTranslate("app.overlayTimelineLabel"), remaining: "5", remainingMs: 5000 },
      ],
      timelineDensity,
    }),
    settingsPreviewFrame = (): OverlayFrame => {
      const frame = diagnosticFrame();
      return {
        ...frame,
        timeline: overlayTimeline ? frame.timeline : [],
        alerts: overlayAlerts ? frame.alerts : [],
      };
    },
    readDiagnosticHost = async (waitForPackets: boolean) => {
      const initial = await hostSpike.probe();
      if (
        waitForPackets &&
        initial.status === "received" &&
        initial.evidence.packetProfile === "Active" &&
        initial.evidence.packetCallbacks === 0
      ) {
        // Allow the current connection a bounded receive window without starting a capture.
        await new Promise((resolve) => setTimeout(resolve, 1500));
        return hostSpike.probe();
      }
      return initial;
    },
    executeDiagnostic = async (check?: Check) => {
      if (diagnosticRunning) {
        return;
      }
      diagnosticRunning = true;
      const runId = crypto.randomUUID();
      const startedAt = new Date().toISOString();
      const start = performance.now();
      try {
        const probe = await readDiagnosticHost(check === undefined || check === "packets").catch(
          () => ({ status: "sendFailed" as const }),
        );
        const elapsed = Math.round(performance.now() - start);
        const results = (check === undefined ? actDiagnostics.checks : [check]).flatMap((item) => {
          const collected = actDiagnostics.collect(item, probe, observed, overlayScale);
          const recordedAt = new Date().toISOString();
          return collected.map((result) => ({ result, recordedAt }));
        });
        if (check === undefined || check === "overlay") {
          results.push({
            result: await actDiagnostics.canvas(diagnosticFrame()),
            recordedAt: new Date().toISOString(),
          });
        }
        const stamped: Run["results"][number][] = [];
        for (const { result, recordedAt } of results) {
          stamped.push({
            ...result,
            recordedAt,
            durationMs: result.testId === "connection.webview" ? elapsed : result.durationMs,
            logIds: [`${runId}:${result.testId}`, ...(result.logIds ?? [])],
          });
        }
        const selection = check ?? "all";
        const run: Run = {
          environment: actDiagnostics.environment(
            probe.status === "received" ? probe.evidence : undefined,
          ),
          results: stamped,
          runId,
          schemaVersion: 1,
          selection,
          startedAt,
        };
        diagnosticRuns = [
          run,
          ...diagnosticRuns.filter((previous) => previous.selection !== selection),
        ];
        diagnosticLogFilter = undefined;
      } finally {
        diagnosticRunning = false;
      }
    },
    showDiagnosticLog = (runId: string, testId: string) => {
      diagnosticLogFilter = { runId, testId };
      diagnosticTab = "log";
    },
    showPluginInfo = async (section: string) => {
      if (section !== "info") {
        return;
      }
      const reply = await hostSpike.probe().catch(() => ({ status: "sendFailed" as const }));
      diagnosticHostInfo = actDiagnostics.environment(
        reply.status === "received" ? reply.evidence : undefined,
      );
    },
    recordDiagnosticAction = (runId: string, result: Result) => {
      const next: Run[] = [];
      for (const run of diagnosticRuns) {
        if (run.runId === runId) {
          const entry = {
            ...result,
            recordedAt: new Date().toISOString(),
            logIds: [`${runId}:${result.testId}`],
          };
          next.push({
            ...run,
            results: [...run.results.filter(({ testId }) => testId !== result.testId), entry],
          });
        } else {
          next.push(run);
        }
      }
      diagnosticRuns = next;
    },
    runPreview = async (kind: PreviewKind, report: PreviewReport, frame?: OverlayFrame) => {
      try {
        if (kind === "overlay") {
          const { image } = await actDiagnostics.overlayImage(frame ?? diagnosticFrame());
          const probe = await hostSpike.probe(image);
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
          speech.speak(uiTranslate("app.overlayAlertsLabel"), activeUiLanguage, {
            onError: () => report("failed", "SPEECH_ERROR"),
            owner: undefined,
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
    previewDiagnostic = async (runId: string, kind: PreviewKind) => {
      const start = performance.now();
      const report = (status: Run["results"][number]["status"], code: string) =>
        recordDiagnosticAction(runId, {
          code,
          durationMs: Math.round(performance.now() - start),
          mode: "live",
          status,
          testId: kind === "overlay" ? "overlay.preview" : `audio.${kind}`,
        });
      await runPreview(kind, report);
    },
    openConnectionDiagnostics = () => {
      diagnosticTab = "test";
      primaryTab = "diagnostics";
    },
    previewSetting = async (kind: PreviewKind) => {
      settingsPreviewBusy = true;
      try {
        const frame = kind === "overlay" ? settingsPreviewFrame() : undefined;
        await runPreview(
          kind,
          (status) => {
            let sample: SampleStatus = "failed";
            if (status === "manual") {
              sample = "requested";
            } else if (status === "unavailable") {
              sample = "unavailable";
            }
            if (kind === "overlay") {
              overlaySample = sample;
            } else if (kind === "speech") {
              speechSample = sample;
            } else {
              soundSample = sample;
            }
          },
          frame,
        );
      } finally {
        settingsPreviewBusy = false;
      }
    },
    requestLiveStart = () => {
      try {
        encounterRouter.create(
          liveContents.map(({ id, encounter, zoneIds }) => ({ encounter, id, zoneIds })),
          "validation",
          { logLanguage, options: triggerOptions },
        );
        return hostSpike.requestStart(
          chatRules.fromEncounters(liveContents.map((entry) => entry.encounter)),
        );
      } catch {
        return false;
      }
    },
    requestActiveProximity = (state: ReturnType<typeof inputAdapter.create>, elapsedMs: number) => {
      const watch = state.session.proximityWatch;
      if (
        watch === undefined ||
        state.session.zoneId === undefined ||
        elapsedMs - watch.startedMs < millisecondsPerSecond
      ) {
        return;
      }
      if (
        lastProximityRequest?.sourceId === state.sourceId &&
        lastProximityRequest.watchId === watch.watchId &&
        elapsedMs - lastProximityRequest.elapsedMs < millisecondsPerSecond
      ) {
        return;
      }
      lastProximityRequest = { elapsedMs, sourceId: state.sourceId, watchId: watch.watchId };
      hostSpike.requestProximity({
        sourceId: state.sourceId,
        targetName: watch.targetName,
        watchId: watch.watchId,
        zoneId: state.session.zoneId,
      });
    },
    getStorage = () => globalThis.localStorage,
    failSettings = () => {
      if (!settingsFailed) {
        logDiagnostic("settingsError");
      }
      settingsFailed = true;
    },
    loadSettings = () => {
      const result = settingsStore.load(getStorage);
      if (result.kind !== "loaded" && result.kind !== "missing") {
        failSettings();
        return;
      }
      if (result.kind === "loaded") {
        ({
          uiLanguage,
          contentLanguage,
          logLanguage,
          overlayAlerts,
          overlayScale,
          overlayStyle,
          soundEnabled,
          speechEnabled,
          overlayPosition,
          overlayTimeline,
          timelineDensity,
          triggerOptions,
        } = result.value);
      }
      settingsWritable = true;
    },
    advanceSetup = (step: SetupStep) => {
      setupStep = step;
      if (!setupWritable) {
        return;
      }
      try {
        globalThis.localStorage.setItem(setupStorageKey, step);
        setupStorageFailed = false;
      } catch {
        setupStorageFailed = true;
      }
    },
    saveSettings = () => {
      const value: {
        contentLanguage: string;
        logLanguage: string;
        overlayAlerts: boolean;
        overlayPosition?: { left: number; top: number };
        overlayScale: (typeof scaleDefinition.values)[number];
        overlayStyle: "light" | "dark";
        overlayTimeline: boolean;
        soundEnabled: boolean;
        speechEnabled: boolean;
        timelineDensity: "comfortable" | "compact";
        triggerOptions: Record<string, string>;
        uiLanguage: string;
        version: number;
      } = {
        contentLanguage: activeContentLanguage,
        logLanguage,
        overlayAlerts,
        overlayScale,
        overlayStyle,
        overlayTimeline,
        soundEnabled,
        speechEnabled,
        timelineDensity,
        triggerOptions,
        uiLanguage: activeUiLanguage,
        version: 9,
      };
      if (overlayPosition !== undefined) {
        value.overlayPosition = overlayPosition;
      }
      if (!settingsWritable || !settingsStore.save(getStorage, value)) {
        failSettings();
        return false;
      }
      settingsFailed = false;
      return true;
    },
    finishSetupPosition = () => {
      advanceSetup("audio");
      settingsTab = "audio";
    },
    selectLogLanguage = (language: "en" | "ko" | "unknown") => {
      if (language === logLanguage) {
        return;
      }
      logLanguage = language;
      saveSettings();
      if (liveState !== undefined) {
        liveState = encounterRouter.setContext(liveState, { logLanguage, options: triggerOptions });
      }
    },
    selectOverlayScale = (scale: (typeof scaleDefinition.values)[number]) => {
      overlayScale = scale;
      saveSettings();
      if (liveState !== undefined && !hostSpike.setScale(scale)) {
        overlayScaleFailed = true;
        logDiagnostic("overlayError");
      }
    },
    failOverlay = () => {
      if (!overlayFailed) {
        logDiagnostic("overlayError");
      }
      overlayFailed = true;
    },
    failSpeech = () => {
      if (!speechFailed) {
        logDiagnostic("speechError");
      }
      speechFailed = true;
    },
    failSound = () => {
      if (!soundFailed) {
        logDiagnostic("soundError");
      }
      soundFailed = true;
    },
    clearContentAlerts = (ids: readonly string[]): void => {
      const closed = new Set(ids);
      for (const alert of liveAlerts) {
        if (
          alert.contentId !== undefined &&
          closed.has(alert.contentId) &&
          alert.scope !== "territory" &&
          alert.outputId !== undefined
        ) {
          speech.cancelOwner(alert.outputId);
          sound.cancelOwner(alert.outputId);
        }
      }
      liveAlerts = liveAlerts.filter(
        (alert) =>
          alert.scope === "territory" ||
          alert.contentId === undefined ||
          !closed.has(alert.contentId),
      );
      for (const id of closed) {
        for (const scope of ["encounter", "phase"]) {
          const owner = JSON.stringify(["content", id, scope]);
          speech.cancelOwner(owner);
          sound.cancelOwner(owner);
        }
      }
    },
    audioOwner = (alert: (typeof liveAlerts)[number]) =>
      alert.outputId ??
      (alert.contentId === undefined
        ? undefined
        : JSON.stringify(["content", alert.contentId, alert.scope ?? "encounter"])),
    speakAlert = (alert: (typeof liveAlerts)[number], elapsedMs: number) => {
      if (
        !speechEnabled ||
        alert.speechKey === undefined ||
        elapsedMs - alert.dueMs >= (alert.durationMs ?? alertDurationMs)
      ) {
        return;
      }
      const translation = content.translate(contentFor(alert.contentId).i18n, alert.speechKey, {
        language: activeContentLanguage,
        values: alert.values,
      });
      if (translation.kind === "missing") {
        failSpeech();
        return;
      }
      speechFailed = false;
      speech.speak(translation.text, translation.language, {
        onError: failSpeech,
        owner: audioOwner(alert),
      });
    },
    liveMessage = ({ alert, translation }: (typeof liveTranslations)[number]) => {
      let text = uiTranslate("app.missingTranslation", { key: alert.messageKey });
      if (translation.kind === "translated") {
        ({ text } = translation);
      }
      return { instruction: alert.instruction, severity: alert.severity, text };
    },
    liveTranslations = $derived(
      liveAlerts.map((alert) => ({
        alert,
        translation: content.translate(contentFor(alert.contentId).i18n, alert.messageKey, {
          language: activeContentLanguage,
          values: alert.values,
        }),
      })),
    ),
    liveTimeline = $derived.by(() => {
      if (liveState === undefined) {
        return [];
      }
      return encounterRouter.upcoming(liveState).map((entry) => {
        const translated = content.translateTimeline(contentFor(entry.contentId).i18n, entry.name, {
          language: activeContentLanguage,
          values: entry.values,
        });
        let label = uiTranslate("app.missingTranslation", { key: entry.id }),
          lang = activeUiLanguage;
        if (translated.kind === "translated") {
          label = translated.text;
          lang = translated.language;
        }
        if (entry.active === true) {
          label = uiTranslate("app.timelineActive", { label });
          lang = activeUiLanguage;
        }
        return {
          label,
          lang,
          progress: entry.progress,
          remaining: timeNumbers.format(Math.ceil(entry.remainingMs / millisecondsPerSecond)),
          remainingMs: entry.remainingMs,
        };
      });
    }),
    clearLiveInput = (): void => {
      liveState = undefined;
      liveAlerts = [];
      observed = {
        ...observed,
        firstProcessed: undefined,
        inputSequence: undefined,
        processedThrough: undefined,
      };
      speech.cancel();
      sound.cancel();
      liveFailed = true;
    },
    failInput = (): void => {
      logDiagnostic("inputError");
      // Retry on a host heartbeat after a cooldown, even when a bad record already cleared liveState.
      reconnectPending = true;
      lastReconnectAttempt = performance.now();
      clearLiveInput();
    },
    beginDiagnosticSource = (sourceId: string) => {
      observed = {
        ...observed,
        firstProcessed: undefined,
        inputSequence: undefined,
        inputSource: sourceId,
        processedThrough: undefined,
        recovered: false,
        rejectedSequence: undefined,
      };
      lastInputAt = performance.now();
    },
    rejectDiagnosticInput = (sequence: number) => {
      observed = { ...observed, rejectedSequence: sequence };
      failInput();
    };

  let darkMode = $state(false),
    themeOverridden = false;
  const themeStorageKey = "rangbot.act.theme";
  onMount(() => {
    const preference = globalThis.matchMedia("(prefers-color-scheme: dark)");
    let theme: string | null = null;
    try {
      theme = globalThis.localStorage.getItem(themeStorageKey);
    } catch {
      // The system theme still works when WebView storage is unavailable.
    }
    darkMode = theme === null ? preference.matches : theme === "dark";
    const followSystem = (event: MediaQueryListEvent) => {
      if (!themeOverridden) {
        darkMode = event.matches;
      }
    };
    if (theme === null) {
      preference.addEventListener("change", followSystem);
    }
    return () => preference.removeEventListener("change", followSystem);
  });

  $effect(() => {
    document.documentElement.classList.toggle("dark", darkMode);
  });

  const connectLiveInput = (sourceId: string): void => {
    connectingSince = undefined;
    logDiagnostic("connected");
    reconnectPending = false;
    lastReconnectAttempt = undefined;
    beginDiagnosticSource(sourceId);
    try {
      liveState = encounterRouter.create(
        liveContents.map(({ id, encounter, zoneIds }) => ({ encounter, id, zoneIds })),
        sourceId,
        {
          logLanguage,
          options: triggerOptions,
        },
      );
    } catch {
      failInput();
      return;
    }
    liveAlerts = [];
    speech.cancel();
    sound.cancel();
    liveFailed = false;
    if (!hostSpike.setScale(overlayScale)) {
      overlayScaleFailed = true;
      logDiagnostic("overlayError");
    }
    if (overlayPosition !== undefined && !hostSpike.restorePosition(overlayPosition)) {
      positionRestoreFailed = true;
      logDiagnostic("overlayError");
    }
  };

  onMount(() => {
    loadSettings();
    try {
      const saved = globalThis.localStorage.getItem(setupStorageKey);
      const parsed = setupStepSchema.safeParse(saved ?? "preview");
      if (parsed.success) {
        setupWritable = true;
        setupStep =
          (parsed.data === "audio" || parsed.data === "done") && overlayPosition === undefined
            ? "position"
            : parsed.data;
        if (setupStep === "audio") {
          settingsTab = "audio";
        }
      } else {
        setupStorageFailed = true;
      }
    } catch {
      setupStorageFailed = true;
    }
    const stopHostLog = hostSpike.listenPluginLog((entries) => (hostLogEntries = entries));
    type LiveInput = Parameters<Parameters<typeof hostSpike.listenInput>[0]>[0];
    type RecordInput = Exclude<LiveInput, "invalid" | { kind: "inputStarted" }>;
    type RoutedFrame = ReturnType<typeof encounterRouter.step>;
    type LiveState = ReturnType<typeof encounterRouter.create>;
    const observeDiagnosticInput = (next: RoutedFrame, event: RecordInput) => {
        lastInputAt = performance.now();
        if (next.outcome === "discontinuity" || event.kind === "sourceLost") {
          const sourceLost =
            event.kind === "sourceLost" &&
            next.state.session.cleared &&
            next.state.session.alerts.length === 0;
          observed = {
            ...observed,
            disconnected: sourceLost || observed.disconnected,
            firstProcessed: undefined,
            inputSequence: undefined,
            lostSource: sourceLost ? event.sourceId : observed.lostSource,
            processedThrough: undefined,
            recovered: false,
          };
          return;
        }
        observed = {
          ...observed,
          firstProcessed: observed.firstProcessed ?? event.sequence,
          processedThrough: event.sequence,
        };
        const record = next.state.session.record;
        const message = next.state.session.messages[0]?.event.type;
        // A wrapped LogLine carries the same game evidence as its numbered record.
        const gameLog =
          record !== undefined &&
          !["32", "249", "250", "251", "252", "253", "254", "256"].includes(record.lineType);
        const gameEvent =
          event.kind === "overlayEvent" &&
          message !== undefined &&
          ![
            "LogLine",
            "GameVersion",
            "BroadcastMessage",
            "ImportedLogLines",
            "CombatData",
          ].includes(message);
        if (next.outcome === "processed" && (gameLog || gameEvent)) {
          observed = {
            ...observed,
            inputSequence: event.sequence,
            recovered: observed.disconnected && observed.lostSource !== event.sourceId,
          };
        }
      },
      observeTransition = (previous: LiveState, next: RoutedFrame, event: RecordInput): void => {
        const previousWatch = previous.session.proximityWatch,
          nextWatch = next.state.session.proximityWatch,
          timelineDiagnostics = next.state.timelineDiagnostics;
        if (nextWatch !== undefined && nextWatch.watchId !== previousWatch?.watchId) {
          logDiagnostic("proximityStarted");
        }
        if (
          previousWatch !== undefined &&
          nextWatch === undefined &&
          !next.state.session.cleared &&
          event.elapsedMs > previousWatch.expiresMs
        ) {
          logDiagnostic("proximityExpired");
        }
        if (next.state.session.cleared) {
          liveAlerts = [];
          speech.cancel();
          sound.cancel();
        } else if (next.state.clearedContentIds.length > 0) {
          clearContentAlerts(next.state.clearedContentIds);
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
      },
      presentLiveAlerts = (next: RoutedFrame, elapsedMs: number): void => {
        const changes = next.state.session.alertChanges,
          presented = alertPresentation.apply(liveAlerts, changes);
        for (const change of changes) {
          if (change.kind === "retract") {
            speech.cancelOwner(change.id);
            sound.cancelOwner(change.id);
          }
        }
        liveAlerts = [
          ...presented.visible,
          ...next.state.session.alerts.filter((alert) => alert.display !== false),
        ].filter((alert) => elapsedMs - alert.dueMs < (alert.durationMs ?? alertDurationMs));
        const announcements: typeof liveAlerts = [
          ...next.state.session.alerts,
          ...presented.announce,
        ];
        for (const alert of announcements) {
          if (elapsedMs - alert.dueMs >= (alert.durationMs ?? alertDurationMs)) {
            // Expired alerts were never delivered to the user.
            continue;
          }
          recentAlerts = diagnostics.appendAlert(recentAlerts, {
            display: alert.display !== false,
            key: alert.messageKey,
            severity: alert.severity,
            time: Date.now(),
          });
          speakAlert(alert, elapsedMs);
          if (soundEnabled && alert.sound !== undefined) {
            soundFailed = false;
            sound.play(alert.sound, failSound, audioOwner(alert)).catch(failSound);
          }
        }
      },
      requestLivePositions = (next: RoutedFrame): void => {
        if (next.state.session.zoneId === undefined) {
          return;
        }
        for (const request of next.state.session.positionRequests) {
          hostSpike.requestPositions(next.state.sourceId, next.state.session.zoneId, request);
        }
      },
      applyLiveRecord = (state: LiveState, event: RecordInput): void => {
        const next = encounterRouter.step(state, event);
        observeTransition(state, next, event);
        presentLiveAlerts(next, event.elapsedMs);
        liveState = next.state;
        requestActiveProximity(next.state, event.elapsedMs);
        requestLivePositions(next);
        observeDiagnosticInput(next, event);
      },
      receiveLiveInput = (event: LiveInput): void => {
        if (event === "invalid") {
          inputRevision += 1;
          connectingSince = undefined;
          failInput();
          return;
        }
        // A lost source cannot restore territory state or keep the connection alive.
        if (event.sourceId === observed.lostSource) {
          return;
        }
        if (event.kind === "inputStarted") {
          inputRevision += 1;
          connectLiveInput(event.sourceId);
          return;
        }
        if (liveState === undefined || event.sourceId !== liveState.sourceId) {
          return;
        }
        // Ignore other sources before invalidating the pending image for this source.
        inputRevision += 1;
        try {
          applyLiveRecord(liveState, event);
        } catch {
          rejectDiagnosticInput(event.sequence);
        }
      },
      stopHost = hostSpike.listen((counts) => {
        hostCounts = counts;
        if (
          reconnectPending &&
          connectingSince === undefined &&
          (lastReconnectAttempt === undefined ||
            performance.now() - lastReconnectAttempt >= inputTimeoutMs)
        ) {
          lastReconnectAttempt = performance.now();
          if (requestLiveStart()) {
            connectingSince = lastReconnectAttempt;
            logDiagnostic("reconnecting");
          } else {
            logDiagnostic("inputError");
          }
        }
      }),
      stopOverlay = hostSpike.listenOverlay((ok) => {
        if (ok) {
          overlayFailed = false;
        } else {
          failOverlay();
        }
      }),
      stopPosition = hostSpike.listenPosition(({ enabled, position }) => {
        positioning = enabled;
        if (!enabled && position !== undefined) {
          overlayPosition = position;
          positionRestoreFailed = false;
          setupPositionConfirmed = saveSettings();
          if (setupPositionConfirmed && setupStep === "position") {
            finishSetupPosition();
          }
        }
      }),
      stopPositionRestore = hostSpike.listenPositionRestore((ok) => {
        positionRestoreFailed = !ok;
        setupPositionConfirmed =
          ok && settingsWritable && !settingsFailed && overlayPosition !== undefined;
        if (!ok) {
          logDiagnostic("overlayError");
        }
      }),
      stopScale = hostSpike.listenScale((ok) => {
        overlayScaleFailed = !ok;
        if (!ok) {
          logDiagnostic("overlayError");
        }
      }),
      stopInput = hostSpike.listenInput(
        receiveLiveInput,
        () => {
          connectingSince = performance.now();
          logDiagnostic("connecting");
        },
        requestLiveStart,
      ),
      watchdog = globalThis.setInterval(() => {
        if (
          (liveState !== undefined && performance.now() - lastInputAt > inputTimeoutMs) ||
          (connectingSince !== undefined && performance.now() - connectingSince > inputTimeoutMs)
        ) {
          connectingSince = undefined;
          logDiagnostic("timeout");
          reconnectPending = true;
          lastReconnectAttempt = undefined;
          clearLiveInput();
        }
      }, tickIntervalMs);
    // Clean up every subscription and output when the tab is destroyed.
    return () => {
      stopHost();
      stopHostLog();
      stopInput();
      stopOverlay();
      stopPosition();
      stopPositionRestore();
      stopScale();
      speech.cancel();
      sound.cancel();
      globalThis.clearInterval(watchdog);
    };
  });

  $effect(() => {
    document.documentElement.lang = activeUiLanguage;
  });

  // A complete frame must use the same input checkpoint and language.
  $effect(() => {
    const state = liveState,
      alerts = liveTranslations.filter(() => overlayAlerts),
      revision = inputRevision;
    let cancelled = false,
      frame: Parameters<typeof hostSpike.sendOverlay>[typeof emptyCount] = undefined;
    try {
      if (state !== undefined && state.session.sequence !== undefined) {
        const entries = liveTimeline.filter(() => overlayTimeline);
        let image: string | undefined = undefined,
          expiresMs: number | undefined = undefined,
          displayAlerts = alerts.map(liveMessage);
        if (entries.length > emptyCount || displayAlerts.length > emptyCount) {
          const canvas = document.createElement("canvas"),
            drawing = drawOverlay(canvas, {
              alerts: displayAlerts,
              northLabel: uiTranslate("app.north"),
              overflowLabel: (additional) => uiTranslate("app.moreAlerts", { additional }),
              scale: overlayScale,
              style: overlayStyle,
              timeline: entries,
              timelineDensity,
            });
          expiresMs = state.session.elapsedMs + inputTimeoutMs;
          for (const { alert } of alerts) {
            expiresMs = Math.min(expiresMs, alert.dueMs + (alert.durationMs ?? alertDurationMs));
          }
          // Capture this checkpoint before waiting for image decoding.
          const expiration = expiresMs,
            { sequence } = state.session,
            { sourceId } = state,
            deliver = async () => {
              try {
                await drawing;
                if (cancelled || revision !== inputRevision) {
                  return;
                }
                const [, encoded] = canvas.toDataURL("image/png").split(",");
                if (
                  encoded === undefined ||
                  hostSpike.sendOverlay({
                    expiresMs: expiration,
                    image: encoded,
                    sequence,
                    sourceId,
                  }) === false
                ) {
                  throw new Error("Overlay encoding failed");
                }
              } catch {
                if (!cancelled && revision === inputRevision) {
                  hostSpike.sendOverlay(undefined);
                  failOverlay();
                }
              }
            };
          deliver().catch(() => {
            if (!cancelled && revision === inputRevision) {
              failOverlay();
            }
          });
          return () => {
            cancelled = true;
          };
        }
        frame = { expiresMs, image, sequence: state.session.sequence, sourceId: state.sourceId };
      }
      if (hostSpike.sendOverlay(frame) === false) {
        failOverlay();
      }
    } catch {
      hostSpike.sendOverlay(undefined);
      failOverlay();
    }
    return () => {
      cancelled = true;
    };
  });
</script>

{#snippet settingSelect(
  id: string,
  label: string,
  value: string,
  options: { value: string; label: string; lang?: string }[],
  change: (value: string) => void,
)}
  <div class="flex flex-wrap items-center justify-between gap-x-3 gap-y-1 border-b py-2">
    <label for={id} class="text-sm">{label}</label>
    <Select.Root type="single" {value} onValueChange={change}>
      <Select.Trigger {id} size="sm" class="w-32 max-w-full">
        {@const selected = options.find((option) => option.value === value)}
        <span lang={selected?.lang}>{selected?.label ?? value}</span>
      </Select.Trigger>
      <Select.Content class="w-(--bits-select-anchor-width) min-w-0">
        {#each options as option (option.value)}
          <Select.Item value={option.value} label={option.label}
            ><span lang={option.lang}>{option.label}</span></Select.Item
          >
        {/each}
      </Select.Content>
    </Select.Root>
  </div>
{/snippet}

{#snippet overlayPreviewButton()}
  <Button
    size="sm"
    variant="outline"
    disabled={!hostCounts ||
      settingsPreviewBusy ||
      positioning ||
      (!overlayTimeline && !overlayAlerts)}
    onclick={() => previewSetting("overlay")}
  >
    {uiTranslate("diagnostics.preview")}
  </Button>
{/snippet}

<main class="p-3 sm:p-4">
  {#if settingsFailed || setupStorageFailed}<p role="status">
      {uiTranslate("app.settingsFailed")}
    </p>{/if}
  {#if overlayFailed}<p role="status">{uiTranslate("app.overlayFailed")}</p>{/if}
  <Tabs
    bind:value={primaryTab}
    orientation="vertical"
    class="gap-3 sm:gap-5"
    onValueChange={showPluginInfo}
  >
    <aside class="w-28 shrink-0 border-r pr-2 sm:w-32">
      <h1 class="mb-3 text-base font-semibold">Rangbot</h1>
      <TabsList aria-label={uiTranslate("app.tabNavigation")} class="w-full bg-transparent p-0">
        <TabsTrigger
          value="settings"
          class="w-full justify-start gap-1 px-1 data-active:shadow-none sm:px-2"
          ><Settings class="hidden size-4 shrink-0 sm:block" aria-hidden="true" />{uiTranslate(
            "app.tabSettings",
          )}</TabsTrigger
        >
        <TabsTrigger
          value="diagnostics"
          class="w-full justify-start gap-1 px-1 data-active:shadow-none sm:px-2"
          ><CircleCheck class="hidden size-4 shrink-0 sm:block" aria-hidden="true" />{uiTranslate(
            "app.tabDiagnostics",
          )}</TabsTrigger
        >
        <TabsTrigger
          value="info"
          class="w-full justify-start gap-1 px-1 data-active:shadow-none sm:px-2"
          ><Info class="hidden size-4 shrink-0 sm:block" aria-hidden="true" />{uiTranslate(
            "app.tabInfo",
          )}</TabsTrigger
        >
      </TabsList>
      <div class="mt-3 border-t pt-3 text-xs text-muted-foreground">
        <p role="status">
          {uiTranslate(
            setupConnectionLost
              ? "app.connectionLost"
              : liveState
                ? "app.connectionReady"
                : "app.connectionWaiting",
          )}
        </p>
        <Button variant="link" size="xs" class="h-auto px-0" onclick={openConnectionDiagnostics}>
          {uiTranslate("app.tabDiagnostics")}
        </Button>
      </div>
      <div class="mt-4 flex items-center justify-center gap-2 border-t pt-3 text-muted-foreground">
        <Sun aria-hidden="true" class={["size-4", !darkMode && "text-foreground"]} />
        <Switch
          aria-label={uiTranslate("app.darkMode")}
          checked={darkMode}
          onCheckedChange={(checked) => {
            themeOverridden = true;
            darkMode = checked;
            try {
              globalThis.localStorage.setItem(themeStorageKey, checked ? "dark" : "light");
            } catch {
              failSettings();
            }
          }}
        />
        <Moon aria-hidden="true" class={["size-4", darkMode && "text-foreground"]} />
      </div>
    </aside>
    <TabsContent value="settings" class="min-w-0">
      <Tabs bind:value={settingsTab}>
        <TabsList
          aria-label={uiTranslate("app.tabSettings")}
          variant="line"
          class="max-w-full flex-wrap justify-start border-b data-horizontal:h-auto"
        >
          <TabsTrigger value="overlay">{uiTranslate("app.tabOverlay")}</TabsTrigger>
          <TabsTrigger value="audio">{uiTranslate("app.tabAudio")}</TabsTrigger>
          <TabsTrigger value="language">{uiTranslate("app.tabLanguage")}</TabsTrigger>
        </TabsList>
        {#if (hostCounts || setupConnectionLost) && (setupStep !== "done" || observed.inputSequence === undefined)}
          <div class="flex flex-wrap items-center gap-2 text-sm">
            <p role="status">
              {uiTranslate(
                setupConnectionLost
                  ? "app.setup.disconnected"
                  : observed.inputSequence === undefined
                    ? "app.setup.waitingInput"
                    : "app.setup.inputReady",
              )}
            </p>
            {#if setupConnectionLost || observed.inputSequence === undefined}
              <Button size="sm" variant="outline" onclick={openConnectionDiagnostics}
                >{uiTranslate("app.tabDiagnostics")}</Button
              >
            {/if}
          </div>
        {/if}
        <TabsContent value="overlay" class="space-y-4 pt-2">
          {#if setupStep !== "done"}
            <section class="max-w-sm space-y-2 text-sm" aria-label={uiTranslate("app.setup.title")}>
              {#if setupStep === "preview"}
                <div class="flex flex-wrap items-center gap-2">
                  {@render overlayPreviewButton()}
                  {#if overlaySample === "requested"}
                    <Button
                      size="sm"
                      disabled={positioning}
                      onclick={() =>
                        setupPositionConfirmed ? finishSetupPosition() : advanceSetup("position")}
                      >{uiTranslate("app.setup.visible")}</Button
                    >
                  {/if}
                </div>
                {#if !overlayTimeline && !overlayAlerts}
                  <p>{uiTranslate("app.setup.enableOverlay")}</p>
                {/if}
              {:else if setupStep === "position"}
                <p>{uiTranslate("app.setup.placeOverlay")}</p>
              {:else if setupStep === "audio"}
                <Button size="sm" variant="outline" onclick={() => (settingsTab = "audio")}
                  >{uiTranslate("app.tabAudio")}</Button
                >
              {/if}
            </section>
          {/if}
          <div class="space-y-2 text-sm">
            {#if hostCounts}
              <p>{uiTranslate("app.hostCounts", hostCounts)}</p>
              {#if hostCounts.shapes}
                <p>{uiTranslate("app.hostShapes", hostCounts.shapes)}</p>
              {/if}
              {#if hostCounts.packetProfile}
                <p>{uiTranslate(`app.packetProfile.${hostCounts.packetProfile}`)}</p>
              {/if}
            {:else}
              <div class="flex flex-wrap items-center gap-2">
                <p>{uiTranslate("app.hostWaiting")}</p>
                <Button size="sm" variant="outline" onclick={openConnectionDiagnostics}
                  >{uiTranslate("app.tabDiagnostics")}</Button
                >
              </div>
            {/if}
            {#if positionRestoreFailed}<p role="status">
                {uiTranslate("app.positionRestoreFailed")}
              </p>{/if}
            {#if overlayScaleFailed}<p role="status">
                {uiTranslate("app.overlayScaleFailed")}
              </p>{/if}
          </div>
          <section class="max-w-sm border-t pt-2" aria-label={uiTranslate("app.tabOverlay")}>
            <div role="group" aria-label={uiTranslate("app.overlayVisibility")}>
              <label
                for="overlayTimeline"
                class="flex items-center justify-between gap-2 border-b py-2 text-sm"
              >
                <Switch
                  id="overlayTimeline"
                  class="order-last"
                  checked={overlayTimeline}
                  onCheckedChange={(checked) => {
                    overlayTimeline = checked;
                    saveSettings();
                  }}
                />
                {uiTranslate("app.overlayTimelineLabel")}
              </label>
              <label
                for="overlayAlerts"
                class="flex items-center justify-between gap-2 border-b py-2 text-sm"
              >
                <Switch
                  id="overlayAlerts"
                  class="order-last"
                  checked={overlayAlerts}
                  onCheckedChange={(checked) => {
                    overlayAlerts = checked;
                    saveSettings();
                  }}
                />
                {uiTranslate("app.overlayAlertsLabel")}
              </label>
            </div>
            {@render settingSelect(
              "overlay-scale",
              uiTranslate("app.overlayScale"),
              String(overlayScale),
              overlayScales.map((scale) => ({ value: String(scale), label: `${scale}%` })),
              (value) => {
                const scale = overlayScales.find((option) => String(option) === value);
                if (scale !== undefined) selectOverlayScale(scale);
              },
            )}
            {@render settingSelect(
              "timeline-density",
              uiTranslate("app.timelineDensity"),
              timelineDensity,
              [
                { value: "comfortable", label: uiTranslate("app.timelineComfortable") },
                { value: "compact", label: uiTranslate("app.timelineCompact") },
              ],
              (value) => {
                if (value === "comfortable" || value === "compact") {
                  timelineDensity = value;
                  saveSettings();
                }
              },
            )}
            {@render settingSelect(
              "overlay-style",
              uiTranslate("app.overlayStyle"),
              overlayStyle,
              [
                { value: "light", label: uiTranslate("app.overlayStylelight") },
                { value: "dark", label: uiTranslate("app.overlayStyledark") },
              ],
              (value) => {
                if (value === "light" || value === "dark") {
                  overlayStyle = value;
                  saveSettings();
                }
              },
            )}
            <div class="space-y-2 pt-3">
              <h2 class="text-sm font-medium">{uiTranslate("diagnostics.preview")}</h2>
              <OverlayPreview
                label={uiTranslate("app.overlayPreview")}
                errorText={uiTranslate("app.overlayPreviewFailed")}
                presentation={settingsPreviewFrame()}
              />
            </div>
            {#if hostCounts}
              <div class="flex flex-wrap justify-end gap-2 border-b py-2">
                {#if setupStep !== "preview"}{@render overlayPreviewButton()}{/if}
                <Button
                  aria-pressed={positioning}
                  onclick={() => {
                    if (!hostSpike.setPositioning(positioning ? "off" : "on")) failOverlay();
                  }}
                >
                  {uiTranslate(positioning ? "app.positionDone" : "app.positionOverlay")}
                </Button>
                {#if positioning}
                  <Button
                    size="sm"
                    variant="ghost"
                    onclick={() => {
                      if (!hostSpike.setPositioning("cancel")) failOverlay();
                    }}>{uiTranslate("app.capture.cancel")}</Button
                  >
                {/if}
              </div>
              {#if positioning}<p class="pt-2 text-sm">{uiTranslate("app.positionHelp")}</p>{/if}
            {/if}
            {#if overlaySample === "unavailable" || overlaySample === "failed"}
              <p role="status" class="pt-2 text-sm">
                {uiTranslate(
                  overlaySample === "unavailable"
                    ? "app.setup.previewUnavailable"
                    : "app.overlayPreviewFailed",
                )}
              </p>
            {/if}
          </section>
        </TabsContent>
        <TabsContent value="audio" class="grid max-w-sm gap-1 pt-2">
          <label
            for="speechEnabled"
            class="flex items-center justify-between gap-2 border-b py-2 text-sm"
          >
            <Switch
              id="speechEnabled"
              class="order-last"
              checked={speechEnabled}
              onCheckedChange={(checked) => {
                speechEnabled = checked;
                if (!checked) speech.cancel();
                speechSample = "idle";
                speechFailed = false;
                saveSettings();
              }}
            />
            {uiTranslate("app.speechLabel")}
          </label>
          {#if speechFailed || speechSample === "failed"}<p role="status">
              {uiTranslate("app.speechFailed")}
            </p>{/if}
          <label
            for="soundEnabled"
            class="flex items-center justify-between gap-2 border-b py-2 text-sm"
          >
            <Switch
              id="soundEnabled"
              class="order-last"
              checked={soundEnabled}
              onCheckedChange={(checked) => {
                soundEnabled = checked;
                if (!checked) sound.cancel();
                soundSample = "idle";
                soundFailed = false;
                saveSettings();
              }}
            />
            {uiTranslate("app.soundLabel")}
          </label>
          {#if soundFailed || soundSample === "failed"}<p role="status">
              {uiTranslate("app.soundFailed")}
            </p>{/if}
          <div class="flex flex-wrap gap-2 pt-2">
            <Button
              size="sm"
              variant="outline"
              disabled={!speechEnabled || settingsPreviewBusy}
              onclick={() => previewSetting("speech")}
              >{uiTranslate("diagnostics.playSpeech")}</Button
            >
            <Button
              size="sm"
              variant="outline"
              disabled={!soundEnabled || settingsPreviewBusy}
              onclick={() => previewSetting("sound")}>{uiTranslate("diagnostics.playSound")}</Button
            >
            {#if setupStep === "audio"}
              <Button
                size="sm"
                disabled={settingsPreviewBusy ||
                  (speechEnabled && speechSample !== "requested") ||
                  (soundEnabled && soundSample !== "requested")}
                onclick={() => advanceSetup("done")}
                >{uiTranslate(
                  speechEnabled || soundEnabled ? "app.setup.heard" : "app.setup.finish",
                )}</Button
              >
            {/if}
          </div>
          {#if speechSample === "unavailable" || soundSample === "unavailable"}
            <p role="status">{uiTranslate("app.setup.audioUnavailable")}</p>
          {/if}
        </TabsContent>
        <TabsContent value="language" class="max-w-sm pt-2">
          {@const languages = [
            { value: "en", label: "English", lang: "en" },
            { value: "ko", label: "한국어", lang: "ko" },
          ]}
          {@render settingSelect(
            "ui-language",
            uiTranslate("app.previewUiLanguage"),
            activeUiLanguage,
            languages,
            (value) => {
              if (value === "en" || value === "ko") {
                uiLanguage = value;
                saveSettings();
              }
            },
          )}
          {@render settingSelect(
            "content-language",
            uiTranslate("app.previewContentLanguage"),
            activeContentLanguage,
            languages,
            (value) => {
              if (value === "en" || value === "ko") {
                contentLanguage = value;
                saveSettings();
              }
            },
          )}
          {@render settingSelect(
            "log-language",
            uiTranslate("app.logLanguage"),
            logLanguage,
            [{ value: "unknown", label: uiTranslate("app.logLanguageUnknown") }, ...languages],
            (value) => {
              if (value === "unknown" || value === "en" || value === "ko") selectLogLanguage(value);
            },
          )}
        </TabsContent>
      </Tabs>
    </TabsContent>
    <TabsContent value="diagnostics" class="min-w-0">
      <Tabs bind:value={diagnosticTab}>
        <TabsList
          aria-label={uiTranslate("app.tabDiagnostics")}
          variant="line"
          class="max-w-full flex-wrap justify-start border-b data-horizontal:h-auto"
        >
          <TabsTrigger value="test">{uiTranslate("app.tabTest")}</TabsTrigger>
          <TabsTrigger value="log">{uiTranslate("app.tabLog")}</TabsTrigger>
          <TabsTrigger value="capture">{uiTranslate("app.capture.title")}</TabsTrigger>
        </TabsList>
        <TabsContent value="test" class="space-y-4 pt-2">
          <FullTest
            runs={diagnosticRuns}
            running={diagnosticRunning}
            execute={executeDiagnostic}
            showLog={showDiagnosticLog}
            showPackets={() => (diagnosticTab = "capture")}
            preview={previewDiagnostic}
            confirm={(runId, result) =>
              recordDiagnosticAction(runId, {
                ...result,
                actual: { ...result.actual, userConfirmed: true },
                code: "USER_CONFIRMED",
                status: "passed",
              })}
            translate={uiTranslate}
          />
          <section class="space-y-2" aria-labelledby="live-title">
            <h2 id="live-title" class="text-sm font-semibold">{uiTranslate("app.liveTitle")}</h2>
            {#if liveState === undefined || liveState.session.zoneId === undefined || liveState.selectedId !== undefined}
              <p>{uiTranslate(activeLiveContent.descriptionKey)}</p>
            {/if}
            {#if liveState}
              <p>
                {uiTranslate("app.localRole", {
                  role: uiTranslate(`app.role${liveState.session.role ?? "unknown"}`),
                })}
              </p>
            {/if}
            {#if liveTimeline.length > 0}
              <TimelineList entries={liveTimeline} label={uiTranslate("app.liveTimeline")} />
            {/if}
            {#if liveFailed}
              <p role="status">{uiTranslate("app.liveFailed")}</p>
            {:else if liveAlerts.length > 0}
              <div role="status">
                {#each liveTranslations as { alert, translation }}
                  {#if alert.severity}
                    <span class="sr-only">{uiTranslate(`app.severity${alert.severity}`)}</span>
                  {/if}
                  {#if translation.kind === "translated"}
                    <p lang={translation.language}>{translation.text}</p>
                  {:else}
                    <p>{uiTranslate("app.missingTranslation", { key: alert.messageKey })}</p>
                  {/if}
                {/each}
              </div>
            {:else if liveState && liveState.session.zoneId === undefined}
              <p role="status">{uiTranslate("app.liveZoneWaiting")}</p>
            {:else if liveState && liveContents.length > 0 && liveState.selectedId === undefined}
              <p role="status">{uiTranslate("app.liveWrongZone")}</p>
            {:else if liveState}
              <p role="status">{uiTranslate("app.liveReady")}</p>
            {:else}
              <p role="status">{uiTranslate("app.hostWaiting")}</p>
            {/if}
          </section>
        </TabsContent>
        <TabsContent value="log" class="space-y-4 pt-2">
          <LiveDiagnostics
            {activeUiLanguage}
            {diagnosticEntries}
            {hostLogEntries}
            {recentAlerts}
            {uiTranslate}
            runs={diagnosticRuns}
            filter={diagnosticLogFilter}
            clearFilter={() => (diagnosticLogFilter = undefined)}
          />
        </TabsContent>
        <TabsContent value="capture" class="pt-2">
          <PacketCapturePanel translate={uiTranslate} showDiagnostics={openConnectionDiagnostics} />
        </TabsContent>
      </Tabs>
    </TabsContent>
    <TabsContent value="info" class="min-w-0">
      {#if diagnosticHostInfo}
        <h2 class="mb-2 text-sm font-semibold">{uiTranslate("app.versions")}</h2>
        <dl class="grid grid-cols-[auto_1fr] gap-x-4 gap-y-2">
          <dt>Rangbot</dt>
          <dd>{diagnosticHostInfo.pluginVersion ?? uiTranslate("diagnostics.unavailable")}</dd>
          <dt>ACT</dt>
          <dd>{diagnosticHostInfo.actVersion ?? uiTranslate("diagnostics.unavailable")}</dd>
          <dt>FFXIV</dt>
          <dd>
            {diagnosticHostInfo.gameBuild ?? uiTranslate("diagnostics.unavailable")}
            {diagnosticHostInfo.region ?? ""}
          </dd>
        </dl>
        {#if !diagnosticHostInfo.pluginVersion || !diagnosticHostInfo.actVersion || !diagnosticHostInfo.gameBuild}
          <div class="mt-3 flex flex-wrap items-center gap-2 text-sm text-muted-foreground">
            <p>{uiTranslate("app.versionsUnavailable")}</p>
            <Button size="sm" variant="outline" onclick={openConnectionDiagnostics}
              >{uiTranslate("app.tabDiagnostics")}</Button
            >
          </div>
        {/if}
      {:else}
        <p role="status">{uiTranslate("diagnostics.pending")}</p>
      {/if}
    </TabsContent>
  </Tabs>
</main>
