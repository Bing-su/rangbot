<script lang="ts">
  import type { EncounterRegistration } from "$src/content/registration";
  import { registry } from "$src/content/registry";
  import * as Select from "$src/lib/shadcn/components/ui/select";
  import { Switch } from "$src/lib/shadcn/components/ui/switch";
  import { type ContentOption, optionStorageKey, optionValue } from "$src/settings/content-options";
  import type { i18n as I18n } from "i18next";

  import type { settingsController } from "./settings-controller.svelte";

  let {
    preferences,
    uiTranslate,
    registrations = registry,
  }: {
    preferences: ReturnType<typeof settingsController.create>;
    uiTranslate: I18n["t"];
    registrations?: readonly EncounterRegistration[];
  } = $props();

  function text(encounterId: string, key: string): string {
    return uiTranslate(key, { ns: `content:${encounterId}`, keySeparator: false });
  }

  function currentOption(encounterId: string, option: ContentOption) {
    const raw = preferences.state.triggerOptions[optionStorageKey(encounterId, option.id)];
    try {
      return { value: optionValue(option, raw), valid: true };
    } catch {
      return { value: raw ?? "", valid: false };
    }
  }
</script>

{#snippet optionControl(encounterId: string, option: ContentOption)}
  {@const key = optionStorageKey(encounterId, option.id)}
  {@const id = `option-${key}`}
  {@const current = currentOption(encounterId, option)}
  {@const selected =
    option.kind === "select"
      ? option.choices.find((choice) => choice.value === current.value)
      : undefined}
  {@const unavailable = option.unavailableReasonKey ?? selected?.unavailableReasonKey}
  <div class="border-b py-4 last:border-b-0">
    <div class="flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between sm:gap-6">
      <label for={id} class="text-sm font-medium">{text(encounterId, option.labelKey)}</label>
      {#if option.kind === "boolean"}
        <Switch
          {id}
          bind:checked={
            () => current.value === "true",
            (value) => {
              preferences.selectContentOption(encounterId, option, String(value));
            }
          }
          disabled={option.unavailableReasonKey !== undefined}
          aria-describedby={`${id}-description`}
          aria-invalid={!current.valid}
        />
      {:else}
        <!-- Bind the child to committed preferences so a failed write cannot leave its internal selection ahead of storage. -->
        <Select.Root
          type="single"
          bind:value={
            () => current.value,
            (value) => {
              preferences.selectContentOption(encounterId, option, value);
            }
          }
          disabled={option.unavailableReasonKey !== undefined}
        >
          <Select.Trigger
            {id}
            class="h-auto min-h-9 w-full text-left whitespace-normal sm:w-64 sm:shrink-0"
            aria-describedby={`${id}-description`}
            aria-invalid={!current.valid}
          >
            {selected === undefined
              ? uiTranslate("app.invalidContentOption")
              : text(encounterId, selected.labelKey)}
          </Select.Trigger>
          <Select.Content
            class="max-w-(--bits-select-anchor-width) min-w-(--bits-select-anchor-width)"
          >
            {#each option.choices as choice (choice.value)}
              <Select.Item
                value={choice.value}
                label={text(encounterId, choice.labelKey)}
                aria-label={text(encounterId, choice.labelKey)}
                aria-describedby={choice.unavailableReasonKey === undefined
                  ? undefined
                  : `${id}-${choice.value}-reason`}
                disabled={choice.unavailableReasonKey !== undefined}
                aria-disabled={choice.unavailableReasonKey !== undefined}
              >
                <span class="min-w-0 whitespace-normal">
                  {text(encounterId, choice.labelKey)}
                  {#if choice.unavailableReasonKey !== undefined}
                    <span id={`${id}-${choice.value}-reason`} class="block text-xs"
                      >{text(encounterId, choice.unavailableReasonKey)}</span
                    >
                  {/if}
                </span>
              </Select.Item>
            {/each}
          </Select.Content>
        </Select.Root>
      {/if}
    </div>
    <div id={`${id}-description`} class="mt-2 max-w-prose space-y-1 text-sm text-muted-foreground">
      {#if option.descriptionKey !== undefined}<p>
          {text(encounterId, option.descriptionKey)}
        </p>{/if}
      {#if selected?.descriptionKey !== undefined}<p>
          {text(encounterId, selected.descriptionKey)}
        </p>{/if}
      {#if unavailable !== undefined}<p>{text(encounterId, unavailable)}</p>{/if}
      {#if !current.valid}<p role="alert">{uiTranslate("app.invalidContentOption")}</p>{/if}
    </div>
  </div>
{/snippet}

<div class="max-w-3xl space-y-8 py-3">
  <p class="max-w-prose text-sm text-muted-foreground">{uiTranslate("app.combatSettingsHelp")}</p>
  {#if preferences.state.settingsFailed}<p role="alert" class="text-sm">
      {uiTranslate("diagnostics.settingsError")}
    </p>{/if}
  {#if preferences.state.settingsApplyFailed}<p role="alert" class="text-sm">
      {uiTranslate("app.contentOptionsApplyFailed")}
    </p>{/if}
  {#each registrations.filter((entry) => entry.settings !== undefined) as entry (entry.id)}
    {#if entry.settings !== undefined}
      {@const groups = [
        { id: undefined, labelKey: undefined, descriptionKey: undefined },
        ...entry.settings.groups,
      ]}
      <section aria-labelledby={`settings-${entry.id}`}>
        <h2 id={`settings-${entry.id}`} class="text-lg font-semibold">
          {text(entry.id, entry.settings.titleKey)}
        </h2>
        {#each groups as group (group.id)}
          {@const options = entry.settings.options.filter((option) => option.groupId === group.id)}
          {#if options.length > 0}
            <fieldset class="mt-5 min-w-0">
              {#if group.labelKey !== undefined}<legend class="text-sm font-semibold"
                  >{text(entry.id, group.labelKey)}</legend
                >{/if}
              {#if group.descriptionKey !== undefined}<p class="mt-1 text-sm text-muted-foreground">
                  {text(entry.id, group.descriptionKey)}
                </p>{/if}
              {#each options as option (option.id)}{@render optionControl(entry.id, option)}{/each}
            </fieldset>
          {/if}
        {/each}
      </section>
    {/if}
  {/each}
</div>
