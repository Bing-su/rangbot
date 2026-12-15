<script lang="ts">
  import { type PluginLanguage, languagePreferences } from "$src/settings/language-preferences";
  import type { TFunction } from "i18next";

  import { languageOptions } from "./language-options";
  import SettingSelect from "./setting-select.svelte";
  import type { SettingsController } from "./settings-controller.svelte";

  let {
    preferences,
    translate,
    uiLanguage,
    detectedLogLanguage,
  }: {
    preferences: SettingsController;
    translate: TFunction;
    uiLanguage: string;
    detectedLogLanguage: PluginLanguage | undefined;
  } = $props();

  const automatic = $derived(preferences.state.logLanguage === "followPlugin");
  const detectedLabel = $derived.by(() => {
    if (detectedLogLanguage === undefined) {
      return undefined;
    }
    const chineseLocales = { cn: "zh-Hans", tc: "zh-Hant" } as const;
    const locale =
      detectedLogLanguage === "cn" || detectedLogLanguage === "tc"
        ? chineseLocales[detectedLogLanguage]
        : detectedLogLanguage;
    return new Intl.DisplayNames(uiLanguage, { type: "language" }).of(locale);
  });
</script>

<h2 class="mb-2 font-semibold">{translate("navigation.appSettings")}</h2>
<SettingSelect
  id="ui-language"
  label={translate("language.interface")}
  value={preferences.state.uiLanguage}
  options={[{ value: "system", label: translate("language.system") }, ...languageOptions]}
  change={(value) => {
    const choice = languagePreferences.interfaceLanguage.safeParse(value);
    if (choice.success) {
      preferences.state.uiLanguage = choice.data;
      preferences.saveSettings();
    }
  }}
/>
<SettingSelect
  id="log-language"
  label={translate("language.gameLog")}
  value={preferences.state.logLanguage}
  options={[
    { value: "followPlugin", label: translate("language.followPlugin") },
    ...languageOptions,
  ]}
  change={(value) => {
    const choice = languagePreferences.logLanguage.safeParse(value);
    if (choice.success) {
      preferences.selectLogLanguage(choice.data);
    }
  }}
/>
{#if automatic}
  <p role="status" class="mt-2 text-sm text-muted-foreground">
    {detectedLabel === undefined
      ? translate("language.unspecified")
      : translate("language.detected", { language: detectedLabel })}
  </p>
{/if}
{#if preferences.state.settingsApplyFailed}
  <p role="alert" class="mt-2 text-sm">{translate("combatSettings.applyFailed")}</p>
{/if}
