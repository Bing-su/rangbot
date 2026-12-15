<script lang="ts">
  import { type TimelineOptions, timelineOptions } from "$src/lib/overlay/timeline-options";
  import * as Accordion from "$src/lib/shadcn/components/ui/accordion";
  import { Switch } from "$src/lib/shadcn/components/ui/switch";
  import type { TFunction } from "i18next";

  import SettingSelect from "./setting-select.svelte";

  let {
    value,
    onChange,
    translate,
  }: { value: TimelineOptions; onChange: (next: TimelineOptions) => void; translate: TFunction } =
    $props();

  const basic = [
    { key: "fps", values: [30, 60] },
    { key: "motion", values: ["none", "reduced", "brief", "smooth"] },
    { key: "history", values: [0, 1, 2] },
  ] as const;
  const advanced = [
    { key: "progressSeconds", values: [10, 15, 20] },
    { key: "decimals", values: ["always", "imminent"] },
  ] as const;

  function change<K extends keyof TimelineOptions>(key: K, choice: TimelineOptions[K]) {
    onChange({ ...value, [key]: choice });
  }
</script>

{#snippet controls(rows: typeof basic | typeof advanced)}
  {#each rows as row (row.key)}
    <SettingSelect
      id={`timeline-${row.key}`}
      label={translate(`overlay.timeline.preferences.${row.key}`)}
      value={String(value[row.key])}
      options={row.values.map((option) => ({
        value: String(option),
        label:
          typeof option === "string"
            ? translate(`overlay.timeline.preferences.${option}`)
            : option.toLocaleString(),
      }))}
      change={(selected) => {
        const option = row.values.find((entry) => String(entry) === selected);
        if (option !== undefined) {
          const next = timelineOptions.schema.parse({ ...value, [row.key]: option });
          change(row.key, next[row.key]);
        }
      }}
    />
  {/each}
{/snippet}
<Accordion.Root type="single">
  <Accordion.Item value="advanced">
    <Accordion.Trigger level={4}
      >{translate("overlay.timeline.preferences.advanced")}</Accordion.Trigger
    >
    <Accordion.Content>
      {@render controls(basic)}
      {@render controls(advanced)}
      <div class="flex items-center justify-between gap-3 border-b py-2">
        <label for="timeline-structure" class="text-sm"
          >{translate("overlay.timeline.preferences.structure")}</label
        >
        <Switch
          id="timeline-structure"
          checked={value.structure}
          onCheckedChange={(checked) => change("structure", checked)}
        />
      </div>
    </Accordion.Content></Accordion.Item
  ></Accordion.Root
>
