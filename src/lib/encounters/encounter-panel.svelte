<script lang="ts">
  import type { liveOutput } from "$src/lib/live/live-output.svelte";
  import ContentOptions from "$src/lib/settings/content-options.svelte";
  import { languageOptions } from "$src/lib/settings/language-options";
  import SettingSelect from "$src/lib/settings/setting-select.svelte";
  import type { SettingsController } from "$src/lib/settings/settings-controller.svelte";
  import { Switch } from "$src/lib/shadcn/components/ui/switch";
  import {
    Tabs,
    TabsContent,
    List as TabsList,
    TabsTrigger,
  } from "$src/lib/shadcn/components/ui/tabs";
  import { alertOutput } from "$src/settings/alert-output";
  import { languagePreferences } from "$src/settings/language-preferences";
  import { sound } from "$src/sound";
  import { speech } from "$src/speech";
  import AudioLines from "@lucide/svelte/icons/audio-lines";
  import BellRing from "@lucide/svelte/icons/bell-ring";
  import Languages from "@lucide/svelte/icons/languages";
  import Monitor from "@lucide/svelte/icons/monitor";
  import SpeechIcon from "@lucide/svelte/icons/speech";
  import Volume2 from "@lucide/svelte/icons/volume-2";
  import type { i18n as I18n } from "i18next";
  import type { Snippet } from "svelte";
  let {
    tab = $bindable(),
    currentEncounterId,
    preferences,
    output,
    uiTranslate,
    overlay,
  }: {
    tab: string;
    currentEncounterId?: string | undefined;
    preferences: SettingsController;
    output: ReturnType<typeof liveOutput.create>;
    uiTranslate: I18n["t"];
    overlay: Snippet;
  } = $props();
</script>

<Tabs
  bind:value={tab}
  onValueChange={(nextTab) => {
    if (nextTab !== "overlay") {
      preferences.leaveOverlay();
    }
  }}
>
  <TabsList
    aria-label={uiTranslate("navigation.encounterSettings")}
    variant="line"
    class="max-w-full flex-wrap justify-start border-b data-horizontal:h-auto"
  >
    <TabsTrigger value="strategies">{uiTranslate("navigation.strategies")}</TabsTrigger>
    <TabsTrigger value="overlay"
      ><Monitor aria-hidden="true" />{uiTranslate("navigation.overlay")}</TabsTrigger
    >
    <TabsTrigger value="audio"
      ><AudioLines aria-hidden="true" />{uiTranslate("navigation.audio")}</TabsTrigger
    >
    <TabsTrigger value="content-language"
      ><Languages aria-hidden="true" />{uiTranslate("navigation.contentLanguage")}</TabsTrigger
    >
  </TabsList>
  {#if tab !== "strategies"}
    <p class="pt-2 text-xs text-muted-foreground">{uiTranslate("combatSettings.sharedScope")}</p>
  {/if}
  <TabsContent value="strategies" class="pt-2">
    <ContentOptions {preferences} {uiTranslate} {currentEncounterId} />
  </TabsContent>
  <TabsContent value="overlay" class="space-y-4 pt-2">
    {#if tab === "overlay"}{@render overlay()}{/if}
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
    {#if !preferences.audioEnabled}<p class="text-sm text-muted-foreground">
        {uiTranslate("audio.disabledByOutput")}
      </p>{/if}
    <label
      for="speechEnabled"
      class="flex items-center justify-between gap-2 border-b py-2 text-sm"
    >
      <span class="flex items-center gap-2">
        <SpeechIcon class="size-4 shrink-0 text-muted-foreground" aria-hidden="true" />
        {uiTranslate("audio.speech")}
      </span>
      <Switch
        disabled={!preferences.audioEnabled}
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
    <label for="soundEnabled" class="flex items-center justify-between gap-2 border-b py-2 text-sm">
      <span class="flex items-center gap-2">
        <Volume2 class="size-4 shrink-0 text-muted-foreground" aria-hidden="true" />
        {uiTranslate("audio.sound")}
      </span>
      <Switch
        disabled={!preferences.audioEnabled}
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
  </TabsContent>
  <TabsContent value="content-language" class="pt-2">
    <SettingSelect
      id="content-language"
      label={uiTranslate("language.content")}
      value={preferences.state.contentLanguage}
      options={[
        { value: "followUi", label: uiTranslate("language.followInterface") },
        ...languageOptions,
      ]}
      change={(value) => {
        const choice = languagePreferences.contentLanguage.safeParse(value);
        if (choice.success) {
          preferences.state.contentLanguage = choice.data;
          preferences.saveSettings();
        }
      }}
    />
  </TabsContent>
</Tabs>
