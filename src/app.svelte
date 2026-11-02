<script lang="ts">
  import type { i18n as I18n } from "i18next";
  import { onMount } from "svelte";

  import summerford from "./content/encounters/00-misc/summerford-test";
  import example from "./content/encounters/00-misc/synthetic-example/encounter";
  import preview from "./content/encounters/00-misc/synthetic-example/preview";
  import e3n from "./content/encounters/05-shadowbringers/raids/e3n";
  import diagnostics from "./diagnostics";
  import chatRules from "./engine/chat-rules";
  import content from "./engine/content";
  import encounterRouter from "./engine/encounter-router";
  import inputAdapter from "./engine/input-adapter";
  import session from "./engine/session";
  import hostSpike from "./host-spike";
  import drawOverlay from "./lib/draw-overlay";
  import OverlayPreview from "./lib/overlay-preview.svelte";
  import { Button } from "./lib/shadcn/components/ui/button";
  import { Input } from "./lib/shadcn/components/ui/input";
  import TimelineList from "./lib/timeline-list.svelte";
  import TimelineStudy from "./lib/timeline-study.svelte";
  import VisualInstruction from "./lib/visual-instruction.svelte";
  import scaleDefinition from "./overlay-scale";
  import settingsStore from "./settings-store";
  import sound from "./sound";
  import speech from "./speech";
  import triggerOptionsSchema from "./trigger-options";

  let current = $state(preview.start()),
    activeAlert: (typeof current.session.alerts)[number] | undefined = $state(),
    finished = $state(false),
    liveState: ReturnType<typeof encounterRouter.create> | undefined = $state(),
    liveAlerts: typeof current.session.alerts = $state([]),
    liveFailed = $state(false),
    diagnosticEntries: ReturnType<typeof diagnostics.append> = $state([]),
    recentAlerts: ReturnType<typeof diagnostics.appendAlert> = $state([]),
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
          shapes?:
            | { networkCast: number; networkZone: number; parsedCast: number; parsedZone: number }
            | undefined;
        }
      | undefined = $state(),
    startedAt = 0,
    lastInputAt = 0,
    settingsWritable = false,
    alertExpiresAt = 0,
    timer: ReturnType<typeof globalThis.setInterval> | undefined = undefined,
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
      contentI18n,
      i18n,
      liveI18n,
      liveEncounter = e3n.encounter,
      liveDescriptionKey = "app.liveDescription",
      liveAlternatives = [],
      timelineCatalog,
    }: {
      contentI18n: I18n;
      i18n: I18n;
      liveI18n: I18n;
      liveEncounter?: unknown;
      liveDescriptionKey?: string;
      liveAlternatives?: { id: string; encounter: unknown; i18n: I18n; descriptionKey: string }[];
      timelineCatalog?: I18n;
    } = $props(),
    primaryLiveContent = $derived({
      descriptionKey: liveDescriptionKey,
      encounter: liveEncounter,
      i18n: liveI18n,
      id: "primary",
    }),
    liveContents = $derived([primaryLiveContent, ...liveAlternatives]),
    activeLiveContent = $derived(
      liveContents.find((entry) => entry.id === liveState?.selectedId) ?? primaryLiveContent,
    ),
    activeUiLanguage = $derived(uiLanguage ?? i18n.language),
    activeContentLanguage = $derived(contentLanguage ?? contentI18n.language),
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
    updateTestOption = (value: string) => {
      const parsed = triggerOptionsSchema.safeParse({
        ...triggerOptions,
        "summerford.testTriggerOutput": value,
      });
      if (!parsed.success) {
        failSettings();
        return;
      }
      triggerOptions = parsed.data;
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
    speakAlert = (alert: (typeof current.session.alerts)[number], elapsedMs: number) => {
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
      speech.speak(translation.text, translation.language, failSpeech);
    },
    messageText = (key: string) => {
      const message = content.translate(contentI18n, key, { language: activeContentLanguage });
      if (message.kind === "translated") {
        return { label: message.text, lang: message.language };
      }
      return { label: uiTranslate("app.missingTranslation", { key }), lang: activeUiLanguage };
    },
    liveMessage = ({ alert, translation }: (typeof liveTranslations)[number]) => {
      let text = uiTranslate("app.missingTranslation", { key: alert.messageKey });
      if (translation.kind === "translated") {
        ({ text } = translation);
      }
      return { instruction: alert.instruction, severity: alert.severity, text };
    },
    restart = () => {
      current = preview.start();
      activeAlert = undefined;
      finished = false;
      startedAt = performance.now();
      if (timer === undefined) {
        timer = globalThis.setInterval(update, tickIntervalMs);
      }
    },
    update = () => {
      const elapsedMs = Math.floor(performance.now() - startedAt),
        next = preview.advance(current, elapsedMs),
        alert = next.session.alerts.find((item) => item.display !== false);
      if (alert !== undefined && elapsedMs - alert.dueMs < (alert.durationMs ?? alertDurationMs)) {
        activeAlert = alert;
        alertExpiresAt = alert.dueMs + (alert.durationMs ?? alertDurationMs);
      } else if (elapsedMs >= alertExpiresAt) {
        activeAlert = undefined;
      }
      current = next;
      if (
        session.upcoming(next.session, example.entries.length).length === emptyCount &&
        next.session.pending.length === emptyCount &&
        next.session.deferred.length === emptyCount &&
        activeAlert === undefined &&
        timer !== undefined
      ) {
        globalThis.clearInterval(timer);
        timer = undefined;
        finished = true;
      }
    },
    translation = $derived(
      content.translate(contentI18n, activeAlert?.messageKey ?? "", {
        language: activeContentLanguage,
        values: activeAlert?.values,
      }),
    ),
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
    previewTimeline = $derived.by(() =>
      session.upcoming(current.session, example.entries.length).map((entry) => {
        const message = messageText(entry.id);
        let { label, lang } = message;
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
      }),
    );

  onMount(() => {
    loadSettings();
    const stopHost = hostSpike.listen((counts) => {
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
        // The input lifecycle must fail closed for every validation and ordering failure.
        // oxlint-disable-next-line max-statements
        (event) => {
          inputRevision++;
          if (event === "invalid") {
            connectingSince = undefined;
            logDiagnostic("inputError");
            liveState = undefined;
            liveAlerts = [];
            speech.cancel();
            sound.cancel();
            liveFailed = true;
            return;
          }
          if (event.kind === "inputStarted") {
            connectingSince = undefined;
            logDiagnostic("connected");
            reconnectAfterTimeout = false;
            lastReconnectAttempt = undefined;
            lastInputAt = performance.now();
            try {
              liveState = encounterRouter.create(
                liveContents.map(({ id, encounter }) => ({ encounter, id })),
                event.sourceId,
                {
                  logLanguage,
                  options: triggerOptions,
                },
              );
            } catch {
              logDiagnostic("inputError");
              liveState = undefined;
              liveAlerts = [];
              speech.cancel();
              sound.cancel();
              liveFailed = true;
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
            return;
          }
          if (liveState === undefined || event.sourceId !== liveState.sourceId) {
            return;
          }
          try {
            const previousWatch = liveState.session.proximityWatch,
              next = encounterRouter.step(liveState, event),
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
            if (next.outcome === "discontinuity" || event.kind === "sourceLost") {
              logDiagnostic("inputLost");
            }
            if (timelineDiagnostics.some((item) => item.kind === "unresolved")) {
              logDiagnostic("timelineUnresolved");
            }
            if (timelineDiagnostics.some((item) => item.kind === "skipped")) {
              logDiagnostic("timelineSkipped");
            }
            liveAlerts = [
              ...liveAlerts,
              ...next.state.session.alerts.filter((alert) => alert.display !== false),
            ].filter(
              (alert) => event.elapsedMs - alert.dueMs < (alert.durationMs ?? alertDurationMs),
            );
            for (const alert of next.state.session.alerts) {
              if (event.elapsedMs - alert.dueMs >= (alert.durationMs ?? alertDurationMs)) {
                // Expired alerts were never delivered to the user.
                // oxlint-disable-next-line no-continue
                continue;
              }
              recentAlerts = diagnostics.appendAlert(recentAlerts, {
                display: alert.display !== false,
                key: alert.messageKey,
                severity: alert.severity,
                time: Date.now(),
              });
              speakAlert(alert, event.elapsedMs);
              if (soundEnabled && alert.sound !== undefined) {
                soundFailed = false;
                void sound.play(alert.sound, failSound);
              }
            }
            liveState = next.state;
            requestActiveProximity(next.state, event.elapsedMs);
            lastInputAt = performance.now();
          } catch {
            logDiagnostic("inputError");
            liveState = undefined;
            liveAlerts = [];
            speech.cancel();
            sound.cancel();
            liveFailed = true;
          }
        },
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
          liveState = undefined;
          liveAlerts = [];
          speech.cancel();
          sound.cancel();
          liveFailed = true;
        }
      }, tickIntervalMs);
    restart();
    // Clean up every subscription and output when the tab is destroyed.
    // oxlint-disable-next-line max-statements
    return () => {
      if (timer !== undefined) {
        globalThis.clearInterval(timer);
        timer = undefined;
      }
      stopHost();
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
  // oxlint-disable-next-line max-statements
  $effect(() => {
    const state = liveState,
      alerts = liveTranslations,
      revision = inputRevision;
    let cancelled = false,
      frame: Parameters<typeof hostSpike.sendOverlay>[typeof emptyCount] = undefined;
    try {
      if (state !== undefined && state.session.sequence !== undefined) {
        const entries = liveTimeline.filter(() => overlayTimeline);
        let image: string | undefined = undefined,
          expiresMs: number | undefined = undefined,
          displayAlerts = alerts.filter(() => overlayAlerts).map(liveMessage);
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
          if (overlayAlerts) {
            for (const { alert } of alerts) {
              expiresMs = Math.min(expiresMs, alert.dueMs + (alert.durationMs ?? alertDurationMs));
            }
          }
          // Capture this checkpoint before waiting for image decoding.
          // oxlint-disable-next-line one-var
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
          void deliver();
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

<main class="mx-auto max-w-4xl space-y-8 p-6">
  <h1 class="text-2xl font-semibold">cactbot3</h1>
  <p>{uiTranslate("app.status")}</p>
  {#if settingsFailed}<p role="status">{uiTranslate("app.settingsFailed")}</p>{/if}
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
  {:else}
    <p>{uiTranslate("app.hostWaiting")}</p>
  {/if}
  {#if positionRestoreFailed}<p role="status">{uiTranslate("app.positionRestoreFailed")}</p>{/if}
  {#if overlayScaleFailed}<p role="status">{uiTranslate("app.overlayScaleFailed")}</p>{/if}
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
    {#if activeLiveContent.encounter === summerford.encounter && (liveState === undefined || liveState.session.zoneId === undefined || liveState.selectedId !== undefined)}
      <label for="test-trigger-output">{uiTranslate("app.testConfigLabel")}</label>
      <Input
        id="test-trigger-output"
        maxlength={256}
        value={triggerOptions["summerford.testTriggerOutput"] ?? "Unset Option"}
        oninput={(event) => updateTestOption(event.currentTarget.value)}
      />
    {/if}
    {#if liveTimeline.length > 0}
      <TimelineList entries={liveTimeline} label={uiTranslate("app.liveTimeline")} />
    {/if}
    <div
      role="group"
      aria-label={uiTranslate("app.overlayVisibility")}
      class="flex flex-wrap gap-2"
    >
      <Button
        variant="outline"
        class="aria-pressed:bg-slate-900 aria-pressed:text-white"
        aria-pressed={overlayTimeline}
        onclick={() => {
          overlayTimeline = !overlayTimeline;
          saveSettings();
        }}
      >
        {uiTranslate("app.overlayTimelineLabel")}
      </Button>
      <Button
        variant="outline"
        class="aria-pressed:bg-slate-900 aria-pressed:text-white"
        aria-pressed={overlayAlerts}
        onclick={() => {
          overlayAlerts = !overlayAlerts;
          saveSettings();
        }}
      >
        {uiTranslate("app.overlayAlertsLabel")}
      </Button>
    </div>
    <div role="group" aria-label={uiTranslate("app.overlayScale")} class="flex flex-wrap gap-2">
      {#each overlayScales as scale}
        <Button
          variant="outline"
          class="aria-pressed:bg-slate-900 aria-pressed:text-white"
          aria-pressed={overlayScale === scale}
          onclick={() => selectOverlayScale(scale)}>{scale}%</Button
        >
      {/each}
    </div>
    <div role="group" aria-label={uiTranslate("app.timelineDensity")} class="flex flex-wrap gap-2">
      <Button
        variant="outline"
        class="aria-pressed:bg-slate-900 aria-pressed:text-white"
        aria-pressed={timelineDensity === "comfortable"}
        onclick={() => {
          timelineDensity = "comfortable";
          saveSettings();
        }}>{uiTranslate("app.timelineComfortable")}</Button
      >
      <Button
        variant="outline"
        class="aria-pressed:bg-slate-900 aria-pressed:text-white"
        aria-pressed={timelineDensity === "compact"}
        onclick={() => {
          timelineDensity = "compact";
          saveSettings();
        }}>{uiTranslate("app.timelineCompact")}</Button
      >
    </div>
    <div role="group" aria-label={uiTranslate("app.overlayStyle")} class="flex flex-wrap gap-2">
      {#each ["light", "dark"] as style}
        <Button
          variant="outline"
          class="aria-pressed:bg-slate-900 aria-pressed:text-white"
          aria-pressed={overlayStyle === style}
          onclick={() => {
            overlayStyle = style === "dark" ? "dark" : "light";
            saveSettings();
          }}>{uiTranslate(`app.overlayStyle${style}`)}</Button
        >
      {/each}
    </div>
    <p>{uiTranslate("app.overlayPreview")}</p>
    <OverlayPreview
      errorText={uiTranslate("app.overlayPreviewFailed")}
      label={uiTranslate("app.overlayPreview")}
      presentation={{
        alerts: overlayAlerts
          ? [{ instruction: example.triggers[0].instruction, text: messageText("move").label }]
          : [],
        northLabel: uiTranslate("app.north"),
        overflowLabel: (additional) => uiTranslate("app.moreAlerts", { additional }),
        scale: overlayScale,
        style: overlayStyle,
        timeline: example.entries
          .filter(() => overlayTimeline)
          .map((entry, index) => ({
            label: messageText(entry.id).label,
            remaining: timeNumbers.format((index + 1) * 5),
            remainingMs: (index + 1) * 5000,
          })),
        timelineDensity,
      }}
    />
    <Button
      aria-pressed={speechEnabled}
      onclick={() => {
        speechEnabled = !speechEnabled;
        if (!speechEnabled) speech.cancel();
        speechFailed = false;
        saveSettings();
      }}>{uiTranslate(speechEnabled ? "app.speechEnabled" : "app.speechDisabled")}</Button
    >
    {#if speechFailed}<p role="status">{uiTranslate("app.speechFailed")}</p>{/if}
    <Button
      aria-pressed={soundEnabled}
      onclick={() => {
        soundEnabled = !soundEnabled;
        if (!soundEnabled) sound.cancel();
        soundFailed = false;
        saveSettings();
      }}>{uiTranslate(soundEnabled ? "app.soundEnabled" : "app.soundDisabled")}</Button
    >
    {#if soundFailed}<p role="status">{uiTranslate("app.soundFailed")}</p>{/if}
    {#if overlayFailed}
      <p role="status">{uiTranslate("app.overlayFailed")}</p>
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
    {:else if liveState && liveState.selectedId === undefined}
      <p role="status">{uiTranslate("app.liveWrongZone")}</p>
    {:else if liveState}
      <p role="status">{uiTranslate("app.liveReady")}</p>
    {:else}
      <p role="status">{uiTranslate("app.liveWaiting")}</p>
    {/if}
  </section>
  <section class="space-y-3" aria-labelledby="recent-alerts-title">
    <h2 id="recent-alerts-title" class="text-lg font-semibold">
      {uiTranslate("app.recentAlerts")}
    </h2>
    {#if recentAlerts.length === 0}
      <p>{uiTranslate("app.recentAlertsEmpty")}</p>
    {:else}
      <ol class="max-h-64 space-y-1 overflow-y-auto" aria-label={uiTranslate("app.recentAlerts")}>
        {#each recentAlerts.slice().reverse() as alert}
          <li>
            <time datetime={new Date(alert.time).toISOString()}
              >{new Date(alert.time).toLocaleTimeString(activeUiLanguage)}</time
            >
            · {alert.key}
            {#if alert.severity}
              · {uiTranslate(`app.severity${alert.severity}`)}{/if}
            {#if !alert.display}
              · {uiTranslate("app.audioOnly")}{/if}
          </li>
        {/each}
      </ol>
    {/if}
  </section>
  <section class="space-y-3" aria-labelledby="diagnostics-title">
    <h2 id="diagnostics-title" class="text-lg font-semibold">
      {uiTranslate("app.diagnosticsTitle")}
    </h2>
    {#if diagnosticEntries.length === 0}
      <p>{uiTranslate("app.diagnosticsEmpty")}</p>
    {:else}
      <ol
        class="max-h-64 space-y-1 overflow-y-auto"
        aria-label={uiTranslate("app.diagnosticsTitle")}
      >
        {#each diagnosticEntries.slice().reverse() as entry}
          <li>
            <time datetime={new Date(entry.time).toISOString()}
              >{new Date(entry.time).toLocaleTimeString(activeUiLanguage)}</time
            >
            · {uiTranslate(`diagnostics.${entry.level}`)} · {uiTranslate(
              `diagnostics.${entry.kind}`,
            )}
          </li>
        {/each}
      </ol>
    {/if}
  </section>
  <Button onclick={restart}>{uiTranslate("app.restartPreview")}</Button>
  <section class="space-y-3" aria-label={uiTranslate("app.previewLanguageDescription")}>
    <p>{uiTranslate("app.previewLanguageDescription")}</p>
    <div role="group" aria-label={uiTranslate("app.previewUiLanguage")} class="grid gap-2">
      <span>{uiTranslate("app.previewUiLanguage")}</span>
      <div class="flex flex-wrap gap-2">
        <Button
          variant="outline"
          class="aria-pressed:border-slate-900 aria-pressed:bg-slate-900 aria-pressed:text-white"
          aria-pressed={activeUiLanguage === "en"}
          onclick={() => {
            uiLanguage = "en";
            saveSettings();
          }}><span lang="en">English</span></Button
        >
        <Button
          variant="outline"
          class="aria-pressed:border-slate-900 aria-pressed:bg-slate-900 aria-pressed:text-white"
          aria-pressed={activeUiLanguage === "ko"}
          onclick={() => {
            uiLanguage = "ko";
            saveSettings();
          }}><span lang="ko">한국어</span></Button
        >
      </div>
    </div>
    <div role="group" aria-label={uiTranslate("app.previewContentLanguage")} class="grid gap-2">
      <span>{uiTranslate("app.previewContentLanguage")}</span>
      <div class="flex flex-wrap gap-2">
        <Button
          variant="outline"
          class="aria-pressed:border-slate-900 aria-pressed:bg-slate-900 aria-pressed:text-white"
          aria-pressed={activeContentLanguage === "en"}
          onclick={() => {
            contentLanguage = "en";
            saveSettings();
          }}><span lang="en">English</span></Button
        >
        <Button
          variant="outline"
          class="aria-pressed:border-slate-900 aria-pressed:bg-slate-900 aria-pressed:text-white"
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
  </section>
  {#if timelineCatalog !== undefined}
    <section class="space-y-3" aria-labelledby="branch-preview-title">
      <h2 id="branch-preview-title" class="text-lg font-semibold">
        {uiTranslate("app.branchPreview")}
      </h2>
      <TimelineStudy
        catalog={timelineCatalog}
        language={activeContentLanguage}
        translate={uiTranslate}
      />
    </section>
  {/if}
  <section class="space-y-3" aria-labelledby="timeline-preview-title">
    <h2 id="timeline-preview-title" class="text-lg font-semibold">
      {uiTranslate("app.timelinePreview")}
    </h2>
    <p>{uiTranslate("app.previewDescription")}</p>
    <TimelineList entries={previewTimeline} label={uiTranslate("app.timelinePreview")} />
  </section>
  <section class="space-y-3" aria-labelledby="preview-title">
    <h2 id="preview-title" class="text-lg font-semibold">{uiTranslate("app.preview")}</h2>
    <p>{uiTranslate("app.previewDescription")}</p>
    {#if activeAlert}
      {#if translation.kind === "missing"}
        <p>{uiTranslate("app.missingTranslation", { key: activeAlert.messageKey })}</p>
      {:else if activeAlert.instruction}
        <VisualInstruction
          errorText={uiTranslate("app.instructionFailed")}
          instruction={activeAlert.instruction}
          lang={translation.language}
          northLabel={uiTranslate("app.north")}
          text={translation.text}
        />
      {:else}
        <p lang={translation.language}>{translation.text}</p>
      {/if}
    {:else}
      {#if finished}
        <p>{uiTranslate("app.previewFinished")}</p>
      {:else}
        <p>{uiTranslate("app.previewWaiting")}</p>
      {/if}
    {/if}
  </section>
</main>
