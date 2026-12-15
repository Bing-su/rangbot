<script lang="ts">
  import type { OverlayFrame } from "$src/lib/overlay/overlay-frame";
  import { presentation } from "$src/lib/overlay/overlay-presentation";
  import OverlayPreview from "$src/lib/overlay/overlay-preview.svelte";
  import { overlayScale as scaleDefinition } from "$src/lib/overlay/overlay-scale";
  import SummerfordDemo from "$src/lib/overlay/summerford-demo.svelte";
  import type { TimelineDelivery } from "$src/lib/overlay/timeline-delivery";
  import TimelineDeliveryPanel from "$src/lib/overlay/timeline-delivery-panel.svelte";
  import SettingSelect from "$src/lib/settings/setting-select.svelte";
  import type { SettingsController } from "$src/lib/settings/settings-controller.svelte";
  import TimelineSettings from "$src/lib/settings/timeline-settings.svelte";
  import * as Accordion from "$src/lib/shadcn/components/ui/accordion";
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import { Switch } from "$src/lib/shadcn/components/ui/switch";
  import CheckIcon from "@lucide/svelte/icons/check";
  import Crosshair from "@lucide/svelte/icons/crosshair";
  import Eye from "@lucide/svelte/icons/eye";
  import X from "@lucide/svelte/icons/x";
  import type { i18n as I18n } from "i18next";

  import SurfaceGeometry from "./surface-geometry.svelte";
  const {
    preferences,
    canControlOverlays,
    uiTranslate,
    activeUiLanguage,
    activeContentLanguage,
    training,
    preview,
    onFrame,
    measureTimeline,
  }: {
    preferences: SettingsController;
    canControlOverlays: boolean;
    uiTranslate: I18n["t"];
    activeUiLanguage: string;
    activeContentLanguage: string;
    training: boolean;
    preview: OverlayFrame;
    measureTimeline: (signal: AbortSignal) => Promise<TimelineDelivery | undefined>;
    onFrame: (frame: OverlayFrame | undefined) => void;
  } = $props();
  const surfaces = [
    { id: "timeline", visible: "overlayTimeline", label: "overlay.timelineLabel" },
    { id: "alerts", visible: "overlayAlerts", label: "overlay.alerts" },
  ] as const;
  let previewSection = $state("");
  const overlayScales = scaleDefinition.values;
  const pendingAction = $derived(preferences.state.positioningPending?.action);
  const positioningPending = $derived(pendingAction !== undefined);
  const activePositioning = $derived(
    preferences.state.surfacePositioning[preferences.state.selectedSurface],
  );
  const positioningBusy = $derived(
    positioningPending ||
      preferences.state.surfacePositioning.timeline ||
      preferences.state.surfacePositioning.alerts,
  );
</script>

<div class="grid items-start gap-4 min-[900px]:grid-cols-2">
  <div class="space-y-2">
    <div class="flex items-center gap-2">
      <div
        role="group"
        aria-label={uiTranslate("overlay.position.surface")}
        class="grid min-w-0 flex-1 grid-cols-2 gap-1 rounded-lg border bg-background/60 p-1"
      >
        {#each surfaces as surface}
          <Button
            variant="ghost"
            class="w-full"
            aria-pressed={preferences.state.selectedSurface === surface.id}
            disabled={positioningBusy}
            onclick={() => preferences.selectSurface(surface.id)}
          >
            {uiTranslate(surface.label)}
          </Button>
        {/each}
      </div>
    </div>
    <fieldset>
      <legend class="text-xs text-muted-foreground">{uiTranslate("overlay.visibility")}</legend>
      {#each surfaces as surface}
        <label
          for={surface.visible}
          class="flex items-center justify-between gap-2 border-b py-2 text-sm"
        >
          <Switch
            id={surface.visible}
            class="order-last"
            checked={preferences.state[surface.visible]}
            onCheckedChange={(checked) => {
              preferences.state[surface.visible] = checked;
              preferences.saveSettings();
            }}
          />
          {uiTranslate(surface.label)}
        </label>
      {/each}
    </fieldset>

    <div class="flex flex-wrap items-start gap-2">
      <Button
        variant="outline"
        disabled={!canControlOverlays || training || positioningBusy}
        onclick={preferences.previewOverlay}
      >
        <Eye aria-hidden="true" />{uiTranslate("overlay.previewInGame")}
      </Button>
      <div class="flex flex-wrap items-center gap-2">
        <Button
          class="min-w-48"
          disabled={!canControlOverlays || training || positioningPending}
          onclick={preferences.toggleSurfacePositioning}
        >
          {#if activePositioning}<CheckIcon aria-hidden="true" />{:else}<Crosshair
              aria-hidden="true"
            />{/if}
          {uiTranslate(activePositioning ? "overlay.position.done" : "overlay.position.moveResize")}
        </Button>
        {#if positioningBusy}
          <Button
            variant="outline"
            disabled={positioningPending && pendingAction !== "on"}
            onclick={preferences.cancelSurfacePositioning}
          >
            <X aria-hidden="true" />{uiTranslate("common.cancel")}
          </Button>
        {/if}
      </div>
      {#if activePositioning || !canControlOverlays}<p
          class="text-sm text-muted-foreground"
          role="status"
        >
          {#if activePositioning}
            {uiTranslate("overlay.position.help")}
          {:else if !canControlOverlays}
            {uiTranslate("overlay.position.needsHost")}
          {/if}
        </p>{/if}
    </div>
    {#if preferences.state.overlaySample === "unavailable"}
      <p role="status" class="text-sm">{uiTranslate("overlay.previewUnavailable")}</p>
    {/if}
  </div>
  <div class="min-w-0 rounded-lg bg-muted/50 p-3">
    <div class="max-h-44 overflow-auto">
      <OverlayPreview
        label={uiTranslate("overlay.sample")}
        errorText={uiTranslate("overlay.previewFailed")}
        presentation={preview}
        surface={preferences.state.selectedSurface}
      />
    </div>
  </div>
</div>
<div class="space-y-2 text-sm">
  {#each surfaces as surface}
    {#if preferences.state.positionRestoreFailed[surface.id]}
      <p role="status">
        <strong>{uiTranslate(surface.label)}</strong>
        {uiTranslate("overlay.position.restoreFailed")}
      </p>
    {/if}
  {/each}
  {#if preferences.state.overlayScaleFailed}<p role="status">
      {uiTranslate("overlay.appearance.scaleFailed")}
    </p>{/if}
</div>
<section
  class="grid items-start gap-4 border-t pt-2 min-[900px]:grid-cols-2"
  aria-label={uiTranslate("navigation.overlay")}
>
  <div>
    <SettingSelect
      id="overlay-scale"
      label={uiTranslate("overlay.appearance.scale")}
      value={String(preferences.state.overlayScale)}
      options={overlayScales.map((scale) => ({ value: String(scale), label: `${scale}%` }))}
      change={(value) => {
        const scale = overlayScales.find((option) => String(option) === value);
        if (scale !== undefined) preferences.selectOverlayScale(scale);
      }}
    />
    <SettingSelect
      id="timeline-density"
      label={uiTranslate("overlay.timeline.density")}
      value={preferences.state.timelineDensity}
      options={presentation.timelineDensity.options.map((value) => ({
        value,
        label: uiTranslate(`overlay.timeline.${value}`),
      }))}
      change={(value) => {
        const density = presentation.timelineDensity.safeParse(value);
        if (density.success) {
          preferences.state.timelineDensity = density.data;
          preferences.saveSettings();
        }
      }}
    />
    <TimelineSettings
      value={preferences.state.timelineOptions}
      onChange={(value) => {
        preferences.state.timelineOptions = value;
        preferences.saveSettings();
      }}
      translate={uiTranslate}
    />
    <SettingSelect
      id="overlay-style"
      label={uiTranslate("overlay.appearance.style")}
      value={preferences.state.overlayStyle}
      options={presentation.style.options.map((value) => ({
        value,
        label: uiTranslate(`overlay.appearance.theme.${value}`),
      }))}
      change={(value) => {
        const selected = presentation.style.safeParse(value);
        if (selected.success) {
          preferences.state.overlayStyle = selected.data;
          preferences.saveSettings();
        }
      }}
    />
  </div>
  <SurfaceGeometry {preferences} {uiTranslate} disabled={positioningBusy} />
</section>
<Accordion.Root type="single" bind:value={previewSection}>
  <Accordion.Item value="training" disabled={positioningBusy}>
    <Accordion.Trigger level={3}>{uiTranslate("training.title")}</Accordion.Trigger>
    <Accordion.Content>
      {#if previewSection === "training" && !positioningBusy}
        <SummerfordDemo
          {uiTranslate}
          uiLanguage={activeUiLanguage}
          contentLanguage={activeContentLanguage}
          appearance={preferences.appearance}
          visibility={preferences.visibility}
          speechEnabled={preferences.audioEnabled && preferences.state.speechEnabled}
          soundEnabled={preferences.audioEnabled && preferences.state.soundEnabled}
          {onFrame}
          onReleaseFailed={preferences.failOverlay}
        />
        {#if canControlOverlays}
          <TimelineDeliveryPanel
            measure={measureTimeline}
            translate={uiTranslate}
            language={activeUiLanguage}
          />
        {/if}
      {/if}
    </Accordion.Content>
  </Accordion.Item>
</Accordion.Root>
