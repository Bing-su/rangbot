<script lang="ts">
  import OpacityControl from "$src/lib/overlay/opacity-control.svelte";
  import { surfaceSize } from "$src/lib/overlay/surface-size";
  import type { SettingsController } from "$src/lib/settings/settings-controller.svelte";
  import * as Accordion from "$src/lib/shadcn/components/ui/accordion";
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import { Input } from "$src/lib/shadcn/components/ui/input";
  import Clock from "@lucide/svelte/icons/clock";
  import GitFork from "@lucide/svelte/icons/git-fork";
  import Timer from "@lucide/svelte/icons/timer";
  import type { i18n as I18n } from "i18next";
  const {
    preferences,
    uiTranslate,
    disabled,
  }: {
    preferences: SettingsController;
    uiTranslate: I18n["t"];
    disabled: boolean;
  } = $props();
  const dimensions = ["width", "height"] as const;
  const layers = ["background", "content"] as const;
  const surface = $derived(preferences.state.selectedSurface);
  const size = $derived(preferences.state.surfaceSizes[surface]);
  const opacity = $derived(preferences.state.opacitySettings[surface]);
</script>

<div class="space-y-4 rounded-lg bg-muted/50 p-4">
  <div class="grid grid-cols-2 gap-3">
    {#each dimensions as dimension}
      <label class="grid min-w-0 gap-1.5 text-sm" for={`surface-${dimension}`}>
        {uiTranslate(dimension === "width" ? "overlay.position.width" : "overlay.position.height")}
        <Input
          id={`surface-${dimension}`}
          type="number"
          min={surfaceSize.schema.shape[dimension].minValue ?? undefined}
          max={surfaceSize.schema.shape[dimension].maxValue ?? undefined}
          value={size[dimension]}
          {disabled}
          onchange={(event) => {
            if (!preferences.resizeSurface(dimension, event.currentTarget.valueAsNumber)) {
              event.currentTarget.value = String(size[dimension]);
            }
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
    {#each layers as layer}
      <OpacityControl
        id={`opacity-${layer}`}
        label={uiTranslate(
          layer === "background"
            ? "overlay.appearance.backgroundOpacity"
            : "overlay.appearance.contentOpacity",
        )}
        value={opacity[layer]}
        onChange={(value) => preferences.setOpacity(layer, value)}
      />
    {/each}
  </fieldset>
  <Button variant="outline" onclick={preferences.resetSurfaceGeometry} {disabled}>
    {uiTranslate("overlay.position.reset")}
  </Button>
  {#if surface === "timeline"}
    <Accordion.Root type="single"
      ><Accordion.Item value="legend"
        ><Accordion.Trigger level={3}
          >{uiTranslate("overlay.timeline.legend.title")}</Accordion.Trigger
        ><Accordion.Content>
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
        </Accordion.Content></Accordion.Item
      ></Accordion.Root
    >
  {/if}
</div>
