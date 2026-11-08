<script lang="ts">
  import { content } from "$src/engine/content";
  import { hostClient } from "$src/host/host-client";
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import { sound } from "$src/sound";
  import { speech } from "$src/speech";
  import type { SpeechStatus } from "$src/speech";
  import type { TFunction } from "i18next";
  import { onMount } from "svelte";

  import type { OverlayFrame } from "./overlay-frame";
  import { overlayModel } from "./overlay-model";
  import OverlayPreview from "./overlay-preview.svelte";
  import { summerfordDemo } from "./summerford-demo";

  const {
    uiTranslate,
    uiLanguage,
    contentLanguage,
    surfaceSizes,
    opacity,
    scale,
    style,
    density,
    speechEnabled,
    soundEnabled,
    overlayTimeline,
    overlayAlerts,
    onFrame,
    onSpeechStatus,
  }: {
    uiTranslate: TFunction;
    uiLanguage: string;
    contentLanguage: string;
    surfaceSizes: OverlayFrame["surfaceSizes"];
    opacity: OverlayFrame["surfaceOpacity"];
    scale: number;
    style: OverlayFrame["style"];
    density: OverlayFrame["timelineDensity"];
    speechEnabled: boolean;
    soundEnabled: boolean;
    overlayTimeline: boolean;
    overlayAlerts: boolean;
    onFrame: (frame: OverlayFrame | undefined) => void;
    onSpeechStatus: (status: SpeechStatus) => void;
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
    });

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
            overlayTimeline,
            overlayAlerts,
            alertDurationMs: 4000,
            scale,
            style,
            timelineDensity: density,
            surfaceSizes,
            surfaceOpacity: opacity,
          },
        );
      frame = model.frame;
      onFrame(frame);
      if (!announce) {
        return;
      }
      for (const alert of result.announcements) {
        const remaining = (alert.durationMs ?? 4000) - (elapsedMs - alert.dueMs);
        if (remaining <= 0) {
          continue;
        }
        if (speechEnabled && alert.speechKey !== undefined) {
          const translated = content.translate(catalog, alert.speechKey, {
            language: contentLanguage,
            values: alert.values,
          });
          if (translated.kind === "missing") {
            failed = true;
            continue;
          }
          speech.speak(translated.text, translated.language, {
            owner: "summerford-demo",
            expiresAt: performance.now() + remaining,
            onStatus: onSpeechStatus,
            onError: () => {
              failed = true;
            },
          });
        }
        if (soundEnabled && alert.sound !== undefined) {
          sound
            .play(
              alert.sound,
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
    restart = (selected: typeof scene) => {
      scene = selected;
      speech.cancel();
      sound.cancel();
      demo = summerfordDemo.create(scene);
      elapsedMs = summerfordDemo.checkpoints[scene];
      enabled = true;
      running = true;
      failed = false;
      leaseAt = -Infinity;
      lastAt = performance.now();
      update(false);
    },
    stop = () => {
      running = false;
      enabled = false;
      frame = undefined;
      onFrame(undefined);
      speech.cancelOwner("summerford-demo");
      sound.cancelOwner("summerford-demo");
      hostClient.clearOverlays("timeline");
      hostClient.clearOverlays("alerts");
    };
  onMount(() => {
    let disposed = false;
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
          hostClient.previewSurface("timeline");
          hostClient.previewSurface("alerts");
          leaseAt = now;
        }
        if (running) {
          elapsedMs = Math.min(summerfordDemo.durationMs, elapsedMs + Math.round(now - lastAt));
        }
        update(running);
        if (elapsedMs === summerfordDemo.durationMs) {
          running = false;
        }
      }
      lastAt = now;
    }, 100);
    return () => {
      disposed = true;
      clearInterval(timer);
      stop();
    };
  });
</script>

<section class="space-y-3 border-t pt-4" aria-label={uiTranslate("app.demoTitle")}>
  <h2 class="text-sm font-medium">{uiTranslate("app.demoTitle")}</h2>
  <p class="text-sm text-muted-foreground">{uiTranslate("app.demoHelp")}</p>
  <div class="flex flex-wrap items-center gap-x-4 gap-y-1 text-sm">
    <div class="flex flex-wrap items-center gap-x-4 gap-y-1" role="status">
      <span>{uiTranslate(`app.demoState.${playbackState}`)}</span>
      {#if enabled}
        <strong>{uiTranslate("app.demoActive")}</strong>
        <span>{uiTranslate(`app.demoStage.${stage}`)}</span>
      {/if}
    </div>
    <span class="tabular-nums"
      >{uiTranslate("app.demoElapsed", {
        seconds: (elapsedMs / 1000).toFixed(1),
        total: summerfordDemo.durationMs / 1000,
      })}</span
    >
  </div>
  <div
    class="grid max-w-4xl grid-cols-1 gap-1 rounded-lg border bg-muted/50 p-1 sm:grid-cols-3 xl:grid-cols-5"
    role="group"
    aria-label={uiTranslate("app.demoScenes")}
  >
    {#each summerfordDemo.scenes as value}
      <Button
        variant={scene === value ? "secondary" : "ghost"}
        class="w-full"
        disabled={catalog === undefined}
        aria-pressed={scene === value}
        onclick={() => restart(value)}>{uiTranslate(`app.demoScene.${value}`)}</Button
      >
    {/each}
  </div>
  <div class="flex max-w-4xl flex-wrap items-center gap-3">
    <div class="grid w-full grid-cols-1 gap-2 sm:w-auto sm:grid-cols-3">
      <Button
        class="min-w-32"
        disabled={catalog === undefined}
        onclick={() => {
          if (!enabled || elapsedMs === summerfordDemo.durationMs) restart(scene);
          else {
            running = !running;
            lastAt = performance.now();
          }
        }}>{uiTranslate(running ? "app.demoPause" : "app.demoStart")}</Button
      >
      <Button
        class="min-w-32"
        variant="outline"
        disabled={catalog === undefined}
        onclick={() => restart(scene)}>{uiTranslate("app.demoRestart")}</Button
      >
      <Button class="min-w-32" variant="outline" disabled={!enabled} onclick={stop}
        >{uiTranslate("app.demoStop")}</Button
      >
    </div>
  </div>
  {#if frame !== undefined}
    <div class="flex flex-wrap items-start gap-3">
      <OverlayPreview
        label={uiTranslate("app.overlayTimelineLabel")}
        errorText={uiTranslate("app.overlayPreviewFailed")}
        presentation={frame}
      />
      <OverlayPreview
        label={uiTranslate("app.overlayAlertsLabel")}
        errorText={uiTranslate("app.overlayPreviewFailed")}
        presentation={frame}
        surface="alerts"
      />
    </div>
  {/if}
  {#if failed}<p role="alert">{uiTranslate("app.demoFailed")}</p>{/if}
</section>
