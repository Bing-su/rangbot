<script lang="ts">
  import { hostClient } from "$src/host/host-client";
  import type { createLiveConnection } from "$src/lib/live/live-connection.svelte";
  import type { liveOutput } from "$src/lib/live/live-output.svelte";
  import OpacityControl from "$src/lib/overlay/opacity-control.svelte";
  import type { OverlayFrame } from "$src/lib/overlay/overlay-frame";
  import { presentation } from "$src/lib/overlay/overlay-presentation";
  import OverlayPreview from "$src/lib/overlay/overlay-preview.svelte";
  import { overlayScale as scaleDefinition } from "$src/lib/overlay/overlay-scale";
  import SummerfordDemo from "$src/lib/overlay/summerford-demo.svelte";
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
  import { sound } from "$src/sound";
  import { speech } from "$src/speech";
  import AudioLines from "@lucide/svelte/icons/audio-lines";
  import CheckIcon from "@lucide/svelte/icons/check";
  import Crosshair from "@lucide/svelte/icons/crosshair";
  import Eye from "@lucide/svelte/icons/eye";
  import EyeOff from "@lucide/svelte/icons/eye-off";
  import Languages from "@lucide/svelte/icons/languages";
  import Monitor from "@lucide/svelte/icons/monitor";
  import X from "@lucide/svelte/icons/x";
  import type { i18n as I18n } from "i18next";

  import ContentOptions from "./content-options.svelte";
  import SettingSelect from "./setting-select.svelte";
  import type { settingsController } from "./settings-controller.svelte";
  let {
    preferences,
    output,
    connection,
    uiTranslate,
    activeUiLanguage,
    activeContentLanguage,
    openConnectionDiagnostics,
    previewSetting,
    settingsPreviewFrame,
    currentEncounterId,
    onFrame,
  }: {
    preferences: ReturnType<typeof settingsController.create>;
    output: ReturnType<typeof liveOutput.create>;
    connection: ReturnType<typeof createLiveConnection>;
    uiTranslate: I18n["t"];
    activeUiLanguage: string;
    activeContentLanguage: string;
    openConnectionDiagnostics: () => void;
    previewSetting: (kind: "overlay" | "speech" | "sound") => Promise<void>;
    settingsPreviewFrame: () => OverlayFrame;
    currentEncounterId?: string | undefined;
    onFrame: (frame: OverlayFrame | undefined) => void;
  } = $props();
  const overlayScales = scaleDefinition.values,
    hostCounts = $derived(connection.counts),
    observed = $derived(connection.observed),
    setupConnectionLost = $derived(
      connection.failed || (observed.disconnected && observed.lostSource === observed.inputSource),
    ),
    activePositioning = $derived(
      preferences.state.surfacePositioning[preferences.state.selectedSurface],
    );
</script>

{#snippet overlayPreviewButton()}
  <Button
    size="icon"
    variant="outline"
    title={uiTranslate("app.toggleOverlay")}
    aria-label={uiTranslate("app.toggleOverlay")}
    aria-pressed={preferences.state.selectedSurface === "timeline"
      ? preferences.state.overlayTimeline
      : preferences.state.overlayAlerts}
    disabled={preferences.state.surfacePositioning.timeline ||
      preferences.state.surfacePositioning.alerts}
    onclick={() => {
      if (preferences.state.selectedSurface === "timeline")
        preferences.state.overlayTimeline = !preferences.state.overlayTimeline;
      else preferences.state.overlayAlerts = !preferences.state.overlayAlerts;
      preferences.saveSettings();
      hostClient.clearOverlays(preferences.state.selectedSurface);
    }}
  >
    {#if preferences.state.selectedSurface === "timeline" ? preferences.state.overlayTimeline : preferences.state.overlayAlerts}<Eye
        aria-hidden="true"
      />{:else}<EyeOff aria-hidden="true" />{/if}
  </Button>
{/snippet}
<TabsContent value="settings" class="min-h-0 min-w-0 flex-1 overflow-y-auto">
  <Tabs bind:value={preferences.state.settingsTab}>
    <TabsList
      aria-label={uiTranslate("app.tabSettings")}
      variant="line"
      class="max-w-full flex-wrap justify-start border-b data-horizontal:h-auto"
    >
      <TabsTrigger value="overlay"
        ><Monitor aria-hidden="true" />{uiTranslate("app.tabOverlay")}</TabsTrigger
      >
      <TabsTrigger value="audio"
        ><AudioLines aria-hidden="true" />{uiTranslate("app.tabAudio")}</TabsTrigger
      >
      <TabsTrigger value="language"
        ><Languages aria-hidden="true" />{uiTranslate("app.tabLanguage")}</TabsTrigger
      >
      <TabsTrigger value="combat">{uiTranslate("app.tabCombat")}</TabsTrigger>
    </TabsList>
    {#if (hostCounts || setupConnectionLost) && (preferences.state.setupStep !== "done" || observed.inputSequence === undefined)}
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
      <SetupGuide
        {preferences}
        {uiTranslate}
        hasHost={hostCounts !== undefined}
        {activePositioning}
        {previewSetting}
      />
      <div class="space-y-2 text-sm">
        {#if preferences.state.positionRestoreFailed.timeline || preferences.state.positionRestoreFailed.alerts}<p
            role="status"
          >
            {uiTranslate("app.positionRestoreFailed")}
          </p>{/if}
        {#if preferences.state.overlayScaleFailed}<p role="status">
            {uiTranslate("app.overlayScaleFailed")}
          </p>{/if}
      </div>
      <section
        class="grid items-start gap-x-10 gap-y-4 border-t pt-2 lg:grid-cols-[minmax(18rem,1fr)_minmax(18rem,1fr)]"
        aria-label={uiTranslate("app.tabOverlay")}
      >
        <div>
          <div role="group" aria-label={uiTranslate("app.overlayVisibility")}>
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
              {uiTranslate("app.overlayTimelineLabel")}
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
              {uiTranslate("app.overlayAlertsLabel")}
            </label>
          </div>
          <SettingSelect
            id={"overlay-scale"}
            label={uiTranslate("app.overlayScale")}
            value={String(preferences.state.overlayScale)}
            options={overlayScales.map((scale) => ({ value: String(scale), label: `${scale}%` }))}
            change={(value) => {
              const scale = overlayScales.find((option) => String(option) === value);
              if (scale !== undefined) preferences.selectOverlayScale(scale);
            }}
          />
          <SettingSelect
            id={"timeline-density"}
            label={uiTranslate("app.timelineDensity")}
            value={preferences.state.timelineDensity}
            options={[
              { value: "comfortable", label: uiTranslate("app.timelineComfortable") },
              { value: "compact", label: uiTranslate("app.timelineCompact") },
            ]}
            change={(value) => {
              if (value === "comfortable" || value === "compact") {
                preferences.state.timelineDensity = value;
                preferences.saveSettings();
              }
            }}
          />
          <SettingSelect
            id={"overlay-style"}
            label={uiTranslate("app.overlayStyle")}
            value={preferences.state.overlayStyle}
            options={presentation.style.options.map((value) => ({
              value,
              label: uiTranslate(`app.overlayStyle${value}`),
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
            <Eye class="size-4" aria-hidden="true" />{uiTranslate("diagnostics.preview")}
          </h2>
          <div class="flex items-center gap-2">
            <div
              role="group"
              aria-label={uiTranslate("app.positionSurface")}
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
                  {uiTranslate(
                    surface === "timeline" ? "app.overlayTimelineLabel" : "app.overlayAlertsLabel",
                  )}
                </Button>
              {/each}
            </div>
            {@render overlayPreviewButton()}
          </div>
          <div class="grid grid-cols-2 gap-3">
            {#each ["width", "height"] as dimension}
              <label class="grid min-w-0 gap-1.5 text-sm" for={`surface-${dimension}`}>
                {uiTranslate(dimension === "width" ? "app.surfaceWidth" : "app.surfaceHeight")}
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
              {uiTranslate("app.surfaceSizeFailed")}
            </p>{/if}
          <fieldset class="grid grid-cols-2 gap-x-4 gap-y-2 border-y py-3">
            <legend class="sr-only">{uiTranslate("app.opacityTitle")}</legend>
            {#each ["background", "content"] as layer}
              <OpacityControl
                id={`opacity-${layer}`}
                label={uiTranslate(
                  layer === "background" ? "app.backgroundOpacity" : "app.contentOpacity",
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
              {uiTranslate(activePositioning ? "app.positionDone" : "app.positionOverlay")}
            </Button>
            {#if activePositioning}
              <Button
                variant="outline"
                class="w-full"
                onclick={preferences.cancelSurfacePositioning}
              >
                <X aria-hidden="true" />{uiTranslate("app.capture.cancel")}
              </Button>
            {:else}
              <Button variant="outline" class="w-full" onclick={preferences.resetSurfaceGeometry}>
                {uiTranslate("app.resetGeometry")}
              </Button>
            {/if}
          </div>
          <p class="min-h-10 text-sm text-muted-foreground" role="status">
            {activePositioning ? uiTranslate("app.positionHelp") : ""}
          </p>
          <OverlayPreview
            label={uiTranslate("app.overlayPreview")}
            errorText={uiTranslate("app.overlayPreviewFailed")}
            presentation={settingsPreviewFrame()}
            surface={preferences.state.selectedSurface}
          />
          {#if preferences.state.overlaySample === "unavailable" || preferences.state.overlaySample === "failed"}
            <p role="status" class="pt-2 text-sm">
              {uiTranslate(
                preferences.state.overlaySample === "unavailable"
                  ? "app.setup.previewUnavailable"
                  : "app.overlayPreviewFailed",
              )}
            </p>
          {/if}
        </div>
      </section>
      <SummerfordDemo
        {uiTranslate}
        uiLanguage={activeUiLanguage}
        contentLanguage={activeContentLanguage}
        surfaceSizes={preferences.state.surfaceSizes}
        opacity={preferences.state.opacitySettings}
        scale={preferences.state.overlayScale}
        style={preferences.state.overlayStyle}
        density={preferences.state.timelineDensity}
        speechEnabled={preferences.state.speechEnabled}
        soundEnabled={preferences.state.soundEnabled}
        overlayTimeline={preferences.state.overlayTimeline}
        overlayAlerts={preferences.state.overlayAlerts}
        onFrame={(frame) => {
          onFrame(frame);
        }}
        onSpeechStatus={output.recordSpeechStatus}
      />
    </TabsContent>
    <TabsContent value="audio" class="grid gap-1 pt-2">
      <p role="status" class="text-sm text-muted-foreground">
        {uiTranslate("app.speechStatus", {
          status: uiTranslate(`app.speechStates.${output.state.speechStatus}`),
        })}
      </p>
      <p class="text-sm text-muted-foreground">
        {uiTranslate("app.speechSummary", output.state.speechCounts)}
      </p>
      <label
        for="speechEnabled"
        class="flex items-center justify-between gap-2 border-b py-2 text-sm"
      >
        <Switch
          id="speechEnabled"
          class="order-last"
          checked={preferences.state.speechEnabled}
          onCheckedChange={(checked) => {
            preferences.state.speechEnabled = checked;
            if (!checked) speech.cancel();
            preferences.state.speechSample = "idle";
            output.state.speechFailed = false;
            preferences.saveSettings();
          }}
        />
        {uiTranslate("app.speechLabel")}
      </label>
      {#if output.state.speechFailed || preferences.state.speechSample === "failed"}<p
          role="status"
        >
          {uiTranslate("app.speechFailed")}
        </p>{/if}
      <label
        for="soundEnabled"
        class="flex items-center justify-between gap-2 border-b py-2 text-sm"
      >
        <Switch
          id="soundEnabled"
          class="order-last"
          checked={preferences.state.soundEnabled}
          onCheckedChange={(checked) => {
            preferences.state.soundEnabled = checked;
            if (!checked) sound.cancel();
            preferences.state.soundSample = "idle";
            output.state.soundFailed = false;
            preferences.saveSettings();
          }}
        />
        {uiTranslate("app.soundLabel")}
      </label>
      {#if output.state.soundFailed || preferences.state.soundSample === "failed"}<p role="status">
          {uiTranslate("app.soundFailed")}
        </p>{/if}
      <div class="flex flex-wrap gap-2 pt-2">
        <Button
          size="sm"
          variant="outline"
          disabled={!preferences.state.speechEnabled || preferences.state.settingsPreviewBusy}
          onclick={() => previewSetting("speech")}
          ><AudioLines aria-hidden="true" />{uiTranslate("diagnostics.playSpeech")}</Button
        >
        <Button
          size="sm"
          variant="outline"
          disabled={!preferences.state.soundEnabled || preferences.state.settingsPreviewBusy}
          onclick={() => previewSetting("sound")}
          ><AudioLines aria-hidden="true" />{uiTranslate("diagnostics.playSound")}</Button
        >
        {#if preferences.state.setupStep === "audio"}
          <Button
            size="sm"
            disabled={preferences.state.settingsPreviewBusy ||
              (preferences.state.speechEnabled && preferences.state.speechSample !== "requested") ||
              (preferences.state.soundEnabled && preferences.state.soundSample !== "requested")}
            onclick={() => preferences.advanceSetup("done")}
            >{uiTranslate(
              preferences.state.speechEnabled || preferences.state.soundEnabled
                ? "app.setup.heard"
                : "app.setup.finish",
            )}</Button
          >
        {/if}
      </div>
      {#if preferences.state.speechSample === "unavailable" || preferences.state.soundSample === "unavailable"}
        <p role="status">{uiTranslate("app.setup.audioUnavailable")}</p>
      {/if}
    </TabsContent>
    <TabsContent value="language" class="pt-2">
      {#if preferences.state.settingsApplyFailed}<p role="alert" class="mb-3 text-sm">
          {uiTranslate("app.contentOptionsApplyFailed")}
        </p>{/if}
      {@const languages = [
        { value: "en", label: "English", lang: "en" },
        { value: "ko", label: "한국어", lang: "ko" },
      ]}
      <SettingSelect
        id={"content-language"}
        label={uiTranslate("app.previewContentLanguage")}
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
        label={uiTranslate("app.logLanguage")}
        value={preferences.state.logLanguage}
        options={[{ value: "unknown", label: uiTranslate("app.logLanguageUnknown") }, ...languages]}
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
