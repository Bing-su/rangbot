<script lang="ts">
  import type { EncounterRegistration } from "$src/content/registration";
  import { registry } from "$src/content/registry";
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import { Input } from "$src/lib/shadcn/components/ui/input";
  import * as Select from "$src/lib/shadcn/components/ui/select";
  import { Switch } from "$src/lib/shadcn/components/ui/switch";
  import { type ContentOption, optionStorageKey, optionValue } from "$src/settings/content-options";
  import ChevronRight from "@lucide/svelte/icons/chevron-right";
  import Crosshair from "@lucide/svelte/icons/crosshair";
  import List from "@lucide/svelte/icons/list";
  import Search from "@lucide/svelte/icons/search";
  import X from "@lucide/svelte/icons/x";
  import type { i18n as I18n } from "i18next";
  import { tick } from "svelte";

  import type { settingsController } from "./settings-controller.svelte";

  let {
    preferences,
    uiTranslate,
    registrations = registry,
    currentEncounterId,
  }: {
    preferences: ReturnType<typeof settingsController.create>;
    uiTranslate: I18n["t"];
    registrations?: readonly EncounterRegistration[];
    currentEncounterId?: string | undefined;
  } = $props();

  function text(encounterId: string, key: string): string {
    return uiTranslate(key, { ns: `content:${encounterId}`, keySeparator: false });
  }

  type Configured = EncounterRegistration & {
    settings: NonNullable<EncounterRegistration["settings"]>;
  };
  type Entry = { registration: Configured; name: string; terms: string; path: string[] };
  type Group = { key: string; label: string; groups: Map<string, Group>; entries: Entry[] };

  let selectedId = $state<string>();
  let openGroups = $state<Record<string, boolean>>({});
  let mobileOpen = $state(false);
  let search = $state("");
  let heading = $state<HTMLHeadingElement>();
  let searchBox = $state<HTMLInputElement | null>(null);
  const normalize = (value: string) =>
    value
      .normalize("NFKC")
      .toLowerCase()
      .replace(/[\s_‐‑–—-]+/g, "");
  const entries = $derived(
    registrations
      .filter((entry): entry is Configured => entry.settings !== undefined)
      .map((entry) => {
        const name = text(entry.id, entry.settings.titleKey);
        const [expansion, category] = entry.navigationPath ?? [];
        const path = expansion === undefined ? ["other"] : [expansion];
        if (category !== undefined) {
          path.push(category);
        }
        const terms = [name, entry.id, entry.navigationPath?.at(-1) ?? ""];
        for (const lng of ["ko", "en"]) {
          terms.push(
            uiTranslate(entry.settings.titleKey, {
              lng,
              ns: `content:${entry.id}`,
              keySeparator: false,
            }),
          );
        }
        return { registration: entry, name, path, terms: terms.map(normalize).join(" ") };
      }),
  );
  const current = $derived(
    entries.find(({ registration }) => registration.id === currentEncounterId),
  );
  const selected = $derived(
    entries.find(({ registration }) => registration.id === selectedId) ?? entries[0],
  );
  const matching = $derived(entries.filter(({ terms }) => terms.includes(normalize(search))));
  function groupName(key: string) {
    return uiTranslate(`combatSettings.groups.${key}`, {
      defaultValue: key.replaceAll("-", " "),
    });
  }

  const groups = $derived.by(() => {
    const root: Group = { key: "", label: "", groups: new Map(), entries: [] };
    for (const entry of entries) {
      let parent = root;
      for (const key of entry.path) {
        let group = parent.groups.get(key);
        if (group === undefined) {
          group = {
            key: `${parent.key}/${key}`,
            label: groupName(key),
            groups: new Map(),
            entries: [],
          };
          parent.groups.set(key, group);
        }
        parent = group;
      }
      parent.entries.push(entry);
    }
    return root.groups;
  });

  function groupsFor(entry: Entry) {
    const keys: string[] = [];
    let parent = "";
    for (const part of entry.path) {
      parent += `/${part}`;
      keys.push(parent);
    }
    return keys;
  }

  async function selectEntry(entry: Entry) {
    selectedId = entry.registration.id;
    openGroups = {
      ...openGroups,
      ...Object.fromEntries(groupsFor(entry).map((key) => [key, true])),
    };
    search = "";
    mobileOpen = false;
    await tick();
    heading?.focus();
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
              ? uiTranslate("combatSettings.invalidChoice")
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
      {#if !current.valid}<p role="alert">{uiTranslate("combatSettings.invalidChoice")}</p>{/if}
    </div>
  </div>
{/snippet}

{#snippet encounterLink(entry: Entry, showPath = false)}
  <Button
    variant={selected === entry ? "secondary" : "ghost"}
    class="h-auto min-h-8 w-full flex-col items-start gap-0 px-2 py-1.5 text-left whitespace-normal"
    aria-current={selected === entry ? "true" : undefined}
    onclick={() => selectEntry(entry)}
  >
    <span>{entry.name}</span>
    {#if showPath}<span class="text-xs font-normal text-muted-foreground"
        >{entry.path.map(groupName).join(" / ")}</span
      >{/if}
  </Button>
{/snippet}

{#snippet groupList(list: Map<string, Group>)}
  <ul class="space-y-0.5">
    {#each list.values() as group (group.key)}
      {@const open =
        openGroups[group.key] ??
        (selected === undefined ? group.key === "/07-dt" : groupsFor(selected).includes(group.key))}
      <li>
        <Button
          variant="ghost"
          class="h-auto min-h-8 w-full justify-start px-1.5 py-1 text-left whitespace-normal"
          aria-expanded={open}
          onclick={() => (openGroups[group.key] = !open)}
        >
          <ChevronRight class={open ? "rotate-90" : ""} aria-hidden="true" />
          {group.label}
        </Button>
        {#if open}
          <div class="ml-3 border-l pl-1.5">
            {#if group.groups.size > 0}{@render groupList(group.groups)}{/if}
            {#each group.entries as entry (entry.registration.id)}
              {@render encounterLink(entry)}
            {/each}
          </div>
        {/if}
      </li>
    {/each}
  </ul>
{/snippet}

<div class="@container space-y-4 py-3">
  <p class="max-w-prose text-sm text-muted-foreground">{uiTranslate("combatSettings.help")}</p>
  {#if preferences.state.settingsFailed}<p role="alert" class="text-sm">
      {uiTranslate("diagnosticLog.event.settingsError")}
    </p>{/if}
  {#if preferences.state.settingsApplyFailed}<p role="alert" class="text-sm">
      {uiTranslate("combatSettings.applyFailed")}
    </p>{/if}
  <div class="grid gap-4 @min-[42rem]:grid-cols-[14rem_minmax(0,1fr)] @min-[42rem]:gap-6">
    <div class="min-w-0">
      <Button
        variant="outline"
        class="@min-[42rem]:hidden"
        aria-expanded={mobileOpen}
        aria-controls="combat-navigation"
        onclick={() => (mobileOpen = !mobileOpen)}
      >
        <List aria-hidden="true" />{uiTranslate("combatSettings.choose")}
      </Button>
      <nav
        id="combat-navigation"
        aria-label={uiTranslate("combatSettings.choose")}
        class:hidden={!mobileOpen}
        class="mt-2 min-w-0 space-y-2 rounded-md border p-2 @min-[42rem]:mt-0 @min-[42rem]:block"
      >
        <div class="flex items-center gap-1.5">
          <Search class="ml-1 size-4 shrink-0 text-muted-foreground" aria-hidden="true" />
          <Input
            bind:ref={searchBox}
            bind:value={search}
            type="text"
            aria-label={uiTranslate("combatSettings.search")}
            placeholder={uiTranslate("combatSettings.search")}
          />
          {#if search !== ""}
            <Button
              variant="ghost"
              size="icon"
              title={uiTranslate("combatSettings.clear")}
              aria-label={uiTranslate("combatSettings.clear")}
              onclick={() => {
                search = "";
                searchBox?.focus();
              }}><X aria-hidden="true" /></Button
            >
          {/if}
        </div>
        {#if current !== undefined}
          <Button variant="outline" size="sm" class="w-full" onclick={() => selectEntry(current)}>
            <Crosshair aria-hidden="true" />{uiTranslate("combatSettings.current")}
          </Button>
        {/if}
        <div class="max-h-[58vh] overflow-y-auto">
          {#if search.trim() !== ""}
            {#each matching as entry (entry.registration.id)}
              {@render encounterLink(entry, true)}
            {:else}
              <p class="px-2 py-3 text-sm text-muted-foreground" role="status">
                {uiTranslate("combatSettings.noResults")}
              </p>
            {/each}
          {:else}
            {@render groupList(groups)}
          {/if}
        </div>
      </nav>
    </div>
    {#if selected === undefined}
      <p class="text-sm text-muted-foreground">{uiTranslate("combatSettings.empty")}</p>
    {:else}
      {@const entry = selected.registration}
      {@const optionGroups = [
        { id: undefined, labelKey: undefined, descriptionKey: undefined },
        ...entry.settings.groups,
      ]}
      {#key entry.id}
        <section class="min-w-0" aria-labelledby={`settings-${entry.id}`}>
          <h2
            bind:this={heading}
            tabindex="-1"
            id={`settings-${entry.id}`}
            class="text-lg font-semibold"
          >
            {selected.name}
          </h2>
          {#each optionGroups as group (group.id)}
            {@const options = entry.settings.options.filter(
              (option) => option.groupId === group.id,
            )}
            {#if options.length > 0}
              <fieldset class="mt-5 min-w-0">
                {#if group.labelKey !== undefined}<legend class="text-sm font-semibold"
                    >{text(entry.id, group.labelKey)}</legend
                  >
                {/if}
                {#if group.descriptionKey !== undefined}<p
                    class="mt-1 text-sm text-muted-foreground"
                  >
                    {text(entry.id, group.descriptionKey)}
                  </p>{/if}
                {#each options as option (option.id)}{@render optionControl(
                    entry.id,
                    option,
                  )}{/each}
              </fieldset>
            {/if}
          {/each}
        </section>
      {/key}
    {/if}
  </div>
</div>
