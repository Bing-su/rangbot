<script lang="ts">
  import type { i18n as I18n } from "i18next";

  import type { diagnosticController } from "./diagnostic-controller.svelte";
  let {
    diagnosticModel,
    uiTranslate,
  }: {
    diagnosticModel: ReturnType<typeof diagnosticController.create>;
    uiTranslate: I18n["t"];
  } = $props();
</script>

{#if diagnosticModel.state.hostInfo}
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
    </div>
  {/if}
{:else}
  <p role="status">{uiTranslate("diagnostics.result.pending")}</p>
{/if}
