<script lang="ts">
  import { hostSpike } from "$src/host/host-spike";
  import { CircleHelp } from "@lucide/svelte";
  import type { TFunction } from "i18next";
  import { onMount } from "svelte";

  import * as Accordion from "./shadcn/components/ui/accordion";
  import * as AlertDialog from "./shadcn/components/ui/alert-dialog";
  import { Button } from "./shadcn/components/ui/button";
  import { Checkbox } from "./shadcn/components/ui/checkbox";
  import * as Popover from "./shadcn/components/ui/popover";

  type Inventory = Parameters<Parameters<typeof hostSpike.listenPacketCapture>[0]>[0];
  type Layout = NonNullable<Inventory["layouts"]>[number];

  let inventory: Inventory | undefined = $state(),
    selected = $state<string[]>([]),
    commandFailed = $state(false);
  let replayStatus: Parameters<Parameters<typeof hostSpike.listenPacketCapture>[1]>[0] =
    $state("Idle");

  const { translate, showDiagnostics }: { translate: TFunction; showDiagnostics: () => void } =
      $props(),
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
          captureOnly = inventory?.captureOnlyGroups.includes(group) === true;
        return {
          group,
          layouts,
          received,
          state: captureOnly ? ("captureOnly" as const) : groupStatus(layouts, received),
        };
      });
      return statusOrder.flatMap((state) => groups.filter((row) => row.state === state));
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
      group === "MapEffectSingle" ? translate("app.capture.mapEffectSingle") : group,
    send = (command: Parameters<typeof hostSpike.requestPacketCapture>[0]) => {
      commandFailed = !hostSpike.requestPacketCapture(command);
    },
    start = () => {
      if (inventory?.build && inventory.region && selected.length > 0) {
        send({ build: inventory.build, region: inventory.region, groups: selected });
      }
    };

  onMount(() =>
    hostSpike.listenPacketCapture(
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
    ),
  );
</script>

{#snippet stateLabel(state: (typeof statusOrder)[number])}
  <span class={isIssue(state) ? "font-semibold text-foreground" : "text-muted-foreground"}>
    {translate(`app.capture.${state}`)}
  </span>
{/snippet}

<div class="max-w-4xl space-y-5 text-sm">
  <section class="space-y-2.5" aria-labelledby="packet-capture-title">
    <h2 id="packet-capture-title" class="sr-only">{translate("app.capture.title")}</h2>
    {#if inventory}
      <div
        class="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1 text-xs text-muted-foreground"
      >
        <p class="font-medium text-foreground tabular-nums">
          {inventory.region ?? "—"} · {inventory.build ?? "—"}
        </p>
        {#if inventory.layouts}
          <p>{translate("app.capture.summary", summary)}</p>
        {:else}
          <p>{translate("app.packetProfile.ProfileUnavailable")}</p>
        {/if}
      </div>
    {/if}
    <p role="status" class={status === "Idle" ? "sr-only" : "text-sm text-muted-foreground"}>
      {#if status === undefined}
        {translate("app.hostWaiting")}
      {:else if status !== "Idle"}
        {translate(`app.capture.${status}`)}
      {/if}
    </p>
    {#if status === undefined}
      <Button size="sm" variant="outline" onclick={showDiagnostics}>
        {translate("app.tabDiagnostics")}
      </Button>
    {/if}

    {#if hasSample}
      <div class="flex flex-wrap items-center gap-2">
        <Button onclick={() => send("save")}>
          {translate(status === "Recording" ? "app.capture.stopAndSave" : "app.capture.save")}
        </Button>
        {#if status === "Recording"}
          <Button variant="outline" onclick={() => send("stop")}>
            {translate("app.capture.stop")}
          </Button>
        {/if}
        <AlertDialog.Root>
          <AlertDialog.Trigger>
            {#snippet child({ props })}
              <Button {...props} variant="ghost">{translate("app.capture.discard")}</Button>
            {/snippet}
          </AlertDialog.Trigger>
          <AlertDialog.Content>
            <AlertDialog.Header>
              <AlertDialog.Title>{translate("app.capture.discard")}</AlertDialog.Title>
              <AlertDialog.Description
                >{translate("app.capture.discardConfirm")}</AlertDialog.Description
              >
            </AlertDialog.Header>
            <AlertDialog.Footer>
              <AlertDialog.Cancel>{translate("app.capture.cancel")}</AlertDialog.Cancel>
              <AlertDialog.Action variant="destructive" onclick={() => send("discard")}>
                {translate("app.capture.discard")}
              </AlertDialog.Action>
            </AlertDialog.Footer>
          </AlertDialog.Content>
        </AlertDialog.Root>
      </div>
      {#if inventory && inventory.samples.length > 0}
        <ul
          aria-label={translate("app.capture.samples")}
          class="space-y-1 text-xs text-muted-foreground"
        >
          {#each inventory.samples as sample (sample.family)}
            <li>
              <code>{displayName(sample.family)}</code> ·
              {sample.captureOnly
                ? translate("app.capture.receivedCount", { count: sample.matching })
                : translate("app.capture.sampleCount", sample)}
            </li>
          {/each}
        </ul>
      {/if}
    {:else}
      <div class="flex flex-wrap items-center gap-2">
        <Button disabled={selected.length === 0 || !inventory?.layouts} onclick={start}>
          {translate("app.capture.start")}
        </Button>
        {#if selected.length > 0}
          <span class="text-xs text-muted-foreground">
            {translate("app.capture.selected", { count: selected.length })}
          </span>
        {/if}
      </div>
    {/if}
    <p class="text-xs text-muted-foreground">{translate("app.capture.privacy")}</p>
    {#if inventory}
      <div class="overflow-x-auto">
        <table class="w-full border-collapse text-left text-sm">
          <caption class="sr-only">{translate("app.capture.inventory")}</caption>
          <thead class="border-y text-xs text-muted-foreground">
            <tr>
              <th scope="col" class="w-9 px-2 py-2">
                <Checkbox
                  aria-label={translate(
                    allSelected ? "app.capture.clearSelection" : "app.capture.selectAll",
                  )}
                  checked={allSelected}
                  indeterminate={selected.length > 0 && !allSelected}
                  disabled={selectable.length === 0 || hasSample}
                  onCheckedChange={(checked) => (selected = checked ? selectable : [])}
                />
              </th>
              <th scope="col" class="px-2 py-2">{translate("app.capture.packet")}</th>
              <th scope="col" class="hidden px-2 py-2 text-right sm:table-cell"
                >{translate("app.capture.received")}</th
              >
              <th scope="col" class="hidden px-2 py-2 sm:table-cell"
                >{translate("app.capture.length")}</th
              >
              <th scope="col" class="hidden px-2 py-2 sm:table-cell"
                >{translate("app.capture.state")}</th
              >
            </tr>
          </thead>
          <tbody>
            {#each rows as row (row.group)}
              <tr class="border-b align-top hover:bg-muted/50">
                <td class="px-2 py-2">
                  <Checkbox
                    aria-label={translate("app.capture.selectPacket", {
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
                                      .toUpperCase()} ·
                                    {layout.expectedPayloadBytes} → {layout.lastMismatchBytes ??
                                      layout.actualPayloadBytes ??
                                      "—"} B ·
                                    {layout.received} · {translate(
                                      `app.capture.${layoutStatus(layout)}`,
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
                            aria-label={translate("app.capture.helpLabel", {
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
                        aria-label={translate("app.capture.helpLabel", {
                          packet: displayName(row.group),
                        })}
                      >
                        <Popover.Title>{displayName(row.group)}</Popover.Title>
                        <Popover.Description class="text-sm leading-relaxed">
                          {translate(`app.capture.help.${row.group}`, {
                            defaultValue: translate("app.capture.helpUnavailable"),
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
                      <span class="text-muted-foreground">
                        {translate("app.capture.receivedCount", { count: row.received })}
                      </span>
                    {/if}
                  </div>
                </th>
                <td class="hidden px-2 py-2 text-right tabular-nums sm:table-cell"
                  >{row.layouts.length > 0 ? row.received : "—"}</td
                >
                <td class="hidden px-2 py-2 text-xs tabular-nums sm:table-cell">
                  {#if row.layouts.length === 1 && row.layouts[0]}
                    {@const layout = row.layouts[0]}
                    {layout.expectedPayloadBytes} → {layout.lastMismatchBytes ??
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
              </tr>
            {/each}
          </tbody>
        </table>
      </div>
    {/if}
  </section>

  <section aria-label={translate("app.capture.replay")}>
    <div class="flex flex-wrap items-center gap-2">
      <Button
        variant="outline"
        disabled={status === undefined || replayStatus === "Running"}
        onclick={() => send("replay")}
      >
        {translate("app.capture.replay")}
      </Button>
      <span role="status">
        {replayStatus === "Idle" ? "" : translate(`app.capture.replay${replayStatus}`)}
      </span>
    </div>
  </section>
  {#if commandFailed}
    <p role="alert" class="text-destructive">{translate("app.capture.commandFailed")}</p>
  {/if}
</div>
