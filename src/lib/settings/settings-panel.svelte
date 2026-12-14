<script lang="ts">
  import type { createLiveConnection } from "$src/lib/live/live-connection.svelte";
  import type { liveOutput } from "$src/lib/live/live-output.svelte";
  import OpacityControl from "$src/lib/overlay/opacity-control.svelte";
  import type { OverlayFrame } from "$src/lib/overlay/overlay-frame";
  import { presentation } from "$src/lib/overlay/overlay-presentation";
  import OverlayPreview from "$src/lib/overlay/overlay-preview.svelte";
  import { overlayScale as scaleDefinition } from "$src/lib/overlay/overlay-scale";
  import SummerfordDemo from "$src/lib/overlay/summerford-demo.svelte";
  import type { TimelineDelivery } from "$src/lib/overlay/timeline-delivery";
  import TimelineDeliveryPanel from "$src/lib/overlay/timeline-delivery-panel.svelte";
  import SetupGuide from "$src/lib/setup/setup-guide.svelte";
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import { Input } from "$src/lib/shadcn/components/ui/input";
  import { Switch } from "$src/lib/shadcn/components/ui/switch";
  import {
    Tabs,
    TabsContent,
    List as TabsList,
    TabsTrigger,
  } from "$src/lib/shadcn/components/ui/tabs";
  import { alertOutput } from "$src/settings/alert-output";
  import { sound } from "$src/sound";
  import { speech } from "$src/speech";
  import AudioLines from "@lucide/svelte/icons/audio-lines";
  import BellRing from "@lucide/svelte/icons/bell-ring";
  import CheckIcon from "@lucide/svelte/icons/check";
  import Clock from "@lucide/svelte/icons/clock";
  import Crosshair from "@lucide/svelte/icons/crosshair";
  import Eye from "@lucide/svelte/icons/eye";
  import GitFork from "@lucide/svelte/icons/git-fork";
  import Languages from "@lucide/svelte/icons/languages";
  import Monitor from "@lucide/svelte/icons/monitor";
  import SpeechIcon from "@lucide/svelte/icons/speech";
  import Timer from "@lucide/svelte/icons/timer";
  import Volume2 from "@lucide/svelte/icons/volume-2";
  import X from "@lucide/svelte/icons/x";
  import type { i18n as I18n } from "i18next";

  import ContentOptions from "./content-options.svelte";
  import SettingSelect from "./setting-select.svelte";
  import type { settingsController } from "./settings-controller.svelte";
  import TimelineSettings from "./timeline-settings.svelte";
  let {
    preferences,
    output,
    connection,
    uiTranslate,
    activeUiLanguage,
    activeContentLanguage,
    openConnectionDiagnostics,
    previewOverlay,
    settingsPreviewFrame,
    currentEncounterId,
    onFrame,
    trainingActive,
    measureTimeline,
  }: {
    preferences: ReturnType<typeof settingsController.create>;
    output: ReturnType<typeof liveOutput.create>;
    connection: ReturnType<typeof createLiveConnection>;
    uiTranslate: I18n["t"];
    activeUiLanguage: string;
    activeContentLanguage: string;
    openConnectionDiagnostics: () => void;
    previewOverlay: () => void;
    settingsPreviewFrame: () => OverlayFrame;
    currentEncounterId?: string | undefined;
    trainingActive: boolean;
    measureTimeline: (signal: AbortSignal) => Promise<TimelineDelivery | undefined>;
    onFrame: (frame: OverlayFrame | undefined) => void;
  } = $props();
  const overlayScales = scaleDefinition.values,
    audioEnabled = $derived(alertOutput.includesSound(preferences.state.alertOutput)),
    hostCounts = $derived(connection.counts),
    observed = $derived(connection.observed),
    setupConnectionLost = $derived(
      connection.failed || (observed.disconnected && observed.lostSource === observed.inputSource),
    ),
    activePositioning = $derived(
      preferences.state.surfacePositioning[preferences.state.selectedSurface],
    );
</script>

<TabsContent value="settings" class="min-h-0 min-w-0 flex-1 overflow-y-auto">
  <Tabs bind:value={preferences.state.settingsTab}>
    <TabsList
      aria-label={uiTranslate("navigation.encounter")}
      variant="line"
      class="max-w-full flex-wrap justify-start border-b data-horizontal:h-auto"
    >
      <TabsTrigger value="overlay"
        ><Monitor aria-hidden="true" />{uiTranslate("navigation.overlay")}</TabsTrigger
      >
      <TabsTrigger value="audio"
        ><AudioLines aria-hidden="true" />{uiTranslate("navigation.audio")}</TabsTrigger
      >
      <TabsTrigger value="language"
        ><Languages aria-hidden="true" />{uiTranslate("navigation.language")}</TabsTrigger
      >
      <TabsTrigger value="combat">{uiTranslate("navigation.combat")}</TabsTrigger>
    </TabsList>
    {#if (hostCounts || setupConnectionLost) && (preferences.state.setupStep !== "done" || observed.inputSequence === undefined)}
      <div class="flex flex-wrap items-center gap-2 text-sm">
        <p role="status">
          {uiTranslate(
            setupConnectionLost
              ? "setup.disconnected"
              : observed.inputSequence === undefined
                ? "setup.waitingInput"
                : "setup.inputReady",
          )}
        </p>
        {#if setupConnectionLost || observed.inputSequence === undefined}
          <Button size="sm" variant="outline" onclick={openConnectionDiagnostics}
            >{uiTranslate("navigation.diagnostics")}</Button
          >
        {/if}
      </div>
    {/if}
    <TabsContent value="overlay" class="space-y-4 pt-2">
      <SetupGuide
        {preferences}
        {uiTranslate}
        hasHost={hostCounts !== undefined}
        {activePositioning}
        {previewOverlay}
      />
      <div class="space-y-2 text-sm">
        {#if preferences.state.positionRestoreFailed.timeline || preferences.state.positionRestoreFailed.alerts}<p
            role="status"
          >
            {uiTranslate("overlay.position.restoreFailed")}
          </p>{/if}
        {#if preferences.state.overlayScaleFailed}<p role="status">
            {uiTranslate("overlay.appearance.scaleFailed")}
          </p>{/if}
      </div>
      <section
        class="grid items-start gap-x-10 gap-y-4 border-t pt-2 lg:grid-cols-[minmax(18rem,1fr)_minmax(18rem,1fr)]"
        aria-label={uiTranslate("navigation.overlay")}
      >
        <div>
          <div role="group" aria-label={uiTranslate("overlay.visibility")}>
            <label
              for="overlayTimeline"
              class="flex items-center justify-between gap-2 border-b py-2 text-sm"
            >
              <Switch
                id="overlayTimeline"
                class="order-last"
                checked={preferences.state.overlayTimeline}
                onCheckedChange={(checked) => {
                  preferences.state.overlayTimeline = checked;
                  preferences.saveSettings();
                }}
              />
              {uiTranslate("overlay.timelineLabel")}
            </label>
            <label
              for="overlayAlerts"
              class="flex items-center justify-between gap-2 border-b py-2 text-sm"
            >
              <Switch
                id="overlayAlerts"
                class="order-last"
                checked={preferences.state.overlayAlerts}
                onCheckedChange={(checked) => {
                  preferences.state.overlayAlerts = checked;
                  preferences.saveSettings();
                }}
              />
              {uiTranslate("overlay.alerts")}
            </label>
          </div>
          <SettingSelect
            id={"overlay-scale"}
            label={uiTranslate("overlay.appearance.scale")}
            value={String(preferences.state.overlayScale)}
            options={overlayScales.map((scale) => ({ value: String(scale), label: `${scale}%` }))}
            change={(value) => {
              const scale = overlayScales.find((option) => String(option) === value);
              if (scale !== undefined) preferences.selectOverlayScale(scale);
            }}
          />
          <SettingSelect
            id={"timeline-density"}
            label={uiTranslate("overlay.timeline.density")}
            value={preferences.state.timelineDensity}
            options={[
              { value: "comfortable", label: uiTranslate("overlay.timeline.comfortable") },
              { value: "compact", label: uiTranslate("overlay.timeline.compact") },
            ]}
            change={(value) => {
              if (value === "comfortable" || value === "compact") {
                preferences.state.timelineDensity = value;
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
            id={"overlay-style"}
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
        <div class="space-y-4 rounded-lg bg-muted/50 p-4">
          <h2 class="flex items-center gap-2 text-sm font-medium">
            <Eye class="size-4" aria-hidden="true" />{uiTranslate("overlay.appearanceSample")}
          </h2>
          <div class="flex items-center gap-2">
            <div
              role="group"
              aria-label={uiTranslate("overlay.position.surface")}
              class="grid min-w-0 flex-1 grid-cols-2 gap-1 rounded-lg border bg-background/60 p-1"
            >
              {#each ["timeline", "alerts"] as surface}
                <Button
                  variant="ghost"
                  class="w-full"
                  aria-pressed={preferences.state.selectedSurface === surface}
                  disabled={preferences.state.surfacePositioning.timeline ||
                    preferences.state.surfacePositioning.alerts}
                  onclick={() => {
                    if (surface === "timeline" || surface === "alerts")
                      preferences.state.selectedSurface = surface;
                  }}
                >
                  {uiTranslate(surface === "timeline" ? "overlay.timelineLabel" : "overlay.alerts")}
                </Button>
              {/each}
            </div>
          </div>
          <div class="grid grid-cols-2 gap-3">
            {#each ["width", "height"] as dimension}
              <label class="grid min-w-0 gap-1.5 text-sm" for={`surface-${dimension}`}>
                {uiTranslate(
                  dimension === "width" ? "overlay.position.width" : "overlay.position.height",
                )}
                <Input
                  id={`surface-${dimension}`}
                  type="number"
                  min={dimension === "width" ? 240 : 120}
                  max={dimension === "width" ? 900 : 1600}
                  value={dimension === "width"
                    ? preferences.state.surfaceSizes[preferences.state.selectedSurface].width
                    : preferences.state.surfaceSizes[preferences.state.selectedSurface].height}
                  disabled={activePositioning}
                  onchange={(event) => {
                    if (dimension === "width" || dimension === "height")
                      preferences.resizeSurface(dimension, event.currentTarget.valueAsNumber);
                  }}
                />
              </label>
            {/each}
          </div>
          {#if preferences.state.sizeFailed}<p role="alert" class="text-sm">
              {uiTranslate("overlay.position.invalidSize")}
            </p>{/if}
          <fieldset class="grid grid-cols-2 gap-x-4 gap-y-2 border-y py-3">
            <legend class="sr-only">{uiTranslate("overlay.appearance.opacity")}</legend>
            {#each ["background", "content"] as layer}
              <OpacityControl
                id={`opacity-${layer}`}
                label={uiTranslate(
                  layer === "background"
                    ? "overlay.appearance.backgroundOpacity"
                    : "overlay.appearance.contentOpacity",
                )}
                value={layer === "background"
                  ? preferences.state.opacitySettings[preferences.state.selectedSurface].background
                  : preferences.state.opacitySettings[preferences.state.selectedSurface].content}
                onChange={(value) => {
                  if (layer === "background" || layer === "content") {
                    preferences.state.opacitySettings = {
                      ...preferences.state.opacitySettings,
                      [preferences.state.selectedSurface]: {
                        ...preferences.state.opacitySettings[preferences.state.selectedSurface],
                        [layer]: value,
                      },
                    };
                    preferences.saveSettings();
                  }
                }}
              />
            {/each}
          </fieldset>
          <div class="grid grid-cols-1 gap-2 sm:grid-cols-2">
            <Button
              class="w-full"
              disabled={!hostCounts}
              onclick={preferences.toggleSurfacePositioning}
            >
              {#if activePositioning}<CheckIcon aria-hidden="true" />{:else}<Crosshair
                  aria-hidden="true"
                />{/if}
              {uiTranslate(
                activePositioning ? "overlay.position.done" : "overlay.position.moveResize",
              )}
            </Button>
            {#if activePositioning}
              <Button
                variant="outline"
                class="w-full"
                onclick={preferences.cancelSurfacePositioning}
              >
                <X aria-hidden="true" />{uiTranslate("common.cancel")}
              </Button>
            {:else}
              <Button variant="outline" class="w-full" onclick={preferences.resetSurfaceGeometry}>
                {uiTranslate("overlay.position.reset")}
              </Button>
            {/if}
          </div>
          <p class="min-h-10 text-sm text-muted-foreground" role="status">
            {#if activePositioning}
              {uiTranslate("overlay.position.help")}
            {:else if !hostCounts}
              {uiTranslate("overlay.position.needsHost")}
            {/if}
          </p>
          <OverlayPreview
            label={uiTranslate("overlay.sample")}
            errorText={uiTranslate("overlay.previewFailed")}
            presentation={settingsPreviewFrame()}
            surface={preferences.state.selectedSurface}
          />
          {#if preferences.state.selectedSurface === "timeline"}
            <ul
              class="flex flex-wrap gap-x-4 gap-y-2 text-xs text-muted-foreground"
              aria-label={uiTranslate("overlay.timeline.legend.title")}
            >
              <li class="flex items-center gap-1.5">
                <Timer class="size-4" aria-hidden="true" />00:10 · {uiTranslate(
                  "overlay.timeline.legend.elapsed",
                )}
              </li>
              <li class="flex items-center gap-1.5">
                <Clock class="size-4" aria-hidden="true" />5.0 · {uiTranslate(
                  "overlay.timeline.legend.remaining",
                )}
              </li>
              <li class="flex items-center gap-1.5">
                <GitFork class="size-4" aria-hidden="true" />+3.5 · {uiTranslate(
                  "overlay.timeline.legend.relative",
                )}
              </li>
              <li>~3.5 · {uiTranslate("overlay.timeline.legend.scheduled")}</li>
            </ul>
          {/if}
          {#if preferences.state.overlaySample === "unavailable" || preferences.state.overlaySample === "failed"}
            <p role="status" class="pt-2 text-sm">
              {uiTranslate(
                preferences.state.overlaySample === "unavailable"
                  ? "setup.previewUnavailable"
                  : "overlay.previewFailed",
              )}
            </p>
          {/if}
        </div>
      </section>
      {#if trainingActive}
        <SummerfordDemo
          {uiTranslate}
          uiLanguage={activeUiLanguage}
          contentLanguage={activeContentLanguage}
          surfaceSizes={preferences.state.surfaceSizes}
          opacity={preferences.state.opacitySettings}
          scale={preferences.state.overlayScale}
          style={preferences.state.overlayStyle}
          density={preferences.state.timelineDensity}
          timelineOptions={preferences.state.timelineOptions}
          speechEnabled={audioEnabled && preferences.state.speechEnabled}
          soundEnabled={audioEnabled && preferences.state.soundEnabled}
          overlayTimeline={preferences.state.overlayTimeline}
          overlayAlerts={preferences.state.overlayAlerts &&
            alertOutput.includesText(preferences.state.alertOutput)}
          onFrame={(frame) => {
            onFrame(frame);
          }}
        />
        {#if hostCounts !== undefined}
          <TimelineDeliveryPanel
            measure={measureTimeline}
            translate={uiTranslate}
            language={activeUiLanguage}
          />
        {/if}
      {/if}
    </TabsContent>
    <TabsContent value="audio" class="grid gap-1 pt-2">
      <SettingSelect
        id="alertOutput"
        label={uiTranslate("audio.alertOutput")}
        icon={BellRing}
        value={preferences.state.alertOutput}
        options={alertOutput.schema.options.map((value) => ({
          value,
          label: uiTranslate(`audio.outputMode.${value}`),
        }))}
        change={(value) => {
          const mode = alertOutput.schema.safeParse(value);
          if (!mode.success) return;
          preferences.state.alertOutput = mode.data;
          if (!alertOutput.includesSound(mode.data)) {
            speech.cancel();
            sound.cancel();
          }
          preferences.saveSettings();
        }}
      />
      <label
        for="speechEnabled"
        class="flex items-center justify-between gap-2 border-b py-2 text-sm"
      >
        <span class="flex items-center gap-2">
          <SpeechIcon class="size-4 shrink-0 text-muted-foreground" aria-hidden="true" />
          {uiTranslate("audio.speech")}
        </span>
        <Switch
          id="speechEnabled"
          checked={preferences.state.speechEnabled}
          onCheckedChange={(checked) => {
            preferences.state.speechEnabled = checked;
            if (!checked) speech.cancel();
            output.state.speechFailed = false;
            preferences.saveSettings();
          }}
        />
      </label>
      {#if output.state.speechFailed}<p role="status">
          {uiTranslate("audio.speechFailed")}
        </p>{/if}
      <label
        for="soundEnabled"
        class="flex items-center justify-between gap-2 border-b py-2 text-sm"
      >
        <span class="flex items-center gap-2">
          <Volume2 class="size-4 shrink-0 text-muted-foreground" aria-hidden="true" />
          {uiTranslate("audio.sound")}
        </span>
        <Switch
          id="soundEnabled"
          checked={preferences.state.soundEnabled}
          onCheckedChange={(checked) => {
            preferences.state.soundEnabled = checked;
            if (!checked) sound.cancel();
            output.state.soundFailed = false;
            preferences.saveSettings();
          }}
        />
      </label>
      {#if output.state.soundFailed}<p role="status">
          {uiTranslate("audio.soundFailed")}
        </p>{/if}
      {#if preferences.state.setupStep === "audio"}
        <div class="pt-2">
          <Button size="sm" onclick={() => preferences.advanceSetup("done")}
            >{uiTranslate("setup.finish")}</Button
          >
        </div>
      {/if}
    </TabsContent>
    <TabsContent value="language" class="pt-2">
      {#if preferences.state.settingsApplyFailed}<p role="alert" class="mb-3 text-sm">
          {uiTranslate("combatSettings.applyFailed")}
        </p>{/if}
      {@const languages = [
        { value: "en", label: "English", lang: "en" },
        { value: "ko", label: "한국어", lang: "ko" },
      ]}
      <SettingSelect
        id={"content-language"}
        label={uiTranslate("language.content")}
        value={activeContentLanguage}
        options={languages}
        change={(value) => {
          if (value === "en" || value === "ko") {
            preferences.state.contentLanguage = value;
            preferences.saveSettings();
          }
        }}
      />
      <SettingSelect
        id={"log-language"}
        label={uiTranslate("language.gameLog")}
        value={preferences.state.logLanguage}
        options={[{ value: "unknown", label: uiTranslate("language.unknown") }, ...languages]}
        change={(value) => {
          if (value === "unknown" || value === "en" || value === "ko")
            preferences.selectLogLanguage(value);
        }}
      />
    </TabsContent>
    <TabsContent value="combat" class="pt-2">
      <ContentOptions {preferences} {uiTranslate} {currentEncounterId} />
    </TabsContent>
  </Tabs>
</TabsContent>
