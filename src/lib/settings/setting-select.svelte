<script lang="ts">
  import * as Select from "$src/lib/shadcn/components/ui/select";
  let {
    id,
    label,
    value,
    options,
    change,
  }: {
    id: string;
    label: string;
    value: string;
    options: { value: string; label: string; lang?: string }[];
    change: (value: string) => void;
  } = $props();
</script>

<div class="flex flex-wrap items-center justify-between gap-x-3 gap-y-1 border-b py-2">
  <label for={id} class="text-sm">{label}</label>
  <Select.Root type="single" {value} onValueChange={change}>
    <Select.Trigger {id} size="sm" class="w-32 max-w-full">
      {@const selected = options.find((option) => option.value === value)}
      <span lang={selected?.lang}>{selected?.label ?? value}</span>
    </Select.Trigger>
    <Select.Content class="w-(--bits-select-anchor-width) min-w-0">
      {#each options as option (option.value)}
        <Select.Item value={option.value} label={option.label}
          ><span lang={option.lang}>{option.label}</span></Select.Item
        >
      {/each}
    </Select.Content>
  </Select.Root>
</div>
