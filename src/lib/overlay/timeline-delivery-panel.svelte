<script lang="ts">
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import Activity from "@lucide/svelte/icons/activity";
  import type { TFunction } from "i18next";
  import { onDestroy } from "svelte";

  import type { TimelineDelivery } from "./timeline-delivery";

  const {
    measure,
    translate,
    language,
  }: {
    measure: (signal: AbortSignal) => Promise<TimelineDelivery | undefined>;
    translate: TFunction;
    language: string;
  } = $props();
  const lifetime = new AbortController();
  let status = $state<"idle" | "running" | "empty" | "complete">("idle");
  let result = $state<TimelineDelivery>();
  const numbers = $derived(new Intl.NumberFormat(language, { maximumFractionDigits: 1 }));
  onDestroy(() => lifetime.abort());

  async function start() {
    status = "running";
    result = undefined;
    const measured = await measure(lifetime.signal);
    if (!lifetime.signal.aborted) {
      result = measured;
      status = measured === undefined ? "empty" : "complete";
    }
  }
</script>

<section aria-label={translate("overlay.delivery.title")} class="space-y-2 border-t pt-3 text-sm">
  <Button variant="outline" size="sm" disabled={status === "running"} onclick={start}>
    <Activity aria-hidden="true" />{translate("overlay.delivery.measure")}
  </Button>
  <p class="text-xs text-muted-foreground" role="status">
    {#if result !== undefined}
      {translate("overlay.delivery.result", {
        width: result.width,
        height: result.height,
        frames: numbers.format(result.frames),
        fps: numbers.format(result.fps),
        duration: numbers.format(result.durationMs / 1000),
        gap: numbers.format(result.maxGapMs),
        interval: numbers.format(result.intervalP95),
        copy: numbers.format(result.copyP95),
        ack: numbers.format(result.acknowledgementP95),
      })}
    {:else}
      {translate(`overlay.delivery.${status}`)}
    {/if}
  </p>
</section>
