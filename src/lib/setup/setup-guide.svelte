<script lang="ts">
  import type { settingsController } from "$src/lib/settings/settings-controller.svelte";
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import type { i18n as I18n } from "i18next";
  let {
    preferences,
    uiTranslate,
    hasHost,
    activePositioning,
    previewSetting,
  }: {
    preferences: ReturnType<typeof settingsController.create>;
    uiTranslate: I18n["t"];
    hasHost: boolean;
    activePositioning: boolean;
    previewSetting: (kind: "overlay" | "speech" | "sound") => Promise<void>;
  } = $props();
</script>

{#if preferences.state.setupStep !== "done"}
  <section class="max-w-sm space-y-2 text-sm" aria-label={uiTranslate("app.setup.title")}>
    {#if preferences.state.setupStep === "preview"}
      <div class="flex flex-wrap items-center gap-2">
        <Button
          size="sm"
          variant="outline"
          disabled={!hasHost || activePositioning}
          onclick={() => previewSetting("overlay")}>{uiTranslate("diagnostics.preview")}</Button
        >
        {#if preferences.state.overlaySample === "requested"}
          <Button
            size="sm"
            disabled={preferences.state.surfacePositioning.timeline}
            onclick={() =>
              preferences.state.setupPositionConfirmed
                ? preferences.finishSetupPosition()
                : preferences.advanceSetup("position")}>{uiTranslate("app.setup.visible")}</Button
          >
        {/if}
      </div>
      {#if !preferences.state.overlayTimeline && !preferences.state.overlayAlerts}
        <p>{uiTranslate("app.setup.enableOverlay")}</p>
      {/if}
    {:else if preferences.state.setupStep === "position"}
      <p>{uiTranslate("app.setup.placeOverlay")}</p>
    {:else if preferences.state.setupStep === "audio"}
      <Button size="sm" variant="outline" onclick={() => (preferences.state.settingsTab = "audio")}
        >{uiTranslate("app.tabAudio")}</Button
      >
    {/if}
  </section>
{/if}
