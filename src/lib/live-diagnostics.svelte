<script lang="ts">
  import type { diagnostics } from "$src/diagnostics";
  import type { hostSpike } from "$src/host/host-spike";
  import type { Run } from "$src/settings/act-diagnostics";
  import type { TFunction } from "i18next";

  import { Button } from "./shadcn/components/ui/button";
  import * as Select from "./shadcn/components/ui/select";

  const {
    activeUiLanguage,
    diagnosticEntries,
    hostLogEntries,
    recentAlerts,
    uiTranslate,
    runs,
    filter,
    clearFilter,
  }: {
    activeUiLanguage: string;
    diagnosticEntries: ReturnType<typeof diagnostics.append>;
    hostLogEntries: Parameters<Parameters<typeof hostSpike.listenPluginLog>[0]>[0];
    recentAlerts: ReturnType<typeof diagnostics.appendAlert>;
    uiTranslate: TFunction;
    runs: readonly Run[];
    filter: { runId: string; testId: string } | undefined;
    clearFilter: () => void;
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
    };
  let level: (typeof levels)[number] = $state("all"),
    source: (typeof sources)[number] = $state("all");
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
    );
</script>

<section class="space-y-3" aria-labelledby="recent-alerts-title">
  <h2 id="recent-alerts-title" class="text-lg font-semibold">
    {uiTranslate("app.recentAlerts")}
  </h2>
  {#if recentAlerts.length === 0}
    <p>{uiTranslate("app.recentAlertsEmpty")}</p>
  {:else}
    <ol class="max-h-64 space-y-1 overflow-y-auto" aria-label={uiTranslate("app.recentAlerts")}>
      {#each recentAlerts.slice().reverse() as alert}
        <li>
          <time datetime={new Date(alert.time).toISOString()}
            >{new Date(alert.time).toLocaleTimeString(activeUiLanguage)}</time
          >
          · {alert.key}
          {#if alert.severity}
            · {uiTranslate(`app.severity${alert.severity}`)}{/if}
          {#if !alert.display}
            · {uiTranslate("app.audioOnly")}{/if}
        </li>
      {/each}
    </ol>
  {/if}
</section>
<section class="space-y-3" aria-labelledby="diagnostics-title">
  <h2 id="diagnostics-title" class="text-lg font-semibold">{uiTranslate("app.tabLog")}</h2>
  {#if filter !== undefined}
    <div class="flex flex-wrap items-center gap-2">
      <code>{filter.testId}</code>
      <Button size="sm" variant="outline" onclick={clearFilter}
        >{uiTranslate("diagnostics.all")}</Button
      >
    </div>
  {:else}
    <div class="flex flex-wrap gap-3">
      <div class="grid gap-1">
        <label for="log-level" class="text-sm font-medium">{uiTranslate("diagnostics.level")}</label
        >
        <Select.Root type="single" bind:value={level}>
          <Select.Trigger id="log-level" class="min-w-32">
            {uiTranslate(`diagnostics.${level}`)}
          </Select.Trigger>
          <Select.Content>
            {#each levels as option (option)}
              <Select.Item value={option} label={uiTranslate(`diagnostics.${option}`)} />
            {/each}
          </Select.Content>
        </Select.Root>
      </div>
      <div class="grid gap-1">
        <label for="log-source" class="text-sm font-medium"
          >{uiTranslate("diagnostics.source")}</label
        >
        <Select.Root type="single" bind:value={source}>
          <Select.Trigger id="log-source" class="min-w-32">
            {uiTranslate(`diagnostics.${source}`)}
          </Select.Trigger>
          <Select.Content>
            {#each sources as option (option)}
              <Select.Item value={option} label={uiTranslate(`diagnostics.${option}`)} />
            {/each}
          </Select.Content>
        </Select.Root>
      </div>
    </div>
  {/if}
  {#if visibleEntries.length === 0 && visibleResults.length === 0 && visibleHostEntries.length === 0}
    <p>{uiTranslate("app.diagnosticsEmpty")}</p>
  {:else}
    <ol class="max-h-64 space-y-1 overflow-y-auto" aria-label={uiTranslate("app.diagnosticsTitle")}>
      {#each visibleResults as { result, run } (`${run.runId}:${result.testId}`)}
        <li>
          <details>
            <summary class="cursor-pointer"
              ><time datetime={run.startedAt}
                >{new Date(run.startedAt).toLocaleTimeString(activeUiLanguage)}</time
              >
              · {uiTranslate("diagnostics.test")} · {uiTranslate(`diagnostics.${result.status}`)} ·
              <code>{result.code}</code></summary
            >
            <pre class="overflow-auto rounded bg-muted p-2">{JSON.stringify(result, null, 2)}</pre>
          </details>
        </li>
      {/each}
      {#each visibleHostEntries.slice().reverse() as entry (entry.id)}
        <li>
          <time datetime={new Date(entry.time).toISOString()}
            >{new Date(entry.time).toLocaleTimeString(activeUiLanguage)}</time
          >
          · {uiTranslate(`diagnostics.${entry.level}`)}
          · {uiTranslate(`diagnostics.${entry.source}`)}
          · <code>{entry.code}</code>
        </li>
      {/each}
      {#each visibleEntries as entry}
        <li>
          <time datetime={new Date(entry.time).toISOString()}
            >{new Date(entry.time).toLocaleTimeString(activeUiLanguage)}</time
          >
          · {uiTranslate(`diagnostics.${entry.level}`)}
          · {uiTranslate(`diagnostics.${entrySource(entry.kind)}`)}
          · {uiTranslate(`diagnostics.${entry.kind}`)}
        </li>
      {/each}
    </ol>
  {/if}
</section>
