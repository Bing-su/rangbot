<script lang="ts">
  import { actDiagnostics } from "$src/lib/diagnostics/act-diagnostics";
  import type { Check, Result, Run } from "$src/lib/diagnostics/act-diagnostics";
  import * as Accordion from "$src/lib/shadcn/components/ui/accordion";
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import CircleCheck from "@lucide/svelte/icons/circle-check";
  import CircleHelp from "@lucide/svelte/icons/circle-help";
  import CircleX from "@lucide/svelte/icons/circle-x";
  import Clock from "@lucide/svelte/icons/clock";
  import Copy from "@lucide/svelte/icons/copy";
  import Play from "@lucide/svelte/icons/play";
  import RotateCw from "@lucide/svelte/icons/rotate-cw";
  import type { TFunction } from "i18next";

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
    testName = (testId: string) => {
      const parts = testId.split("."),
        key = parts.slice(0, 2).join("_").replaceAll("-", "_"),
        label = translate(`diagnostics.checkNames.${key}`, { defaultValue: testId });
      return parts.length > 2 ? `${label} · ${parts.slice(2).join(".")}` : label;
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
    rowStatuses = $derived(
      actDiagnostics.checks.map((check) => ({
        check,
        status: rowStatus(
          rowRun(check)?.results.filter(({ testId }) => testId.startsWith(`${check}.`)) ?? [],
        ),
      })),
    ),
    nextCheck = $derived(
      rowStatuses.find(({ status }) => status === "failed") ??
        rowStatuses.find(({ status }) => status === "unavailable"),
    ),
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

<section aria-label={translate("navigation.fullTest")} aria-busy={running} class="space-y-3">
  <p class="text-sm text-muted-foreground">{translate("diagnostics.help")}</p>
  <div class="flex flex-wrap items-center gap-2">
    <Button disabled={running} onclick={() => execute()}>
      <Play aria-hidden="true" />
      {translate("diagnostics.runAll")}
    </Button>
    {#if runs.length > 0}
      <Button
        size="icon"
        variant="outline"
        title={translate("diagnostics.copy")}
        aria-label={translate("diagnostics.copy")}
        onclick={copy}><Copy aria-hidden="true" /></Button
      >
    {/if}
    {#if running}<span role="status">{translate("diagnostics.running")}</span>{/if}
    {#if copyFailed}<span role="status">{translate("common.copyFailed")}</span>{/if}
  </div>
  {#if nextCheck !== undefined && nextCheck.check !== "connection"}
    <p class="text-sm font-medium">{translate(`diagnostics.next.${nextCheck.check}`)}</p>
  {/if}
  {#if runs.length > 0}
    <div class="flex flex-wrap gap-x-4 gap-y-1 text-sm" role="status">
      {#each ["failed", "unavailable", "manual"] as status (status)}
        {@const matching = rowStatuses.filter((row) => row.status === status)}
        {@const first = matching[0]}
        {#if first}
          <Button
            variant="link"
            size="xs"
            class="h-auto px-0 text-sm"
            onclick={() => document.getElementById(`check-${first.check}`)?.focus()}
          >
            {translate(`diagnostics.result.${status}`)}: {matching.length}
          </Button>
        {/if}
      {/each}
    </div>
  {/if}
  <ul class="divide-y border-y">
    {#each actDiagnostics.checks as check (check)}
      {@const run = rowRun(check)}
      {@const results = run?.results.filter(({ testId }) => testId.startsWith(`${check}.`)) ?? []}
      {@const status = rowStatus(results)}
      {@const Icon = icons[status]}
      <li id={`check-${check}`} tabindex="-1" class="py-1.5">
        <div class="flex items-center justify-between gap-2">
          <div class="flex min-w-0 flex-wrap items-baseline gap-x-2">
            <span class="font-medium">{translate(`diagnostics.check.${check}`)}</span>
            {#if check === "packets"}
              <Button
                size="xs"
                variant="ghost"
                class="h-auto px-0 py-0.5 text-muted-foreground underline-offset-4 hover:bg-transparent hover:underline"
                onclick={showPackets}
              >
                {translate("packetCapture.inventory")}
              </Button>
            {/if}
          </div>
          <div class="flex shrink-0 items-center gap-2">
            <span
              data-status={status}
              class="inline-flex items-center gap-1 text-xs text-muted-foreground"
            >
              <Icon class="size-4" aria-hidden="true" />
              {translate(`diagnostics.result.${status}`)}
            </span>
            {#if results.length > 0}
              <span class="hidden text-xs tabular-nums text-muted-foreground sm:inline">
                {results.reduce((total, result) => total + result.durationMs, 0)} ms
              </span>
            {/if}
            <Button
              size="icon-sm"
              variant="outline"
              aria-label={`${translate("diagnostics.rerun")} · ${translate(`diagnostics.check.${check}`)}`}
              title={`${translate("diagnostics.rerun")} · ${translate(`diagnostics.check.${check}`)}`}
              disabled={running}
              onclick={() => execute(check)}><RotateCw aria-hidden="true" /></Button
            >
          </div>
        </div>
        {#if status !== "passed"}
          <p class="py-1 text-sm text-muted-foreground">{translate(`diagnostics.next.${check}`)}</p>
        {/if}
        {#if run && results.length > 0}
          <Accordion.Root type="single">
            <Accordion.Item value={check} class="border-0">
              <Accordion.Trigger
                class="py-1 text-xs text-muted-foreground"
                aria-label={`${translate(`diagnostics.check.${check}`)} · ${translate("diagnostics.details")}`}
              >
                {translate("diagnostics.details")}
              </Accordion.Trigger>
              <Accordion.Content class="pb-1 text-xs">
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
                        >{translate("audio.playSpeech")}</Button
                      >
                      <Button
                        size="sm"
                        variant="outline"
                        disabled={previewing || running}
                        onclick={() => runPreview(run.runId, "sound")}
                        >{translate("audio.playSound")}</Button
                      >
                    {/if}
                  </div>
                {/if}
                <ul class="space-y-2 py-2">
                  {#each results as result (result.testId)}
                    <li class="space-y-1">
                      <p class="flex flex-wrap items-center gap-x-2">
                        <span class="font-medium">{testName(result.testId)}</span>
                        <span
                          >{translate(`diagnostics.mode.${result.mode}`)} · {translate(
                            `diagnostics.result.${result.status}`,
                          )}</span
                        >
                        <span class="tabular-nums">{result.durationMs} ms</span>
                      </p>
                      {#if result.testId === "connection.webview" && result.status !== "passed"}
                        <p>{translate("diagnostics.connectionHelp")}</p>
                      {/if}
                      <Accordion.Root type="single">
                        <Accordion.Item value={result.testId} class="border-0">
                          <Accordion.Trigger class="py-1 text-xs">
                            {translate("diagnostics.technical")}
                          </Accordion.Trigger>
                          <Accordion.Content class="pb-1 text-xs">
                            <p><code>{result.testId}</code> · <code>{result.code}</code></p>
                            {#if result.expected !== undefined || result.actual !== undefined}
                              <pre
                                class="max-w-full overflow-auto rounded bg-muted p-2">{JSON.stringify(
                                  { expected: result.expected, actual: result.actual },
                                  null,
                                  2,
                                )}</pre>
                            {/if}
                          </Accordion.Content>
                        </Accordion.Item>
                      </Accordion.Root>
                      {#if result.status === "failed"}
                        <Button
                          size="xs"
                          variant="link"
                          onclick={() => showLog(run.runId, result.testId)}
                          >{translate("navigation.log")}</Button
                        >
                      {:else if result.status === "manual" && (result.testId === "overlay.preview" || result.testId === "audio.speech" || result.testId === "audio.sound")}
                        <Button
                          size="xs"
                          variant="outline"
                          onclick={() => confirm(run.runId, result)}
                          >{translate("diagnostics.confirm")}</Button
                        >
                      {/if}
                    </li>
                  {/each}
                </ul>
              </Accordion.Content>
            </Accordion.Item>
          </Accordion.Root>
        {/if}
      </li>
    {/each}
  </ul>
</section>
