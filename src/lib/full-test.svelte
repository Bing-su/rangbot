<script lang="ts">
  import { actDiagnostics } from "$src/settings/act-diagnostics";
  import type { Check, Result, Run } from "$src/settings/act-diagnostics";
  import { CircleCheck, CircleHelp, CircleX, Clock, Play, RotateCw } from "@lucide/svelte";
  import type { TFunction } from "i18next";

  import { Button } from "./shadcn/components/ui/button";

  const {
    runs,
    running,
    execute,
    showLog,
    showPackets,
    preview,
    confirm,
    translate,
  }: {
    runs: readonly Run[];
    running: boolean;
    execute: (check?: Check) => void;
    showPackets: () => void;
    showLog: (runId: string, testId: string) => void;
    preview: (runId: string, kind: "overlay" | "speech" | "sound") => Promise<void>;
    confirm: (runId: string, result: Result) => void;
    translate: TFunction;
  } = $props();
  let copyFailed = $state(false),
    previewing = $state(false);
  const icons = {
      failed: CircleX,
      manual: CircleHelp,
      passed: CircleCheck,
      pending: Clock,
      unavailable: CircleHelp,
    },
    rowRun = (check: Check) =>
      runs.find(({ selection }) => selection === "all" || selection === check),
    rowStatus = (results: readonly Result[]) => {
      for (const status of ["failed", "unavailable", "manual", "pending", "passed"] as const) {
        if (results.some((result) => result.status === status)) {
          return status;
        }
      }
      return "pending";
    },
    copy = async () => {
      const run = runs[0];
      if (run === undefined) {
        return;
      }
      try {
        await navigator.clipboard.writeText(JSON.stringify(run, null, 2));
        copyFailed = false;
      } catch {
        copyFailed = true;
      }
    },
    runPreview = async (runId: string, kind: "overlay" | "speech" | "sound") => {
      previewing = true;
      try {
        await preview(runId, kind);
      } finally {
        previewing = false;
      }
    };
</script>

<section aria-label={translate("app.tabTest")} aria-busy={running} class="space-y-3">
  <div class="flex flex-wrap items-center gap-2">
    <Button
      class="bg-ring hover:bg-[color-mix(in_srgb,var(--ring)_90%,var(--foreground))]"
      disabled={running}
      onclick={() => execute()}
    >
      <Play aria-hidden="true" />
      {translate("diagnostics.runAll")}
    </Button>
    {#if runs.length > 0}
      <Button variant="outline" onclick={copy}>{translate("diagnostics.copy")}</Button>
    {/if}
    {#if running}<span role="status">{translate("diagnostics.running")}</span>{/if}
    {#if copyFailed}<span role="status">{translate("diagnostics.copyFailed")}</span>{/if}
  </div>
  <ul class="divide-y border-y">
    {#each actDiagnostics.checks as check (check)}
      {@const run = rowRun(check)}
      {@const results = run?.results.filter(({ testId }) => testId.startsWith(`${check}.`)) ?? []}
      {@const status = rowStatus(results)}
      {@const Icon = icons[status]}
      <li class="py-1.5">
        <div class="flex items-center justify-between gap-2">
          <span class="font-medium">{translate(`diagnostics.${check}`)}</span>
          <div class="flex items-center gap-2">
            <span class="inline-flex items-center gap-1 text-xs">
              <Icon class="size-4" aria-hidden="true" />
              {translate(`diagnostics.${status}`)}
            </span>
            {#if results.length > 0}
              <span class="hidden text-xs tabular-nums text-muted-foreground sm:inline">
                {results.reduce((total, result) => total + result.durationMs, 0)} ms
              </span>
            {/if}
            {#if check === "packets"}
              <Button size="xs" variant="ghost" onclick={showPackets}>
                {translate("app.capture.inventory")}
              </Button>
            {/if}
            <Button
              size="icon-sm"
              variant="outline"
              aria-label={`${translate("diagnostics.rerun")} · ${translate(`diagnostics.${check}`)}`}
              disabled={running}
              onclick={() => execute(check)}><RotateCw aria-hidden="true" /></Button
            >
          </div>
        </div>
        {#if run && results.length > 0}
          <details class="mt-1 text-xs">
            <summary class="cursor-pointer text-muted-foreground"
              >{translate("diagnostics.details")}</summary
            >
            {#if check === "overlay" || check === "audio"}
              <div class="mt-2 flex flex-wrap gap-1">
                {#if check === "overlay"}
                  <Button
                    size="sm"
                    variant="outline"
                    disabled={previewing || running}
                    onclick={() => runPreview(run.runId, "overlay")}
                    >{translate("diagnostics.preview")}</Button
                  >
                {:else}
                  <Button
                    size="sm"
                    variant="outline"
                    disabled={previewing || running}
                    onclick={() => runPreview(run.runId, "speech")}
                    >{translate("diagnostics.playSpeech")}</Button
                  >
                  <Button
                    size="sm"
                    variant="outline"
                    disabled={previewing || running}
                    onclick={() => runPreview(run.runId, "sound")}
                    >{translate("diagnostics.playSound")}</Button
                  >
                {/if}
              </div>
            {/if}
            <ul class="space-y-2 py-2">
              {#each results as result (result.testId)}
                <li class="space-y-1">
                  <p class="flex flex-wrap items-center gap-x-2">
                    <code>{result.testId}</code>
                    <span
                      >{translate(`diagnostics.${result.mode}`)} · {translate(
                        `diagnostics.${result.status}`,
                      )}</span
                    >
                    <span class="tabular-nums">{result.durationMs} ms</span>
                  </p>
                  <code>{result.code}</code>
                  {#if result.expected !== undefined || result.actual !== undefined}
                    <pre class="overflow-auto rounded bg-muted p-2">{JSON.stringify(
                        { expected: result.expected, actual: result.actual },
                        null,
                        2,
                      )}</pre>
                  {/if}
                  {#if result.status === "failed"}
                    <Button
                      size="xs"
                      variant="link"
                      onclick={() => showLog(run.runId, result.testId)}
                      >{translate("app.tabLog")}</Button
                    >
                  {:else if result.status === "manual" && (result.testId === "overlay.preview" || result.testId === "audio.speech" || result.testId === "audio.sound")}
                    <Button size="xs" variant="outline" onclick={() => confirm(run.runId, result)}
                      >{translate("diagnostics.confirm")}</Button
                    >
                  {/if}
                </li>
              {/each}
            </ul>
          </details>
        {/if}
      </li>
    {/each}
  </ul>
</section>
