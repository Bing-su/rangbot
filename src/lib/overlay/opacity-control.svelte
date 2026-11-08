<script lang="ts">
  import { Input } from "$src/lib/shadcn/components/ui/input";
  import { Slider } from "$src/lib/shadcn/components/ui/slider";

  import { surfaceOpacity } from "./surface-opacity";

  const {
    id,
    label,
    value,
    onChange,
  }: { id: string; label: string; value: number; onChange: (value: number) => void } = $props();
</script>

<div class="@container grid min-w-0 content-start gap-2">
  <div class="grid items-center gap-x-3 gap-y-2 @min-[16rem]:grid-cols-[minmax(0,1fr)_6rem]">
    <label for={id} class="min-h-10 text-sm leading-5 @min-[16rem]:min-h-0">{label}</label>
    <div class="flex w-24 max-w-full items-center gap-1.5 text-sm text-muted-foreground">
      <Input
        {id}
        type="number"
        min={0}
        max={100}
        step={1}
        {value}
        class="min-w-0 text-right tabular-nums"
        onchange={(event) => {
          const parsed = surfaceOpacity.percentage.safeParse(event.currentTarget.valueAsNumber);
          if (parsed.success) onChange(parsed.data);
          else event.currentTarget.value = String(value);
        }}
      />
      <span aria-hidden="true">%</span>
    </div>
  </div>
  <!-- Fixed-size thumbs can use exact positioning without synchronous layout reads; margins contain the ends. -->
  <Slider
    type="single"
    thumbPositioning="exact"
    {value}
    min={0}
    max={100}
    step={1}
    aria-label={label}
    class="mx-2 h-5 w-auto"
    onValueChange={onChange}
  />
</div>
