<script lang="ts">
  import { type OverlayAppearance, overlayModel } from "$src/lib/overlay/overlay-model";
  import OverlayPreview from "$src/lib/overlay/overlay-preview.svelte";
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import { Slider } from "$src/lib/shadcn/components/ui/slider";
  import Pause from "@lucide/svelte/icons/pause";
  import Play from "@lucide/svelte/icons/play";
  import RotateCcw from "@lucide/svelte/icons/rotate-ccw";
  import type { TFunction, i18n } from "i18next";
  import { onDestroy, untrack } from "svelte";

  import type { ReplayTimeline } from "./replay-timeline";

  const {
    timeline,
    appearance,
    contentLanguage,
    uiLanguage,
    catalogs,
    translate,
  }: {
    timeline: ReplayTimeline;
    appearance: OverlayAppearance;
    contentLanguage: string;
    uiLanguage: string;
    catalogs: ReadonlyMap<string, i18n>;
    translate: TFunction;
  } = $props();

  const cursor = untrack(() => timeline.createCursor());
  const initialPosition = untrack(() => timeline.firstTimelineMs);
  let position = $state(initialPosition);
  let routed = $state.raw(cursor.seek(initialPosition));
  let playing = $state(false),
    sampledAtMs = $state(0),
    seekRevision = $state(0);
  let startPositionMs = 0,
    startWallMs = 0;
  let timer: ReturnType<typeof setTimeout> | undefined;
  const numbers = $derived(new Intl.NumberFormat(uiLanguage));

  function contentFor(id: string | undefined): i18n {
    const catalog = catalogs.get(id ?? "");
    if (catalog === undefined) {
      throw new Error("Replay timeline content has no catalog");
    }
    return catalog;
  }

  const frame = $derived(
    overlayModel.create(
      routed,
      [],
      {
        contentFor,
        uiLanguage,
        contentLanguage,
        translate,
        numbers,
      },
      {
        ...appearance,
        timelineAtMs: position,
        overlayTimeline: true,
        overlayAlerts: false,
        alertDurationMs: 0,
      },
    ).frame,
  );
  const presentation = $derived({
    ...frame,
    timelineKey:
      frame.timelineKey === undefined ? undefined : `replay:${seekRevision}:${frame.timelineKey}`,
    playback: { playing, sampledAtMs, positionMs: position },
  });

  function show(atMs: number, now: number) {
    position = atMs;
    routed = cursor.seek(atMs);
    sampledAtMs = now;
  }

  function pause() {
    clearTimeout(timer);
    playing = false;
  }

  function seek(atMs: number) {
    pause();
    seekRevision += 1;
    show(atMs, performance.now());
  }

  function advance() {
    clearTimeout(timer);
    const now = performance.now();
    const at = Math.min(timeline.endMs, startPositionMs + Math.floor(now - startWallMs));
    show(at, now);
    if (at === timeline.endMs) {
      pause();
      return;
    }
    const nextInput = cursor.nextInputMs() ?? timeline.endMs;
    // Keep the slider responsive between inputs and schedule state changes at their recorded time.
    timer = setTimeout(advance, Math.max(1, Math.min(100, nextInput - at)));
  }

  function togglePlayback() {
    if (playing) {
      advance();
      pause();
      return;
    }
    if (position === timeline.endMs) {
      seek(timeline.firstTimelineMs);
    }
    startPositionMs = position;
    startWallMs = performance.now();
    playing = true;
    advance();
  }

  function formatTime(ms: number) {
    const minutes = Math.floor(ms / 60_000)
      .toString()
      .padStart(2, "0");
    const seconds = Math.floor((ms % 60_000) / 1000)
      .toString()
      .padStart(2, "0");
    return `${minutes}:${seconds}.${Math.floor(ms / 100) % 10}`;
  }

  onDestroy(pause);
</script>

<section aria-labelledby="replay-timeline-title" class="min-w-0 space-y-3 border-y py-3">
  <h3 id="replay-timeline-title" class="font-semibold">{translate("replay.timeline.title")}</h3>
  <div class="flex flex-wrap items-center gap-2">
    <Button
      variant="outline"
      size="sm"
      onclick={togglePlayback}
      disabled={timeline.firstTimelineMs >= timeline.endMs}
    >
      {#if playing}<Pause aria-hidden="true" />{translate("replay.timeline.pause")}
      {:else}<Play aria-hidden="true" />{translate("replay.timeline.play")}{/if}
    </Button>
    <Button variant="outline" size="sm" onclick={() => seek(timeline.firstTimelineMs)}>
      <RotateCcw aria-hidden="true" />{translate("replay.timeline.restart")}
    </Button>
    <span class="text-muted-foreground tabular-nums"
      >{formatTime(position)} / {formatTime(timeline.endMs)}</span
    >
  </div>
  {#if timeline.startMs < timeline.endMs}
    <Slider
      type="single"
      min={timeline.startMs}
      max={timeline.endMs}
      value={position}
      step={1}
      aria-label={translate("replay.timeline.position")}
      onValueChange={seek}
      thumbPositioning="exact"
      class="mx-2 h-6 w-auto"
    />
  {/if}
  {#if frame.title !== undefined || frame.timeline.length > 0}
    <OverlayPreview
      errorText={translate("replay.timeline.renderFailed")}
      label={translate("replay.timeline.preview")}
      {presentation}
    />
  {:else}
    <p class="text-muted-foreground">{translate("replay.timeline.noTimeline")}</p>
  {/if}
</section>
