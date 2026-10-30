<script lang="ts">
  import type { i18n as I18n } from "i18next";
  import { onMount } from "svelte";

  import e3n from "./engine/candidates/e3n";
  import content from "./engine/content";
  import example from "./engine/fixtures/example";
  import preview from "./engine/fixtures/preview";
  import inputAdapter from "./engine/input-adapter";
  import session from "./engine/session";
  import hostSpike from "./host-spike";
  import drawOverlay from "./lib/draw-overlay";
  import { Button } from "./lib/shadcn/components/ui/button";
  import TimelineList from "./lib/timeline-list.svelte";
  import VisualInstruction from "./lib/visual-instruction.svelte";

  let current = $state(preview.start()),
    activeAlert: (typeof current.session.alerts)[number] | undefined = $state(),
    finished = $state(false),
    liveState: ReturnType<typeof inputAdapter.create> | undefined = $state(),
    liveAlert: (typeof current.session.alerts)[number] | undefined = $state(),
    liveFailed = $state(false),
    overlayFailed = $state(false),
    uiLanguage: "en" | "ko" | undefined = $state(),
    contentLanguage: "en" | "ko" | undefined = $state(),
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
    alertExpiresAt = 0,
    timer: ReturnType<typeof globalThis.setInterval> | undefined = undefined,
    inputRevision = 0;

  const millisecondsPerSecond = 1000,
    emptyCount = 0,
    tickIntervalMs = 250,
    alertDurationMs = 4000,
    inputTimeoutMs = 3000,
    timelineLimit = 6,
    {
      contentI18n,
      i18n,
      liveI18n,
      liveEncounter = e3n,
      liveDescriptionKey = "app.liveDescription",
    }: {
      contentI18n: I18n;
      i18n: I18n;
      liveI18n: I18n;
      liveEncounter?: unknown;
      liveDescriptionKey?: string;
    } = $props(),
    activeUiLanguage = $derived(uiLanguage ?? i18n.language),
    activeContentLanguage = $derived(contentLanguage ?? contentI18n.language),
    uiTranslate = $derived(i18n.getFixedT(activeUiLanguage)),
    messageText = (key: string) => {
      const message = content.translate(contentI18n, key, { language: activeContentLanguage });
      if (message.kind === "translated") {
        return { label: message.text, lang: message.language };
      }
      return { label: uiTranslate("app.missingTranslation", { key }), lang: activeUiLanguage };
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
        [alert] = next.session.alerts;
      if (alert !== undefined && elapsedMs - alert.dueMs < alertDurationMs) {
        activeAlert = alert;
        alertExpiresAt = alert.dueMs + alertDurationMs;
      } else if (elapsedMs >= alertExpiresAt) {
        activeAlert = undefined;
      }
      current = next;
      if (
        session.upcoming(next.session, example.entries.length).length === emptyCount &&
        next.session.pending.length === emptyCount &&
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
      }),
    ),
    liveTranslation = $derived(
      content.translate(liveI18n, liveAlert?.messageKey ?? "", { language: activeContentLanguage }),
    ),
    previewTimeline = $derived.by(() =>
      session.upcoming(current.session, example.entries.length).map((entry) => {
        const message = messageText(entry.id);
        return {
          label: message.label,
          lang: message.lang,
          remaining: uiTranslate("app.remaining", {
            seconds: Math.ceil(entry.remainingMs / millisecondsPerSecond),
          }),
        };
      }),
    );

  onMount(() => {
    const stopHost = hostSpike.listen((counts) => {
        hostCounts = counts;
      }),
      stopOverlay = hostSpike.listenOverlay((ok) => {
        overlayFailed = !ok;
      }),
      // The input lifecycle must fail closed for every validation and ordering failure.
      // oxlint-disable-next-line max-statements
      stopInput = hostSpike.listenInput((event) => {
        inputRevision++;
        if (event === "invalid") {
          liveState = undefined;
          liveAlert = undefined;
          liveFailed = true;
          return;
        }
        if (event.kind === "inputStarted") {
          lastInputAt = performance.now();
          liveState = inputAdapter.create(liveEncounter, event.sourceId);
          liveAlert = undefined;
          liveFailed = false;
          return;
        }
        if (liveState === undefined || event.sourceId !== liveState.sourceId) {
          return;
        }
        try {
          const previousZone = liveState.session.zoneId,
            next = inputAdapter.step(liveState, event),
            [alert] = next.state.session.alerts;
          if (
            next.outcome === "discontinuity" ||
            event.kind === "sourceLost" ||
            event.kind === "reset" ||
            previousZone !== next.state.session.zoneId
          ) {
            liveAlert = undefined;
          }
          if (alert !== undefined && event.elapsedMs - alert.dueMs < alertDurationMs) {
            liveAlert = alert;
          } else if (
            liveAlert !== undefined &&
            event.elapsedMs - liveAlert.dueMs >= alertDurationMs
          ) {
            liveAlert = undefined;
          }
          liveState = next.state;
          lastInputAt = performance.now();
        } catch {
          liveState = undefined;
          liveAlert = undefined;
          liveFailed = true;
        }
      }),
      watchdog = globalThis.setInterval(() => {
        if (liveState !== undefined && performance.now() - lastInputAt > inputTimeoutMs) {
          liveState = undefined;
          liveAlert = undefined;
          liveFailed = true;
        }
      }, tickIntervalMs);
    restart();
    return () => {
      if (timer !== undefined) {
        globalThis.clearInterval(timer);
        timer = undefined;
      }
      stopHost();
      stopInput();
      stopOverlay();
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
      alert = liveAlert,
      revision = inputRevision;
    let cancelled = false,
      frame: Parameters<typeof hostSpike.sendOverlay>[typeof emptyCount] = undefined;
    try {
      if (state !== undefined && state.session.sequence !== undefined) {
        const upcoming = session.upcoming(state.session, timelineLimit),
          entries = upcoming.map((entry) => {
            const translated = content.translate(liveI18n, entry.id, {
              language: activeContentLanguage,
            });
            let label = uiTranslate("app.missingTranslation", { key: entry.id });
            if (translated.kind === "translated") {
              label = translated.text;
            }
            return {
              label,
              remaining: uiTranslate("app.remaining", {
                seconds: Math.ceil(entry.remainingMs / millisecondsPerSecond),
              }),
            };
          });
        let image: string | undefined = undefined,
          expiresMs: number | undefined = undefined,
          displayAlert:
            | { instruction: NonNullable<typeof alert>["instruction"]; text: string }
            | undefined = undefined;
        if (alert !== undefined) {
          let text = uiTranslate("app.missingTranslation", { key: alert.messageKey });
          if (liveTranslation.kind === "translated") {
            ({ text } = liveTranslation);
          }
          displayAlert = { instruction: alert.instruction, text };
        }
        if (entries.length > emptyCount || displayAlert !== undefined) {
          const canvas = document.createElement("canvas"),
            drawing = drawOverlay(canvas, {
              alert: displayAlert,
              northLabel: uiTranslate("app.north"),
              timeline: entries,
            });
          expiresMs = state.session.elapsedMs + inputTimeoutMs;
          if (alert !== undefined) {
            expiresMs = Math.min(expiresMs, alert.dueMs + alertDurationMs);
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
                  overlayFailed = true;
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
        overlayFailed = true;
      }
    } catch {
      hostSpike.sendOverlay(undefined);
      overlayFailed = true;
    }
    return () => {
      cancelled = true;
    };
  });
</script>

<main class="mx-auto max-w-4xl space-y-8 p-6">
  <h1 class="text-2xl font-semibold">cactbot3</h1>
  <p>{uiTranslate("app.status")}</p>
  {#if hostCounts}
    <p>{uiTranslate("app.hostCounts", hostCounts)}</p>
    {#if hostCounts.shapes}
      <p>{uiTranslate("app.hostShapes", hostCounts.shapes)}</p>
    {/if}
  {:else}
    <p>{uiTranslate("app.hostWaiting")}</p>
  {/if}
  <section class="space-y-3" aria-labelledby="live-title">
    <h2 id="live-title" class="text-lg font-semibold">{uiTranslate("app.liveTitle")}</h2>
    <p>{uiTranslate(liveDescriptionKey)}</p>
    {#if overlayFailed}
      <p role="status">{uiTranslate("app.overlayFailed")}</p>
    {/if}
    {#if liveFailed}
      <p role="status">{uiTranslate("app.liveFailed")}</p>
    {:else if liveAlert}
      {#if liveTranslation.kind === "translated"}
        <p role="status" lang={liveTranslation.language}>{liveTranslation.text}</p>
      {:else}
        <p role="status">{uiTranslate("app.missingTranslation", { key: liveAlert.messageKey })}</p>
      {/if}
    {:else if liveState && liveState.session.zoneId === undefined}
      <p role="status">{uiTranslate("app.liveZoneWaiting")}</p>
    {:else if liveState}
      <p role="status">{uiTranslate("app.liveReady")}</p>
    {:else}
      <p role="status">{uiTranslate("app.liveWaiting")}</p>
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
          }}><span lang="en">English</span></Button
        >
        <Button
          variant="outline"
          class="aria-pressed:border-slate-900 aria-pressed:bg-slate-900 aria-pressed:text-white"
          aria-pressed={activeUiLanguage === "ko"}
          onclick={() => {
            uiLanguage = "ko";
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
          }}><span lang="en">English</span></Button
        >
        <Button
          variant="outline"
          class="aria-pressed:border-slate-900 aria-pressed:bg-slate-900 aria-pressed:text-white"
          aria-pressed={activeContentLanguage === "ko"}
          onclick={() => {
            contentLanguage = "ko";
          }}><span lang="ko">한국어</span></Button
        >
      </div>
    </div>
  </section>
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
