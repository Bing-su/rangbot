<script lang="ts">
  import logo from "$src/assets/rangbot.svg";
  import type { ConnectionStatus } from "$src/lib/live/live-connection.svelte";
  import { Button } from "$src/lib/shadcn/components/ui/button";
  import { List, Tabs, TabsContent, TabsTrigger } from "$src/lib/shadcn/components/ui/tabs";
  import type { LucideIcon } from "@lucide/svelte";
  import Cable from "@lucide/svelte/icons/cable";
  import CircleOff from "@lucide/svelte/icons/circle-off";
  import Clock from "@lucide/svelte/icons/clock";
  import Loader from "@lucide/svelte/icons/loader";
  import Radio from "@lucide/svelte/icons/radio";
  import Unplug from "@lucide/svelte/icons/unplug";
  import type { Snippet } from "svelte";

  const statusIcons = {
    waitingForAct: Cable,
    unavailable: CircleOff,
    connecting: Loader,
    waiting: Clock,
    ready: Radio,
    lost: Unplug,
  };
  interface Page {
    id: string;
    label: string;
    icon: LucideIcon;
    content: Snippet;
  }

  let {
    selected,
    select,
    features,
    management,
    label,
    status,
    statusLabel,
    diagnosticsLabel,
    openConnectionDiagnostics,
  }: {
    selected: string;
    select: (id: string) => void;
    features: readonly Page[];
    management: readonly Page[];
    label: string;
    status: ConnectionStatus;
    statusLabel: string;
    diagnosticsLabel: string;
    openConnectionDiagnostics: () => void;
  } = $props();
  const StatusIcon = $derived(statusIcons[status]);
</script>

{#snippet links(pages: readonly Page[])}
  {#each pages as page (page.id)}
    <TabsTrigger value={page.id} class="nav-item" aria-label={page.label}>
      <page.icon aria-hidden="true" />
      <span class="nav-label">{page.label}</span>
    </TabsTrigger>
  {/each}
{/snippet}

<Tabs
  value={selected}
  orientation="vertical"
  class="min-h-0 flex-1 gap-3 sm:gap-5"
  onValueChange={select}
>
  <aside class="flex w-12 shrink-0 flex-col border-r pr-2 min-[720px]:w-36">
    <h1 class="mb-3 px-1"><img src={logo} alt="Rangbot" class="size-9" /></h1>
    <List
      aria-label={label}
      class="min-h-0 w-full flex-1 items-stretch justify-start gap-1 bg-transparent p-0 data-vertical:h-auto"
    >
      <div class="min-h-0 flex-1 space-y-1 overflow-y-auto px-0.5">
        {@render links(features)}
      </div>
      <div class="space-y-1 border-t px-0.5 pt-2">
        {@render links(management)}
      </div>
    </List>
    <div class="mt-2 border-t pt-2" aria-live="polite">
      <Button
        variant="ghost"
        class="connection-link h-auto min-h-9 w-full px-1 text-left text-xs whitespace-normal min-[720px]:justify-start"
        aria-label={`${diagnosticsLabel} · ${statusLabel}`}
        onclick={openConnectionDiagnostics}
      >
        <StatusIcon
          aria-hidden="true"
          class={status === "lost" ? "text-destructive" : "text-muted-foreground"}
        />
        <span class="nav-label">{statusLabel}</span>
      </Button>
    </div>
  </aside>
  {#each [...features, ...management] as page (page.id)}
    <TabsContent value={page.id} class="min-h-0 min-w-0 flex-1 overflow-y-auto">
      {#if selected === page.id}
        {@render page.content()}
      {/if}
    </TabsContent>
  {/each}
</Tabs>
