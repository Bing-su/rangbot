<script lang="ts">
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import { TabsContent } from "$src/lib/shadcn/components/ui/tabs";
  import type { i18n as I18n } from "i18next";

  import type { diagnosticController } from "./diagnostic-controller.svelte";
  let {
    diagnosticModel,
    uiTranslate,
    openConnectionDiagnostics,
  }: {
    diagnosticModel: ReturnType<typeof diagnosticController.create>;
    uiTranslate: I18n["t"];
    openConnectionDiagnostics: () => void;
  } = $props();
</script>

<TabsContent value="info" class="min-h-0 min-w-0 flex-1 overflow-y-auto">
  {#if diagnosticModel.state.hostInfo}
    <h2 class="mb-2 text-sm font-semibold">{uiTranslate("info.versions")}</h2>
    <dl class="grid grid-cols-[auto_1fr] gap-x-4 gap-y-2">
      <dt>Rangbot</dt>
      <dd>
        {diagnosticModel.state.hostInfo.pluginVersion ??
          uiTranslate("diagnostics.result.unavailable")}
      </dd>
      <dt>ACT</dt>
      <dd>
        {diagnosticModel.state.hostInfo.actVersion ?? uiTranslate("diagnostics.result.unavailable")}
      </dd>
      <dt>FFXIV</dt>
      <dd>
        {diagnosticModel.state.hostInfo.gameBuild ?? uiTranslate("diagnostics.result.unavailable")}
        {diagnosticModel.state.hostInfo.region ?? ""}
      </dd>
    </dl>
    {#if !diagnosticModel.state.hostInfo.pluginVersion || !diagnosticModel.state.hostInfo.actVersion || !diagnosticModel.state.hostInfo.gameBuild}
      <div class="mt-3 flex flex-wrap items-center gap-2 text-sm text-muted-foreground">
        <p>{uiTranslate("info.versionsUnavailable")}</p>
        <Button size="sm" variant="outline" onclick={openConnectionDiagnostics}
          >{uiTranslate("navigation.diagnostics")}</Button
        >
      </div>
    {/if}
  {:else}
    <p role="status">{uiTranslate("diagnostics.result.pending")}</p>
  {/if}
</TabsContent>
