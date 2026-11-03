<script lang="ts">
  import type { i18n as I18n } from "i18next";
  import { onMount } from "svelte";

  import { diagnostics } from "./diagnostics";
  import { chatRules } from "./engine/chat/chat-rules";
  import { content } from "./engine/content";
  import { router as encounterRouter } from "./engine/encounter-router";
  import { inputAdapter } from "./engine/input/input-adapter";
  import { pilotOutput } from "./engine/pilot/pilot-output";
  import { session } from "./engine/session/session";
  import { hostSpike } from "./host/host-spike";
  import FullTest from "./lib/full-test.svelte";
  import LiveDiagnostics from "./lib/live-diagnostics.svelte";
  import { drawOverlay } from "./lib/overlay/draw-overlay";
  import type { OverlayFrame } from "./lib/overlay/overlay-frame";
  import { overlayScale as scaleDefinition } from "./lib/overlay/overlay-scale";
  import PacketCapturePanel from "./lib/packet-capture-panel.svelte";
  import { Button } from "./lib/shadcn/components/ui/button";
  import { Switch } from "./lib/shadcn/components/ui/switch";
  import {
    Tabs,
    TabsContent,
    List as TabsList,
    TabsTrigger,
  } from "./lib/shadcn/components/ui/tabs";
  import TimelineList from "./lib/timeline/timeline-list.svelte";
  import { actDiagnostics } from "./settings/act-diagnostics";
  import type { Check, Observations, Run } from "./settings/act-diagnostics";
  import { settingsStore } from "./settings/settings-store";
  import { sound } from "./sound";
  import { speech } from "./speech";

  let liveState: ReturnType<typeof encounterRouter.create> | undefined = $state(),
    liveAlerts: Parameters<typeof pilotOutput.apply>[0] = $state([]),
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
    reconnectAfterTimeout = false,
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
      liveAlternatives = [],
      livePilot,
    }: {
      i18n: I18n;
      liveI18n: I18n;
      liveEncounter?: unknown;
      liveDescriptionKey?: string | undefined;
      liveAlternatives?: {
        id: string;
        encounter: unknown;
        i18n: I18n;
        descriptionKey: string;
        pilot?: ((sourceId: string) => ReturnType<typeof pilotOutput.connect>) | undefined;
      }[];
      livePilot?: ((sourceId: string) => ReturnType<typeof pilotOutput.connect>) | undefined;
    } = $props(),
    primaryLiveContent = $derived({
      descriptionKey: liveDescriptionKey,
      encounter: liveEncounter,
      i18n: liveI18n,
      id: "primary",
      pilot: livePilot,
    }),
    liveContents = $derived(
      liveEncounter === undefined ? liveAlternatives : [primaryLiveContent, ...liveAlternatives],
    ),
    activeLiveContent = $derived(
      liveContents.find((entry) => entry.id === liveState?.selectedId) ?? primaryLiveContent,
    ),
    activeUiLanguage = $derived(uiLanguage ?? i18n.language),
    activeContentLanguage = $derived(contentLanguage ?? liveI18n.language),
    uiTranslate = $derived(i18n.getFixedT(activeUiLanguage)),
    timeNumbers = $derived(new Intl.NumberFormat(activeUiLanguage)),
    logLanguageLabel = $derived.by(() => {
      if (logLanguage === "unknown") {
        return uiTranslate("app.logLanguageUnknown");
      }
      return logLanguage;
    }),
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
        const results = (check === undefined ? actDiagnostics.checks : [check]).flatMap((item) =>
          actDiagnostics.collect(item, probe, observed, overlayScale),
        );
        if (check === undefined || check === "overlay") {
          results.push(await actDiagnostics.canvas(diagnosticFrame()));
        }
        const stamped: Run["results"][number][] = [];
        for (const result of results) {
          stamped.push({
            ...result,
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
    recordDiagnosticAction = (runId: string, result: Run["results"][number]) => {
      const next: Run[] = [];
      for (const run of diagnosticRuns) {
        if (run.runId === runId) {
          const entry = { ...result, logIds: [`${runId}:${result.testId}`] };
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
    previewDiagnostic = async (runId: string, kind: "overlay" | "speech" | "sound") => {
      const start = performance.now();
      const report = (status: Run["results"][number]["status"], code: string) =>
        recordDiagnosticAction(runId, {
          code,
          durationMs: Math.round(performance.now() - start),
          mode: "live",
          status,
          testId: kind === "overlay" ? "overlay.preview" : `audio.${kind}`,
        });
      try {
        if (kind === "overlay") {
          const { image } = await actDiagnostics.overlayImage(diagnosticFrame());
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
    requestLiveStart = () => {
      try {
        encounterRouter.create(
          liveContents.map(({ id, encounter }) => ({ encounter, id })),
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
      if (watch === undefined || elapsedMs - watch.startedMs < millisecondsPerSecond) {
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
        zoneId: state.session.encounter.zoneId,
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
        return;
      }
      settingsFailed = false;
    },
    selectLogLanguage = (language: "en" | "ko" | "unknown") => {
      if (language === logLanguage) {
        return;
      }
      logLanguage = language;
      saveSettings();
      if (liveState !== undefined) {
        liveState = {
          ...liveState,
          session: session.setContext(liveState.session, { logLanguage, options: triggerOptions }),
        };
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
    speakAlert = (alert: (typeof liveAlerts)[number], elapsedMs: number) => {
      if (
        !speechEnabled ||
        alert.speechKey === undefined ||
        elapsedMs - alert.dueMs >= (alert.durationMs ?? alertDurationMs)
      ) {
        return;
      }
      const translation = content.translate(activeLiveContent.i18n, alert.speechKey, {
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
        owner: alert.pilotId,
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
        translation: content.translate(activeLiveContent.i18n, alert.messageKey, {
          language: activeContentLanguage,
          values: alert.values,
        }),
      })),
    ),
    liveTimeline = $derived.by(() => {
      if (liveState === undefined) {
        return [];
      }
      return session.upcoming(liveState.session).map((entry) => {
        const translated = content.translate(activeLiveContent.i18n, entry.id, {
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

  onMount(() => {
    loadSettings();
    const stopHostLog = hostSpike.listenPluginLog((entries) => (hostLogEntries = entries));
    let pilotStep: ReturnType<typeof pilotOutput.connect> | undefined = undefined;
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
        const message = next.state.session.message?.event.type;
        const gameLog =
          event.kind === "log" &&
          record !== undefined &&
          !["32", "249", "250", "251", "252", "253", "254", "256"].includes(record.lineType);
        const gameEvent =
          event.kind === "overlayEvent" &&
          message !== undefined &&
          !["GameVersion", "BroadcastMessage", "ImportedLogLines", "CombatData"].includes(message);
        if (next.outcome === "processed" && (gameLog || gameEvent)) {
          observed = {
            ...observed,
            inputSequence: event.sequence,
            recovered: observed.disconnected && observed.lostSource !== event.sourceId,
          };
        }
      },
      connectLiveInput = (sourceId: string): void => {
        pilotStep = undefined;
        connectingSince = undefined;
        logDiagnostic("connected");
        reconnectAfterTimeout = false;
        lastReconnectAttempt = undefined;
        beginDiagnosticSource(sourceId);
        try {
          liveState = encounterRouter.create(
            liveContents.map(({ id, encounter }) => ({ encounter, id })),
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
      },
      observeTransition = (previous: LiveState, next: RoutedFrame, event: RecordInput): void => {
        const previousWatch = previous.session.proximityWatch,
          nextWatch = next.state.session.proximityWatch,
          timelineDiagnostics = next.state.session.structured?.frame.diagnostics ?? [];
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
        }
        if (pilotStep === undefined || previous.selectedId !== next.state.selectedId) {
          // Only the selected encounter receives the input that established its territory.
          const selected = liveContents.find(({ id }) => id === next.state.selectedId);
          pilotStep = selected?.pilot?.(event.sourceId);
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
        const changes = pilotStep?.(next) ?? [],
          pilot = pilotOutput.apply(liveAlerts, changes);
        for (const change of changes) {
          if (change.kind === "retract") {
            speech.cancelOwner(change.id);
          }
        }
        liveAlerts = [
          ...pilot.visible,
          ...next.state.session.alerts.filter((alert) => alert.display !== false),
        ].filter((alert) => elapsedMs - alert.dueMs < (alert.durationMs ?? alertDurationMs));
        for (const alert of [...next.state.session.alerts, ...pilot.announce]) {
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
            sound.play(alert.sound, failSound).catch(failSound);
          }
        }
      },
      receiveLiveInput = (event: LiveInput): void => {
        inputRevision += 1;
        if (event === "invalid") {
          connectingSince = undefined;
          pilotStep = undefined;
          failInput();
          return;
        }
        if (event.kind === "inputStarted") {
          connectLiveInput(event.sourceId);
          return;
        }
        if (liveState === undefined || event.sourceId !== liveState.sourceId) {
          return;
        }
        try {
          const next = encounterRouter.step(liveState, event);
          observeTransition(liveState, next, event);
          presentLiveAlerts(next, event.elapsedMs);
          liveState = next.state;
          requestActiveProximity(next.state, event.elapsedMs);
          observeDiagnosticInput(next, event);
        } catch {
          rejectDiagnosticInput(event.sequence);
        }
      },
      stopHost = hostSpike.listen((counts) => {
        hostCounts = counts;
        if (
          reconnectAfterTimeout &&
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
          saveSettings();
        }
      }),
      stopPositionRestore = hostSpike.listenPositionRestore((ok) => {
        positionRestoreFailed = !ok;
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
          reconnectAfterTimeout = true;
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

<main class="p-3 sm:p-4">
  {#if settingsFailed}<p role="status">{uiTranslate("app.settingsFailed")}</p>{/if}
  {#if overlayFailed}<p role="status">{uiTranslate("app.overlayFailed")}</p>{/if}
  <Tabs
    value="settings"
    orientation="vertical"
    class="gap-3 sm:gap-5"
    onValueChange={showPluginInfo}
  >
    <aside class="w-28 shrink-0 border-r pr-2 sm:w-32">
      <h1 class="mb-3 text-base font-semibold">Rangbot</h1>
      <TabsList aria-label={uiTranslate("app.tabNavigation")} class="w-full">
        <TabsTrigger value="settings" class="w-full justify-start"
          >{uiTranslate("app.tabSettings")}</TabsTrigger
        >
        <TabsTrigger value="diagnostics" class="w-full justify-start"
          >{uiTranslate("app.tabDiagnostics")}</TabsTrigger
        >
        <TabsTrigger value="info" class="w-full justify-start"
          >{uiTranslate("app.tabInfo")}</TabsTrigger
        >
      </TabsList>
      <label for="act-dark-mode" class="mt-4 flex items-center justify-between gap-1 px-1 text-xs">
        {uiTranslate("app.darkMode")}
        <Switch
          id="act-dark-mode"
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
      </label>
    </aside>
    <TabsContent value="settings" class="min-w-0">
      <Tabs value="overlay">
        <TabsList
          aria-label={uiTranslate("app.tabSettings")}
          variant="line"
          class="max-w-full flex-wrap justify-start border-b data-horizontal:h-auto"
        >
          <TabsTrigger value="overlay">{uiTranslate("app.tabOverlay")}</TabsTrigger>
          <TabsTrigger value="audio">{uiTranslate("app.tabAudio")}</TabsTrigger>
          <TabsTrigger value="language">{uiTranslate("app.tabLanguage")}</TabsTrigger>
        </TabsList>
        <TabsContent value="overlay" class="space-y-4 pt-2">
          <div class="space-y-2 text-sm">
            {#if hostCounts}
              <p>{uiTranslate("app.hostCounts", hostCounts)}</p>
              <Button
                aria-pressed={positioning}
                onclick={() => {
                  if (!hostSpike.setPositioning(!positioning)) failOverlay();
                }}
              >
                {uiTranslate(positioning ? "app.positionDone" : "app.positionOverlay")}
              </Button>
              {#if positioning}<p>{uiTranslate("app.positionHelp")}</p>{/if}
              {#if hostCounts.shapes}
                <p>{uiTranslate("app.hostShapes", hostCounts.shapes)}</p>
              {/if}
              {#if hostCounts.packetProfile}
                <p>{uiTranslate(`app.packetProfile.${hostCounts.packetProfile}`)}</p>
              {/if}
            {:else}
              <p>{uiTranslate("app.hostWaiting")}</p>
            {/if}
            {#if positionRestoreFailed}<p role="status">
                {uiTranslate("app.positionRestoreFailed")}
              </p>{/if}
            {#if overlayScaleFailed}<p role="status">
                {uiTranslate("app.overlayScaleFailed")}
              </p>{/if}
          </div>
          <section class="space-y-3 border-t pt-5" aria-labelledby="overlay-settings-title">
            <h2 id="overlay-settings-title" class="text-lg font-semibold">
              {uiTranslate("app.overlaySettings")}
            </h2>
            <div
              role="group"
              aria-label={uiTranslate("app.overlayVisibility")}
              class="flex flex-wrap gap-2"
            >
              <label
                for="overlayTimeline"
                class="flex items-center gap-2 rounded-md border px-3 py-2 text-sm"
              >
                <Switch
                  id="overlayTimeline"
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
                class="flex items-center gap-2 rounded-md border px-3 py-2 text-sm"
              >
                <Switch
                  id="overlayAlerts"
                  checked={overlayAlerts}
                  onCheckedChange={(checked) => {
                    overlayAlerts = checked;
                    saveSettings();
                  }}
                />
                {uiTranslate("app.overlayAlertsLabel")}
              </label>
            </div>
            <div
              role="group"
              aria-label={uiTranslate("app.overlayScale")}
              class="flex flex-wrap gap-2"
            >
              {#each overlayScales as scale}
                <Button
                  variant="outline"
                  aria-pressed={overlayScale === scale}
                  onclick={() => selectOverlayScale(scale)}>{scale}%</Button
                >
              {/each}
            </div>
            <div
              role="group"
              aria-label={uiTranslate("app.timelineDensity")}
              class="flex flex-wrap gap-2"
            >
              <Button
                variant="outline"
                aria-pressed={timelineDensity === "comfortable"}
                onclick={() => {
                  timelineDensity = "comfortable";
                  saveSettings();
                }}>{uiTranslate("app.timelineComfortable")}</Button
              >
              <Button
                variant="outline"
                aria-pressed={timelineDensity === "compact"}
                onclick={() => {
                  timelineDensity = "compact";
                  saveSettings();
                }}>{uiTranslate("app.timelineCompact")}</Button
              >
            </div>
            <div
              role="group"
              aria-label={uiTranslate("app.overlayStyle")}
              class="flex flex-wrap gap-2"
            >
              {#each ["light", "dark"] as style}
                <Button
                  variant="outline"
                  aria-pressed={overlayStyle === style}
                  onclick={() => {
                    overlayStyle = style === "dark" ? "dark" : "light";
                    saveSettings();
                  }}>{uiTranslate(`app.overlayStyle${style}`)}</Button
                >
              {/each}
            </div>
          </section>
        </TabsContent>
        <TabsContent value="audio" class="grid max-w-sm gap-2 pt-2">
          <label
            for="speechEnabled"
            class="flex items-center gap-2 rounded-md border px-3 py-2 text-sm"
          >
            <Switch
              id="speechEnabled"
              checked={speechEnabled}
              onCheckedChange={(checked) => {
                speechEnabled = checked;
                if (!checked) speech.cancel();
                speechFailed = false;
                saveSettings();
              }}
            />
            {uiTranslate("app.speechLabel")}
          </label>
          {#if speechFailed}<p role="status">{uiTranslate("app.speechFailed")}</p>{/if}
          <label
            for="soundEnabled"
            class="flex items-center gap-2 rounded-md border px-3 py-2 text-sm"
          >
            <Switch
              id="soundEnabled"
              checked={soundEnabled}
              onCheckedChange={(checked) => {
                soundEnabled = checked;
                if (!checked) sound.cancel();
                soundFailed = false;
                saveSettings();
              }}
            />
            {uiTranslate("app.soundLabel")}
          </label>
          {#if soundFailed}<p role="status">{uiTranslate("app.soundFailed")}</p>{/if}
        </TabsContent>
        <TabsContent value="language" class="space-y-3 pt-2">
          <div role="group" aria-label={uiTranslate("app.previewUiLanguage")} class="grid gap-2">
            <span>{uiTranslate("app.previewUiLanguage")}</span>
            <div class="flex flex-wrap gap-2">
              <Button
                variant="outline"
                aria-pressed={activeUiLanguage === "en"}
                onclick={() => {
                  uiLanguage = "en";
                  saveSettings();
                }}><span lang="en">English</span></Button
              >
              <Button
                variant="outline"
                aria-pressed={activeUiLanguage === "ko"}
                onclick={() => {
                  uiLanguage = "ko";
                  saveSettings();
                }}><span lang="ko">한국어</span></Button
              >
            </div>
          </div>
          <div
            role="group"
            aria-label={uiTranslate("app.previewContentLanguage")}
            class="grid gap-2"
          >
            <span>{uiTranslate("app.previewContentLanguage")}</span>
            <div class="flex flex-wrap gap-2">
              <Button
                variant="outline"
                aria-pressed={activeContentLanguage === "en"}
                onclick={() => {
                  contentLanguage = "en";
                  saveSettings();
                }}><span lang="en">English</span></Button
              >
              <Button
                variant="outline"
                aria-pressed={activeContentLanguage === "ko"}
                onclick={() => {
                  contentLanguage = "ko";
                  saveSettings();
                }}><span lang="ko">한국어</span></Button
              >
            </div>
          </div>
          <div role="group" aria-label={uiTranslate("app.logLanguage")} class="grid gap-2">
            <span>{uiTranslate("app.logLanguageCurrent", { language: logLanguageLabel })}</span>
            <p>{uiTranslate("app.logLanguageHelp")}</p>
            <div class="flex flex-wrap gap-2">
              <Button
                variant="outline"
                aria-pressed={logLanguage === "unknown"}
                onclick={() => selectLogLanguage("unknown")}
                >{uiTranslate("app.logLanguageUnknown")}</Button
              >
              <Button
                variant="outline"
                aria-pressed={logLanguage === "en"}
                onclick={() => selectLogLanguage("en")}><span lang="en">English</span></Button
              >
              <Button
                variant="outline"
                aria-pressed={logLanguage === "ko"}
                onclick={() => selectLogLanguage("ko")}><span lang="ko">한국어</span></Button
              >
            </div>
          </div>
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
          <section class="space-y-3" aria-labelledby="live-title">
            <h2 id="live-title" class="text-lg font-semibold">{uiTranslate("app.liveTitle")}</h2>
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
              <p role="status">{uiTranslate("app.liveWaiting")}</p>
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
          <PacketCapturePanel translate={uiTranslate} />
        </TabsContent>
      </Tabs>
    </TabsContent>
    <TabsContent value="info" class="min-w-0">
      {#if diagnosticHostInfo}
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
      {:else}
        <p role="status">{uiTranslate("diagnostics.pending")}</p>
      {/if}
    </TabsContent>
  </Tabs>
</main>
