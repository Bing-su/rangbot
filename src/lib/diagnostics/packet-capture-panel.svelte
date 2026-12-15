<script lang="ts">
  import { hostClient } from "$src/host/host-client";
  import * as Accordion from "$src/lib/shadcn/components/ui/accordion";
  import * as AlertDialog from "$src/lib/shadcn/components/ui/alert-dialog";
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import { Checkbox } from "$src/lib/shadcn/components/ui/checkbox";
  import * as Popover from "$src/lib/shadcn/components/ui/popover";
  import ArrowDownToLine from "@lucide/svelte/icons/arrow-down-to-line";
  import ChevronDown from "@lucide/svelte/icons/chevron-down";
  import CircleHelp from "@lucide/svelte/icons/circle-help";
  import Play from "@lucide/svelte/icons/play";
  import Save from "@lucide/svelte/icons/save";
  import Square from "@lucide/svelte/icons/square";
  import Trash2 from "@lucide/svelte/icons/trash-2";
  import Upload from "@lucide/svelte/icons/upload";
  import type { TFunction } from "i18next";
  import { onMount } from "svelte";

  type Inventory = Parameters<Parameters<typeof hostClient.listenPacketCapture>[0]>[0];
  type Layout = NonNullable<Inventory["layouts"]>[number];

  let inventory: Inventory | undefined = $state(),
    selected = $state<string[]>([]),
    commandFailed = $state(false);
  let replayStatus: Parameters<Parameters<typeof hostClient.listenPacketCapture>[1]>[0] =
    $state("Idle");

  const {
      translate,
      language,
      showDiagnostics,
    }: {
      translate: TFunction;
      language: string;
      showDiagnostics: () => void;
    } = $props(),
    numbers = $derived(new Intl.NumberFormat(language)),
    status = $derived(inventory?.status),
    hasSample = $derived(status === "Recording" || status === "Ready" || status === "SaveFailed"),
    issueStates = ["mismatch", "rejected", "deliveryFailed"] as const,
    statusOrder = [
      ...issueStates,
      "unseen",
      "partial",
      "noOutput",
      "healthy",
      "captureOnly",
      "unsupported",
    ] as const,
    isIssue = (state: (typeof statusOrder)[number]) => issueStates.some((issue) => issue === state),
    layoutStatus = (layout: Layout) => {
      if (layout.lengthMismatches > 0) {
        return "mismatch";
      }
      if (layout.decodeRejected > 0) {
        return "rejected";
      }
      if (layout.queueRejected > 0) {
        return "deliveryFailed";
      }
      if (layout.received === 0) {
        return "unseen";
      }
      return layout.produced > 0 ? "healthy" : "noOutput";
    },
    groupStatus = (layouts: Layout[], received: number): (typeof statusOrder)[number] => {
      if (layouts.length === 0) {
        return "unsupported";
      }
      const statuses = new Set(layouts.map(layoutStatus)),
        issue = issueStates.find((state) => statuses.has(state));
      if (issue !== undefined) {
        return issue;
      }
      if (received === 0) {
        return "unseen";
      }
      if (statuses.has("unseen")) {
        return "partial";
      }
      return statuses.has("noOutput") ? "noOutput" : "healthy";
    },
    rows = $derived.by(() => {
      const groups = (inventory?.groups ?? []).map((group) => {
        const layouts = inventory?.layouts?.filter((layout) => layout.group === group) ?? [],
          received = layouts.reduce((total, layout) => total + layout.received, 0),
          captureOnly = inventory?.captureOnlyGroups.includes(group) === true,
          samples =
            inventory?.samples.filter(
              (sample) =>
                sample.family === group ||
                layouts.some((layout) => layout.family === sample.family),
            ) ?? [];
        return {
          group,
          layouts,
          received,
          state: captureOnly ? ("captureOnly" as const) : groupStatus(layouts, received),
          samples,
          sampleCount: {
            matching: samples.reduce((total, sample) => total + sample.matching, 0),
            mismatched: samples.reduce((total, sample) => total + sample.mismatched, 0),
          },
        };
      });
      // Preserve row positions while live counts change so a selected packet stays under the pointer.
      return groups;
    }),
    selectable = $derived(
      rows.filter((row) => row.state !== "unsupported").map((row) => row.group),
    ),
    allSelected = $derived(selectable.length > 0 && selected.length === selectable.length),
    summary = $derived({
      healthy: rows.filter(({ state }) => state === "healthy").length,
      unseen: rows.filter(({ state }) => state === "unseen" || state === "partial").length,
      issues: rows.filter(({ state }) => isIssue(state)).length,
    }),
    displayName = (group: string) =>
      group === "MapEffectSingle" ? translate("packetCapture.mapEffectSingle") : group,
    send = (command: Parameters<typeof hostClient.requestPacketCapture>[0]) => {
      commandFailed = !hostClient.requestPacketCapture(command);
    },
    start = () => {
      if (inventory?.build && inventory.region && selected.length > 0) {
        send({ build: inventory.build, region: inventory.region, groups: selected });
      }
    };

  onMount(() => {
    const stop = hostClient.listenPacketCapture(
      (next) => {
        if (
          inventory?.build !== next.build ||
          inventory?.region !== next.region ||
          next.layouts === null
        ) {
          selected = [];
        }
        inventory = next;
      },
      (next) => (replayStatus = next),
    );
    // The lazy panel requests a fresh snapshot even when the host status has not changed.
    send("status");
    return stop;
  });
</script>

{#snippet stateLabel(state: (typeof statusOrder)[number])}
  <span data-status={state} class={isIssue(state) ? "font-semibold" : "text-muted-foreground"}>
    {translate(`packetCapture.layoutStatus.${state}`)}
  </span>
{/snippet}

<div class="space-y-5 text-sm">
  <section class="space-y-2.5" aria-labelledby="packet-capture-title">
    <h2 id="packet-capture-title" class="sr-only">{translate("packetCapture.title")}</h2>
    {#if inventory}
      <div
        class="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1 text-xs text-muted-foreground"
      >
        <p class="font-medium text-foreground tabular-nums">
          {inventory.region ?? "—"} · {inventory.build ?? "—"}
        </p>
        {#if inventory.layouts}
          <p>{translate("packetCapture.summary", summary)}</p>
        {:else}
          <p>{translate("packetCapture.profile.ProfileUnavailable")}</p>
        {/if}
      </div>
    {/if}
    <p role="status" class="min-h-5 text-sm text-muted-foreground">
      {#if status === undefined}
        {translate("packetCapture.waitingForStatus")}
      {:else if status !== "Idle"}
        {translate(`packetCapture.status.${status}`)}
      {/if}
    </p>
    {#if status === undefined}
      <Button size="sm" variant="outline" onclick={showDiagnostics}>
        {translate("navigation.diagnostics")}
      </Button>
    {/if}

    <div class="flex flex-wrap items-center gap-2">
      <Button
        class="w-52 max-w-full text-xs sm:text-sm"
        disabled={!hasSample && (selected.length === 0 || !inventory?.layouts)}
        onclick={() => (hasSample ? send("save") : start())}
      >
        {#if hasSample}<Save aria-hidden="true" />{:else}<Play aria-hidden="true" />{/if}
        {translate(
          hasSample
            ? status === "Recording"
              ? "packetCapture.stopAndSave"
              : "packetCapture.save"
            : "packetCapture.start",
        )}
      </Button>
      <Button
        size="icon"
        variant="outline"
        disabled={status !== "Recording"}
        title={translate("packetCapture.stop")}
        aria-label={translate("packetCapture.stop")}
        onclick={() => send("stop")}
      >
        <Square aria-hidden="true" />
      </Button>
      <AlertDialog.Root>
        <AlertDialog.Trigger>
          {#snippet child({ props })}
            <Button
              {...props}
              variant="ghost"
              size="icon"
              disabled={!hasSample}
              title={translate("packetCapture.discard")}
              aria-label={translate("packetCapture.discard")}><Trash2 aria-hidden="true" /></Button
            >
          {/snippet}
        </AlertDialog.Trigger>
        <AlertDialog.Content>
          <AlertDialog.Header>
            <AlertDialog.Title>{translate("packetCapture.discard")}</AlertDialog.Title>
            <AlertDialog.Description
              >{translate("packetCapture.discardConfirm")}</AlertDialog.Description
            >
          </AlertDialog.Header>
          <AlertDialog.Footer>
            <AlertDialog.Cancel>{translate("common.cancel")}</AlertDialog.Cancel>
            <AlertDialog.Action variant="destructive" onclick={() => send("discard")}>
              {translate("packetCapture.discard")}
            </AlertDialog.Action>
          </AlertDialog.Footer>
        </AlertDialog.Content>
      </AlertDialog.Root>
      <span class="min-w-20 text-xs text-muted-foreground">
        {translate("packetCapture.selected", { count: selected.length })}
      </span>
    </div>
    <p class="text-xs text-muted-foreground">{translate("packetCapture.privacy")}</p>
    {#if inventory}
      <div class="max-h-[55svh] overflow-auto">
        <table class="w-full min-w-3xl table-fixed border-collapse text-left text-sm">
          <caption class="sr-only">{translate("packetCapture.inventory")}</caption>
          <thead class="sticky top-0 z-10 border-y bg-background text-xs text-muted-foreground">
            <tr>
              <th scope="col" class="w-9 px-2 py-2">
                <Checkbox
                  aria-label={translate(
                    allSelected ? "packetCapture.clearSelection" : "packetCapture.selectAll",
                  )}
                  checked={allSelected}
                  indeterminate={selected.length > 0 && !allSelected}
                  disabled={selectable.length === 0 || hasSample}
                  onCheckedChange={(checked) => (selected = checked ? selectable : [])}
                />
              </th>
              <th scope="col" class="px-2 py-2">{translate("packetCapture.packet")}</th>
              <th scope="col" class="hidden w-16 px-2 py-2 text-right sm:table-cell"
                >{translate("packetCapture.received")}</th
              >
              <th scope="col" class="hidden w-28 px-2 py-2 sm:table-cell"
                >{translate("packetCapture.length")}</th
              >
              <th scope="col" class="hidden w-40 px-2 py-2 sm:table-cell"
                >{translate("packetCapture.state")}</th
              >
              <th scope="col" class="w-56 px-2 py-2">{translate("packetCapture.samples")}</th>
            </tr>
          </thead>
          <tbody>
            {#each rows as row (row.group)}
              <tr class="border-b align-top hover:bg-muted/50">
                <td class="px-2 py-2">
                  <Checkbox
                    aria-label={translate("packetCapture.selectPacket", {
                      packet: displayName(row.group),
                    })}
                    checked={selected.includes(row.group)}
                    disabled={row.state === "unsupported" || hasSample}
                    onCheckedChange={(checked) => {
                      selected = checked
                        ? [...selected, row.group]
                        : selected.filter((group) => group !== row.group);
                    }}
                  />
                </td>
                <th scope="row" class="px-2 py-2 font-medium">
                  <div class="grid grid-cols-[minmax(0,1fr)_auto] items-start gap-1">
                    <div class="min-w-0">
                      {#if row.layouts.length === 0}
                        <span class="wrap-anywhere">{displayName(row.group)}</span>
                      {:else}
                        <Accordion.Root type="single">
                          <Accordion.Item value={row.group} class="border-0">
                            <Accordion.Trigger
                              class="gap-1 py-0 text-left leading-normal wrap-anywhere"
                            >
                              {displayName(row.group)}
                            </Accordion.Trigger>
                            <Accordion.Content class="pb-0">
                              <ul class="mt-1 space-y-1 text-xs font-normal text-muted-foreground">
                                {#each row.layouts as layout (layout.family)}
                                  <li>
                                    <code>{layout.family}</code> · 0x{layout.opcode
                                      .toString(16)
                                      .toUpperCase()} · ≥{layout.minimumPayloadBytes} → {layout.lastMismatchBytes ??
                                      layout.actualPayloadBytes ??
                                      "—"} B ·
                                    {layout.received} · {translate(
                                      `packetCapture.layoutStatus.${layoutStatus(layout)}`,
                                    )}
                                  </li>
                                {/each}
                              </ul>
                            </Accordion.Content>
                          </Accordion.Item>
                        </Accordion.Root>
                      {/if}
                    </div>
                    <!-- Capture-only rows also need instructions before a decoder layout exists. -->
                    <Popover.Root>
                      <Popover.Trigger>
                        {#snippet child({ props })}
                          <Button
                            {...props}
                            variant="ghost"
                            size="icon-sm"
                            class="-mt-1.5 text-muted-foreground"
                            aria-label={translate("packetCapture.helpLabel", {
                              packet: displayName(row.group),
                            })}
                          >
                            <CircleHelp aria-hidden="true" />
                          </Button>
                        {/snippet}
                      </Popover.Trigger>
                      <Popover.Content
                        align="end"
                        collisionPadding={12}
                        role="dialog"
                        class="w-72 max-w-[calc(100vw-1.5rem)] gap-2 text-start"
                        aria-label={translate("packetCapture.helpLabel", {
                          packet: displayName(row.group),
                        })}
                      >
                        <Popover.Title>{displayName(row.group)}</Popover.Title>
                        <Popover.Description class="text-sm leading-relaxed">
                          {translate(`packetCapture.help.${row.group}`, {
                            defaultValue: translate("packetCapture.helpUnavailable"),
                          })}
                        </Popover.Description>
                      </Popover.Content>
                    </Popover.Root>
                  </div>
                  <div
                    class="mt-0.5 flex flex-wrap items-center gap-x-2 gap-y-0.5 text-xs font-normal sm:hidden"
                  >
                    {@render stateLabel(row.state)}
                    {#if row.layouts.length > 0}
                      <span
                        class="inline-flex items-center gap-1 text-muted-foreground tabular-nums"
                      >
                        <ArrowDownToLine class="size-3" aria-hidden="true" />
                        <span class="sr-only">{translate("packetCapture.received")}</span>
                        {numbers.format(row.received)}
                      </span>
                    {/if}
                  </div>
                </th>
                <td class="hidden px-2 py-2 text-right tabular-nums sm:table-cell"
                  >{row.layouts.length > 0 ? numbers.format(row.received) : "—"}</td
                >
                <td class="hidden px-2 py-2 text-xs tabular-nums sm:table-cell">
                  {#if row.layouts.length === 1 && row.layouts[0]}
                    {@const layout = row.layouts[0]}
                    ≥{layout.minimumPayloadBytes} → {layout.lastMismatchBytes ??
                      layout.actualPayloadBytes ??
                      "—"} B
                  {:else if row.layouts.length > 1}
                    {row.layouts.filter((layout) => layout.received > 0).length}/{row.layouts
                      .length}
                  {:else}
                    —
                  {/if}
                </td>
                <td class="hidden px-2 py-2 text-xs sm:table-cell">
                  {@render stateLabel(row.state)}
                </td>
                <td class="px-2 py-2 text-xs tabular-nums">
                  <!-- Summarize variants in one fixed-height row; the popover preserves their individual counts. -->
                  {#if row.samples.length > 0}
                    <Popover.Root>
                      <Popover.Trigger>
                        {#snippet child({ props })}
                          <Button
                            {...props}
                            variant="ghost"
                            class="h-5 w-full justify-start p-0 text-xs font-normal"
                            aria-label={`${translate("packetCapture.samples")} · ${displayName(row.group)}`}
                          >
                            <span
                              class="whitespace-nowrap"
                              data-status={row.sampleCount.mismatched > 0 ? "error" : "healthy"}
                            >
                              {row.state === "captureOnly"
                                ? numbers.format(row.sampleCount.matching)
                                : translate("packetCapture.sampleCount", row.sampleCount)}
                            </span>
                            <ChevronDown class="ml-auto size-3" aria-hidden="true" />
                          </Button>
                        {/snippet}
                      </Popover.Trigger>
                      <Popover.Content
                        align="end"
                        collisionPadding={12}
                        role="dialog"
                        class="w-80 max-w-[calc(100vw-1.5rem)]"
                        aria-label={`${translate("packetCapture.samples")} · ${displayName(row.group)}`}
                      >
                        <Popover.Title>{displayName(row.group)}</Popover.Title>
                        <ul class="space-y-1 text-xs">
                          {#each row.samples as sample (sample.family)}
                            <li data-status={sample.mismatched > 0 ? "error" : "healthy"}>
                              <code>{sample.family}</code> · {sample.captureOnly
                                ? numbers.format(sample.matching)
                                : translate("packetCapture.sampleCount", sample)}
                            </li>
                          {/each}
                        </ul>
                      </Popover.Content>
                    </Popover.Root>
                  {:else}<span class="inline-flex h-5 items-center">—</span>{/if}
                </td>
              </tr>
            {/each}
          </tbody>
        </table>
      </div>
    {/if}
  </section>

  <section aria-label={translate("packetCapture.replay")}>
    <div class="flex flex-wrap items-center gap-2">
      <Button
        variant="outline"
        disabled={status === undefined || replayStatus === "Running"}
        onclick={() => send("replay")}
      >
        <Upload aria-hidden="true" />
        {translate("packetCapture.replay")}
      </Button>
      <span role="status">
        {replayStatus === "Idle" ? "" : translate(`packetCapture.replayStatus.${replayStatus}`)}
      </span>
    </div>
  </section>
  {#if commandFailed}
    <p role="alert" class="text-destructive">{translate("packetCapture.commandFailed")}</p>
  {/if}
</div>
