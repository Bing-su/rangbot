<script lang="ts">
  import type { diagnostics } from "$src/diagnostics";
  import type { hostClient } from "$src/host/host-client";
  import type { Run } from "$src/lib/diagnostics/act-diagnostics";
  import * as Accordion from "$src/lib/shadcn/components/ui/accordion";
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import * as Select from "$src/lib/shadcn/components/ui/select";
  import { Switch } from "$src/lib/shadcn/components/ui/switch";
  import Copy from "@lucide/svelte/icons/copy";
  import type { TFunction } from "i18next";

  let {
    activeUiLanguage,
    diagnosticEntries,
    hostLogEntries,
    recentAlerts,
    uiTranslate,
    runs,
    filter,
    clearFilter,
    recordExecution = $bindable(),
  }: {
    activeUiLanguage: string;
    diagnosticEntries: ReturnType<typeof diagnostics.append>;
    hostLogEntries: Parameters<Parameters<typeof hostClient.listenPluginLog>[0]>[0];
    recentAlerts: ReturnType<typeof diagnostics.appendAlert>;
    uiTranslate: TFunction;
    runs: readonly Run[];
    filter: { runId: string; testId: string } | undefined;
    clearFilter: () => void;
    recordExecution: boolean;
  } = $props();

  type Entry = ReturnType<typeof diagnostics.append>[number];
  const levels = ["all", "info", "warning", "error"] as const,
    sources = [
      "all",
      "connection",
      "engine",
      "packets",
      "overlay",
      "audio",
      "settings",
      "test",
    ] as const,
    sourceName = (source: (typeof sources)[number]) => {
      if (source === "all" || source === "engine" || source === "test") {
        return uiTranslate(`diagnosticLog.${source}`);
      }
      return uiTranslate(`diagnostics.check.${source}`);
    },
    entrySource = (kind: Entry["kind"]): (typeof sources)[number] => {
      switch (kind) {
        case "connected":
        case "connecting":
        case "reconnecting":
        case "timeout":
          return "connection";
        case "overlayError":
          return "overlay";
        case "speechError":
        case "soundError":
          return "audio";
        case "settingsError":
          return "settings";
        default:
          return "engine";
      }
    },
    testName = (testId: string) => {
      const parts = testId.split(".");
      const key = parts.slice(0, 2).join("_").replaceAll("-", "_");
      const label = uiTranslate(`diagnostics.checkNames.${key}`, { defaultValue: testId });
      return parts.length > 2 ? `${label} · ${parts.slice(2).join(".")}` : label;
    };
  let level: (typeof levels)[number] = $state("all"),
    source: (typeof sources)[number] = $state("all"),
    copyStatus: "idle" | "copied" | "copyFailed" = $state("idle");
  const copy = async (entries: readonly unknown[]) => {
    try {
      await navigator.clipboard.writeText(JSON.stringify(entries, null, 2));
      copyStatus = "copied";
    } catch {
      copyStatus = "copyFailed";
    }
  };
  const visibleEntries = $derived(
      filter === undefined
        ? diagnosticEntries
            .filter(
              (entry) =>
                (level === "all" || entry.level === level) &&
                (source === "all" || entrySource(entry.kind) === source),
            )
            // The filter creates a private array and the Windows target supports ES2022.
            // oxlint-disable-next-line unicorn/no-array-reverse
            .reverse()
        : [],
    ),
    visibleResults = $derived(
      runs.flatMap((run) =>
        run.results.flatMap((result) => {
          const entry = { result, run };
          if (filter !== undefined) {
            return run.runId === filter.runId && result.testId === filter.testId ? [entry] : [];
          }
          const levelsByStatus = {
            failed: "error",
            manual: "warning",
            passed: "info",
            pending: "warning",
            unavailable: "warning",
          } as const;
          const resultLevel = levelsByStatus[result.status];
          return (source === "all" || source === "test") &&
            (level === "all" || level === resultLevel)
            ? [entry]
            : [];
        }),
      ),
    ),
    visibleHostEntries = $derived(
      hostLogEntries.filter((entry) => {
        if (filter !== undefined) {
          return visibleResults.some(
            ({ result }) => result.logIds?.includes(`host:${entry.id}`) === true,
          );
        }
        return (
          (level === "all" || entry.level === level) &&
          (source === "all" || source === entry.source)
        );
      }),
    ),
    timeline = $derived(
      [
        ...visibleResults.map(({ result, run }) => ({
          kind: "test" as const,
          time: Date.parse(result.recordedAt),
          result,
          run,
        })),
        ...visibleHostEntries.map((entry) => ({ kind: "host" as const, time: entry.time, entry })),
        ...visibleEntries.map((entry) => ({ kind: "app" as const, time: entry.time, entry })),
        // The array is new, and the Windows target supports ES2022.
        // oxlint-disable-next-line unicorn/no-array-sort
      ].sort((a, b) => b.time - a.time),
    );
</script>

<section class="space-y-3" aria-labelledby="diagnostics-title">
  <h2 id="diagnostics-title" class="sr-only">{uiTranslate("navigation.log")}</h2>
  <div class="flex items-start gap-3 py-2">
    <Switch
      id="record-execution"
      bind:checked={recordExecution}
      aria-describedby="record-execution-help"
    />
    <div class="min-w-0 space-y-1">
      <label for="record-execution" class="text-sm font-medium"
        >{uiTranslate("diagnosticLog.recordExecution")}</label
      >
      <p id="record-execution-help" class="max-w-prose text-sm text-muted-foreground">
        {uiTranslate("diagnosticLog.recordExecutionHelp")}
      </p>
    </div>
  </div>
  <div class="flex flex-wrap items-end justify-between gap-3">
    {#if filter !== undefined}
      <div class="flex flex-wrap items-center gap-2">
        <code>{filter.testId}</code>
        <Button size="sm" variant="outline" onclick={clearFilter}
          >{uiTranslate("diagnosticLog.all")}</Button
        >
      </div>
    {:else}
      <div class="flex flex-wrap gap-3">
        <div class="grid gap-1">
          <label for="log-level" class="text-sm font-medium"
            >{uiTranslate("diagnosticLog.level")}</label
          >
          <Select.Root type="single" bind:value={level}>
            <Select.Trigger id="log-level" class="min-w-32">
              {uiTranslate(`diagnosticLog.${level}`)}
            </Select.Trigger>
            <Select.Content class="w-(--bits-select-anchor-width) min-w-0">
              {#each levels as option (option)}
                <Select.Item value={option} label={uiTranslate(`diagnosticLog.${option}`)} />
              {/each}
            </Select.Content>
          </Select.Root>
        </div>
        <div class="grid gap-1">
          <label for="log-source" class="text-sm font-medium"
            >{uiTranslate("diagnosticLog.source")}</label
          >
          <Select.Root type="single" bind:value={source}>
            <Select.Trigger id="log-source" class="min-w-32">
              {sourceName(source)}
            </Select.Trigger>
            <Select.Content class="w-(--bits-select-anchor-width) min-w-0">
              {#each sources as option (option)}
                <Select.Item value={option} label={sourceName(option)} />
              {/each}
            </Select.Content>
          </Select.Root>
        </div>
      </div>
    {/if}
    <div class="flex items-center gap-2">
      <span
        role="status"
        class="min-w-16 text-xs text-muted-foreground"
        data-status={copyStatus === "copyFailed" ? "error" : "passed"}
      >
        {copyStatus === "idle"
          ? ""
          : uiTranslate(copyStatus === "copied" ? "diagnosticLog.copied" : "common.copyFailed")}
      </span>
      <Button
        size="icon-sm"
        variant="outline"
        disabled={timeline.length === 0}
        title={uiTranslate("diagnosticLog.copyLog")}
        aria-label={uiTranslate("diagnosticLog.copyLog")}
        onclick={() =>
          copy(
            timeline.map((item) =>
              item.kind === "test"
                ? { kind: item.kind, time: item.time, runId: item.run.runId, result: item.result }
                : item,
            ),
          )}><Copy aria-hidden="true" /></Button
      >
    </div>
  </div>
  {#if visibleEntries.length === 0 && visibleResults.length === 0 && visibleHostEntries.length === 0}
    <div class="flex flex-wrap items-center gap-2 border-t pt-3 text-muted-foreground">
      <p>
        {uiTranslate(
          level !== "all" || source !== "all" || filter !== undefined
            ? "diagnosticLog.filteredEmpty"
            : "diagnosticLog.empty",
        )}
      </p>
      {#if filter !== undefined || level !== "all" || source !== "all"}
        <Button
          size="sm"
          variant="outline"
          onclick={() => {
            level = "all";
            source = "all";
            clearFilter();
          }}
        >
          {uiTranslate("diagnosticLog.clearFilters")}
        </Button>
      {/if}
    </div>
  {:else}
    <ol
      class="max-h-[55svh] select-text divide-y overflow-y-auto border-y tabular-nums [&>li]:py-2"
      aria-label={uiTranslate("diagnosticLog.title")}
    >
      {#each timeline as item (item.kind === "test" ? `${item.run.runId}:${item.result.testId}` : item.kind === "host" ? `host:${item.entry.id}` : item.entry)}
        <li class="text-sm">
          {#if item.kind === "test"}
            <Accordion.Root type="single">
              <Accordion.Item value={`${item.run.runId}:${item.result.testId}`} class="border-0">
                <div class="grid grid-cols-[1fr_auto] items-center gap-3">
                  <p class="min-w-0 break-words" data-status={item.result.status}>
                    <time datetime={item.result.recordedAt}
                      >{new Date(item.time).toLocaleTimeString(activeUiLanguage)}</time
                    >
                    · {uiTranslate("diagnosticLog.test")} · {uiTranslate(
                      `diagnostics.result.${item.result.status}`,
                    )} · {testName(item.result.testId)}
                  </p>
                  <Accordion.Trigger
                    class="w-8 flex-none justify-center py-1"
                    title={uiTranslate("diagnostics.details")}
                    aria-label={`${uiTranslate("diagnosticLog.test")} · ${uiTranslate(`diagnostics.result.${item.result.status}`)} · ${testName(item.result.testId)}`}
                  />
                </div>
                <Accordion.Content class="pb-1"
                  ><pre class="overflow-auto rounded bg-muted p-2">{JSON.stringify(
                      item.result,
                      null,
                      2,
                    )}</pre></Accordion.Content
                >
              </Accordion.Item>
            </Accordion.Root>
          {:else if item.kind === "host"}
            <Accordion.Root type="single">
              <Accordion.Item value={`host:${item.entry.id}`} class="border-0">
                <div class="grid grid-cols-[1fr_auto] items-center gap-3">
                  <p class="min-w-0 break-words" data-status={item.entry.level}>
                    <time datetime={new Date(item.time).toISOString()}
                      >{new Date(item.time).toLocaleTimeString(activeUiLanguage)}</time
                    >
                    · {uiTranslate(`diagnosticLog.${item.entry.level}`)} · {uiTranslate(
                      `diagnosticLog.hostEvents.${item.entry.code}`,
                      { defaultValue: item.entry.code },
                    )}
                  </p>
                  <Accordion.Trigger
                    class="w-8 flex-none justify-center py-1"
                    title={uiTranslate("diagnostics.details")}
                    aria-label={`${uiTranslate(`diagnosticLog.${item.entry.level}`)} · ${uiTranslate(`diagnosticLog.hostEvents.${item.entry.code}`, { defaultValue: item.entry.code })}`}
                  />
                </div>
                <Accordion.Content class="pb-1"
                  ><pre class="overflow-auto rounded bg-muted p-2">{JSON.stringify(
                      item.entry,
                      null,
                      2,
                    )}</pre></Accordion.Content
                >
              </Accordion.Item>
            </Accordion.Root>
          {:else}
            <p data-status={item.entry.level}>
              <time datetime={new Date(item.time).toISOString()}
                >{new Date(item.time).toLocaleTimeString(activeUiLanguage)}</time
              >
              · {uiTranslate(`diagnosticLog.${item.entry.level}`)}
              · {sourceName(entrySource(item.entry.kind))} · {uiTranslate(
                `diagnosticLog.event.${item.entry.kind}`,
              )}
            </p>
            {#if item.entry.detail !== undefined}
              <p class="wrap-break-word whitespace-pre-wrap">{item.entry.detail}</p>
            {/if}
          {/if}
        </li>
      {/each}
    </ol>
  {/if}
</section>

{#if recentAlerts.length > 0}
  <section class="space-y-2 border-t pt-3" aria-labelledby="recent-alerts-title">
    <div class="flex items-center justify-between gap-2">
      <h2 id="recent-alerts-title" class="text-sm font-semibold">
        {uiTranslate("diagnosticLog.recentAlerts")}
      </h2>
      <Button
        size="icon-sm"
        variant="outline"
        title={uiTranslate("diagnosticLog.copyAlerts")}
        aria-label={uiTranslate("diagnosticLog.copyAlerts")}
        onclick={() => copy(recentAlerts)}><Copy aria-hidden="true" /></Button
      >
    </div>
    <ol
      class="max-h-64 select-text space-y-1 overflow-y-auto text-sm"
      aria-label={uiTranslate("diagnosticLog.recentAlerts")}
    >
      {#each recentAlerts.slice().reverse() as alert}
        <li
          data-status={alert.severity === "alarm"
            ? "error"
            : alert.severity === "alert"
              ? "warning"
              : "info"}
        >
          <time datetime={new Date(alert.time).toISOString()}
            >{new Date(alert.time).toLocaleTimeString(activeUiLanguage)}</time
          >
          · {alert.key}
          {#if alert.severity}
            · {uiTranslate(`live.severity.${alert.severity}`)}{/if}
          {#if !alert.display}
            · {uiTranslate("live.audioOnly")}{/if}
        </li>
      {/each}
    </ol>
  </section>
{/if}
