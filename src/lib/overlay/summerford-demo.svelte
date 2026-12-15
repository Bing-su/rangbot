<script lang="ts">
  import { content } from "$src/engine/content";
  import { hostClient } from "$src/host/host-client";
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import { sound } from "$src/sound";
  import { speech } from "$src/speech";
  import Pause from "@lucide/svelte/icons/pause";
  import Play from "@lucide/svelte/icons/play";
  import RotateCcw from "@lucide/svelte/icons/rotate-ccw";
  import Timer from "@lucide/svelte/icons/timer";
  import type { TFunction } from "i18next";
  import { onMount } from "svelte";

  import type { OverlayFrame } from "./overlay-frame";
  import { type OverlayAppearance, type OverlayVisibility, overlayModel } from "./overlay-model";
  import OverlayPreview from "./overlay-preview.svelte";
  import { summerfordDemo } from "./summerford-demo";
  import { visibleAlerts } from "./visible-alerts";

  const {
    uiTranslate,
    uiLanguage,
    contentLanguage,
    appearance,
    visibility,
    speechEnabled,
    soundEnabled,
    onFrame,
    onReleaseFailed,
  }: {
    uiTranslate: TFunction;
    uiLanguage: string;
    contentLanguage: string;
    appearance: OverlayAppearance;
    visibility: OverlayVisibility;
    speechEnabled: boolean;
    soundEnabled: boolean;
    onFrame: (frame: OverlayFrame | undefined) => void;
    onReleaseFailed: () => void;
  } = $props();
  let scene: (typeof summerfordDemo.scenes)[number] = $state("automatic"),
    running = $state(false),
    enabled = $state(false),
    failed = $state(false),
    elapsedMs = $state(0),
    frame: OverlayFrame | undefined = $state(),
    demo = summerfordDemo.create("automatic"),
    catalog: Awaited<ReturnType<typeof content.createI18n>> | undefined = $state(),
    lastAt = 0,
    runId = 0,
    leaseAt = -Infinity;

  const playbackState = $derived.by(() => {
      if (!enabled) {
        return "ready";
      }
      if (running) {
        return "playing";
      }
      return elapsedMs === summerfordDemo.durationMs ? "completed" : "paused";
    }),
    stage = $derived.by(() => {
      if (elapsedMs < 3000) {
        return "ready";
      }
      if (elapsedMs < 10_000) {
        return "opening";
      }
      if (elapsedMs < 17_000) {
        return "cycle";
      }
      return "finish";
    }),
    diagramGuidance = $derived.by(() => {
      const instructions =
        frame === undefined
          ? []
          : visibleAlerts(frame).filter(({ instruction }) => instruction !== undefined);
      return [...new Set(instructions.map(({ text }) => text))].join(" · ");
    });

  function formatClock(timeMs: number) {
    const seconds = Math.floor(timeMs / 1000);
    const minutes = Math.floor(seconds / 60)
      .toString()
      .padStart(2, "0");
    return `${minutes}:${(seconds % 60).toString().padStart(2, "0")}`;
  }

  const update = (announce: boolean) => {
      if (catalog === undefined) {
        return;
      }
      const currentCatalog = catalog,
        result = demo.advance(elapsedMs),
        model = overlayModel.create(
          result.state,
          result.alerts,
          {
            uiLanguage,
            contentLanguage,
            translate: uiTranslate,
            numbers: new Intl.NumberFormat(uiLanguage),
            contentFor: () => currentCatalog,
          },
          {
            ...appearance,
            ...visibility,
            alertDurationMs: 4000,
          },
        );
      frame = {
        ...model.frame,
        timelineKey:
          model.frame.timelineKey === undefined
            ? undefined
            : `training:${runId}:${model.frame.timelineKey}`,
        playback: { sampledAtMs: lastAt, positionMs: elapsedMs, playing: running },
      };
      onFrame(frame);
      if (!announce) {
        return;
      }
      const announcements = result.announcements.filter(
        (alert) => elapsedMs - alert.dueMs < (alert.durationMs ?? 4000),
      );
      for (const alert of announcements) {
        if (speechEnabled && alert.speechKey !== undefined) {
          const translated = content.translate(catalog, alert.speechKey, {
            language: contentLanguage,
            values: alert.values,
          });
          if (translated.kind === "missing") {
            failed = true;
          } else {
            speech.speak(translated.text, translated.language, {
              owner: "summerford-demo",
              expiresAt: performance.now() + (alert.durationMs ?? 4000) - (elapsedMs - alert.dueMs),
              onError: () => {
                failed = true;
              },
            });
          }
        }
      }
      if (soundEnabled) {
        const selected = sound.selectAlert(announcements);
        if (selected !== undefined) {
          sound
            .play(
              selected.cue,
              () => {
                failed = true;
              },
              "summerford-demo",
            )
            .catch(() => {
              failed = true;
            });
        }
      }
    },
    renewPreview = (now: number) => {
      // A standalone browser can play the local demo without a host.
      if (leaseAt === -Infinity && !hostClient.canPost()) {
        return;
      }
      const timeline = hostClient.previewSurface("timeline");
      const alerts = hostClient.previewSurface("alerts");
      leaseAt = now;
      if (!timeline || !alerts) {
        failed = true;
      }
    },
    restart = (selected: typeof scene) => {
      scene = selected;
      runId += 1;
      speech.cancel();
      sound.cancel();
      demo = summerfordDemo.create(scene);
      elapsedMs = summerfordDemo.checkpoints[scene];
      enabled = true;
      running = true;
      failed = false;
      lastAt = performance.now();
      update(false);
      // Acquire both windows before the first frame can reach the native renderer.
      renewPreview(lastAt);
    },
    stop = () => {
      if (!enabled) {
        return;
      }
      running = false;
      enabled = false;
      frame = undefined;
      onFrame(undefined);
      speech.cancelOwner("summerford-demo");
      sound.cancelOwner("summerford-demo");
      if (leaseAt !== -Infinity) {
        const timeline = hostClient.clearOverlays("timeline");
        const alerts = hostClient.clearOverlays("alerts");
        leaseAt = -Infinity;
        if (timeline !== true || alerts !== true) {
          failed = true;
          onReleaseFailed();
        }
      }
    };
  onMount(() => {
    let disposed = false;
    const stopPreview = hostClient.listenSurfacePreview((_surface, ok) => {
      if (enabled && !ok) {
        failed = true;
      }
    });
    content
      .createI18n("en", demo.registered.catalogs)
      .then((value) => {
        if (!disposed) {
          catalog = value;
        }
        return undefined;
      })
      .catch(() => {
        failed = true;
      });
    const timer = setInterval(() => {
      const now = performance.now();
      if (enabled) {
        if (now - leaseAt >= 2000) {
          renewPreview(now);
        }
        const wasRunning = running;
        if (wasRunning) {
          elapsedMs = Math.min(summerfordDemo.durationMs, elapsedMs + Math.round(now - lastAt));
        }
        lastAt = now;
        if (elapsedMs === summerfordDemo.durationMs) {
          running = false;
        }
        update(wasRunning);
      }
      lastAt = now;
    }, 100);
    return () => {
      disposed = true;
      clearInterval(timer);
      stopPreview();
      stop();
    };
  });
</script>

<section class="space-y-3 border-t pt-4" aria-label={uiTranslate("training.title")}>
  <h2 class="text-sm font-medium">{uiTranslate("training.title")}</h2>
  <p class="text-sm text-muted-foreground">{uiTranslate("training.help")}</p>
  <div class="flex flex-wrap items-center gap-x-4 gap-y-1 text-sm">
    <div class="flex flex-wrap items-center gap-x-4 gap-y-1" role="status">
      <span>{uiTranslate(`training.state.${playbackState}`)}</span>
      {#if enabled}
        <strong>{uiTranslate("training.active")}</strong>
        <span>{uiTranslate(`training.stage.${stage}`)}</span>
      {/if}
    </div>
    <span class="inline-flex items-center gap-1.5 tabular-nums">
      <Timer class="size-4" aria-hidden="true" />
      {formatClock(elapsedMs)} / {formatClock(summerfordDemo.durationMs)}
    </span>
  </div>
  <div
    class="grid max-w-4xl grid-cols-1 gap-1 rounded-lg border bg-muted/50 p-1 sm:grid-cols-3 xl:grid-cols-6"
    role="group"
    aria-label={uiTranslate("training.scenes")}
  >
    {#each summerfordDemo.scenes as value}
      <Button
        variant={scene === value ? "secondary" : "ghost"}
        class="w-full"
        disabled={catalog === undefined}
        aria-pressed={scene === value}
        onclick={() => restart(value)}>{uiTranslate(`training.scene.${value}`)}</Button
      >
    {/each}
  </div>
  <div class="flex max-w-4xl flex-wrap items-center gap-3">
    <div class="flex flex-wrap gap-2">
      <Button
        size="icon"
        title={uiTranslate(running ? "training.pause" : "training.play")}
        aria-label={uiTranslate(running ? "training.pause" : "training.play")}
        disabled={catalog === undefined}
        onclick={() => {
          if (!enabled || elapsedMs === summerfordDemo.durationMs) restart(scene);
          else {
            const now = performance.now();
            const wasRunning = running;
            if (wasRunning) {
              elapsedMs = Math.min(summerfordDemo.durationMs, elapsedMs + Math.round(now - lastAt));
            }
            running = !running;
            lastAt = now;
            update(wasRunning);
          }
        }}
        >{#if running}<Pause aria-hidden="true" />{:else}<Play aria-hidden="true" />{/if}</Button
      >
      <Button
        size="icon"
        variant="outline"
        title={uiTranslate("training.restart")}
        aria-label={uiTranslate("training.restart")}
        disabled={catalog === undefined}
        onclick={() => restart(scene)}><RotateCcw aria-hidden="true" /></Button
      >
      <Button class="min-w-32" variant="outline" disabled={!enabled} onclick={stop}
        >{uiTranslate("training.stop")}</Button
      >
    </div>
  </div>
  {#if frame !== undefined}
    <div class="flex flex-wrap items-start gap-3">
      <OverlayPreview
        label={uiTranslate("overlay.timelineLabel")}
        errorText={uiTranslate("overlay.previewFailed")}
        presentation={frame}
      />
      <OverlayPreview
        label={uiTranslate("overlay.alerts")}
        errorText={uiTranslate("overlay.previewFailed")}
        presentation={frame}
        surface="alerts"
      />
    </div>
  {/if}
  <p
    class="sr-only"
    role="status"
    aria-label={uiTranslate("training.scene.diagrams")}
    lang={contentLanguage}
  >
    {diagramGuidance}
  </p>
  {#if failed}<p role="alert">{uiTranslate("training.failed")}</p>{/if}
</section>
