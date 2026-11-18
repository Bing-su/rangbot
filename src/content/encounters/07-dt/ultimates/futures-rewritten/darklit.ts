import { type EncounterTriggers, type RuleContext, callout, responses } from "$src/content/api";

import { endOracleMechanic, frost, oracle } from "./oracle-phase";
import { futuresParty } from "./party";
import { readFuturesOptions } from "./settings";
import type { DarklitChain, PartyActor, State } from "./state";

type World = RuleContext["world"];
type ChainContext = RuleContext<"Tether", State>;
type Alert = ReturnType<typeof callout>;
type Groups = ReturnType<typeof groupsFromChains>;
const darklitActive = ({ state }: { state: Pick<State, "oracle"> }) => state.oracle === "darklit";

function nextChain({
  event,
  state,
  world,
}: Pick<ChainContext, "event" | "state" | "world">): DarklitChain | undefined {
  const first = world.actor(event.sourceId).id;
  const second = world.actor(event.targetId).id;
  if (
    first === undefined ||
    second === undefined ||
    first === second ||
    state.darklit.chains.length >= 4
  ) {
    return undefined;
  }
  if (
    state.darklit.chains.some(
      ([a, b]) => (a.id === first && b.id === second) || (a.id === second && b.id === first),
    )
  ) {
    return undefined;
  }
  return [
    { id: first, name: event.source || null },
    { id: second, name: event.target || null },
  ];
}

function adjacent(chains: readonly DarklitChain[], first: string, second: string): boolean {
  return chains.some(
    ([a, b]) => (a.id === first && b.id === second) || (a.id === second && b.id === first),
  );
}

function groupsFromChains(chains: readonly DarklitChain[], world: World) {
  const towerPlayers = [...new Map(chains.flat().map((actor) => [actor.id, actor])).values()];
  // Four undirected edges with four degree-two vertices establish the cycle.
  if (
    towerPlayers.length !== 4 ||
    towerPlayers.some(
      ({ id }) =>
        chains.filter(([first, second]) => first.id === id || second.id === id).length !== 2,
    )
  ) {
    return undefined;
  }
  const party = futuresParty(world);
  if (
    party === undefined ||
    towerPlayers.some(({ id }) => !party.some((member) => member.id === id))
  ) {
    return undefined;
  }
  const baitPlayers = party.filter(({ id }) => !towerPlayers.some((player) => player.id === id));
  return { towerPlayers, baitPlayers };
}

function roleOf(world: World, id: string) {
  return world.player.matches(id) ? world.player.role() : world.actor(id).role();
}

function roles(players: readonly PartyActor[], world: World) {
  const tanks = players.filter(({ id }) => roleOf(world, id) === "tank");
  const healers = players.filter(({ id }) => roleOf(world, id) === "healer");
  const damage = players.filter(({ id }) => roleOf(world, id) === "dps");
  const [tank] = tanks;
  const [healer] = healers;
  if (
    tanks.length !== 1 ||
    healers.length !== 1 ||
    damage.length !== 2 ||
    tank === undefined ||
    healer === undefined
  ) {
    return undefined;
  }
  return { tank, healer, damage };
}

function strategy(chains: readonly DarklitChain[], groups: NonNullable<Groups>, world: World) {
  const towers = roles(groups.towerPlayers, world);
  const bait = roles(groups.baitPlayers, world);
  if (towers === undefined || bait === undefined) {
    return undefined;
  }
  const { tank, healer, damage } = towers;
  const bowtie = damage.every(
    ({ id }) => adjacent(chains, id, tank.id) && adjacent(chains, id, healer.id),
  );
  if (bowtie) {
    return { north: [tank.id, healer.id], swap: null, bait };
  }
  const [swap, ambiguous] = damage.filter(({ id }) => adjacent(chains, id, tank.id));
  if (swap === undefined || ambiguous !== undefined) {
    return undefined;
  }
  return { north: [healer.id, swap.id], swap: { tank, damage: swap }, bait };
}

function towerAdvice(plan: ReturnType<typeof strategy>, world: World, durationMs: number): Alert {
  if (plan === undefined) {
    return callout("darklitTower", { durationMs });
  }
  if (plan.swap === null) {
    return callout("darklitTowerNoSwap", { durationMs, severity: "info" });
  }
  const { tank, damage } = plan.swap;
  if (tank.name === null || damage.name === null) {
    return callout("darklitTower", { durationMs });
  }
  const partner = world.player.matches(tank.id) ? damage.name : null;
  const localSwap = world.player.matches(damage.id) ? tank.name : partner;
  return localSwap === null
    ? callout("darklitTowerOtherSwap", {
        durationMs,
        severity: "info",
        values: { first: damage.name, second: tank.name },
      })
    : callout("darklitTowerSwap", { durationMs, values: { partner: localSwap } });
}

function initialAdvice(
  chains: readonly DarklitChain[],
  world: World,
  detailed: boolean,
): Alert | undefined {
  const groups = groupsFromChains(chains, world);
  const plan = detailed && groups !== undefined ? strategy(chains, groups, world) : undefined;
  const durationMs = 9000;
  if (chains.some((chain) => chain.some(({ id }) => world.player.matches(id)))) {
    return towerAdvice(plan, world, durationMs);
  }
  if (groups === undefined || !groups.baitPlayers.some(({ id }) => world.player.matches(id))) {
    return undefined;
  }
  if (plan === undefined) {
    return callout("baitCleave", { durationMs });
  }
  const role = world.player.role();
  if (role === "tank" || role === "healer") {
    return callout("baitCleave", { durationMs, severity: "info" });
  }
  const other = plan.bait.damage.find(({ id }) => !world.player.matches(id));
  return other === undefined || other.name === null
    ? callout("baitCleave", { durationMs })
    : callout("darklitBaitPartner", { durationMs, values: { partner: other.name } });
}

function stackSwap({ id, name }: PartyActor, world: World, durationMs: number): Alert | undefined {
  const stackRole = roleOf(world, id);
  const myRole = world.player.role();
  if (stackRole === undefined || myRole === undefined) {
    return undefined;
  }
  const swapRole = { tank: "melee", healer: "ranged", dps: "support" }[stackRole];
  if (world.player.matches(id)) {
    return callout("darklitStackYouSwap", { durationMs, values: { swapRole } });
  }
  if ((stackRole === "dps") === (myRole === "dps") || name === null) {
    return undefined;
  }
  return callout("darklitStackOtherSwap", { durationMs, values: { player: name, swapRole } });
}

function stackAdvice(state: State["darklit"], world: World, detailed: boolean): Alert | undefined {
  const { chains, stacks } = state;
  const groups = groupsFromChains(chains, world);
  if (groups === undefined || !groups.baitPlayers.some(({ id }) => world.player.matches(id))) {
    return undefined;
  }
  const [baitStack, ambiguousBait] = groups.baitPlayers.filter(({ id }) => stacks.includes(id));
  if (baitStack === undefined || ambiguousBait !== undefined) {
    return undefined;
  }
  const durationMs = 7000;
  const self = world.player.matches(baitStack.id);
  const generic = self ? callout("darklitStackOnYou", { severity: "info", durationMs }) : undefined;
  const plan = detailed ? strategy(chains, groups, world) : undefined;
  const [towerStack, ambiguousTower] = groups.towerPlayers.filter(({ id }) => stacks.includes(id));
  if (plan === undefined || towerStack === undefined || ambiguousTower !== undefined) {
    return generic;
  }
  const bothNorth = roleOf(world, baitStack.id) !== "dps";
  if (bothNorth !== plan.north.includes(towerStack.id)) {
    return self ? callout("darklitStackNoSwap", { severity: "info", durationMs }) : undefined;
  }
  return stackSwap(baitStack, world, durationMs) ?? generic;
}

export const darklitTriggers: EncounterTriggers<State> = [
  {
    id: "akh-rhai-move",
    eventKind: "GainsEffect",
    match: { effectId: "8E1" },
    condition: darklitActive,
    suppressMs: 1000,
    delayMs: 4700,
    task: { cancelOn: endOracleMechanic },
    alert: callout("moveAway"),
  },
  {
    id: "darklit-dragonsong",
    eventKind: "StartsUsing",
    match: { source: oracle, abilityId: "9D6D" },
    response: responses.bigAoe(),
  },
  {
    id: "darklit-dark-water",
    eventKind: "GainsEffect",
    match: { effectId: "99D" },
    condition: ({ state, event }) =>
      darklitActive({ state }) && !state.darklit.stacks.includes(event.targetId),
    updateState: ({ state, event }) => ({
      ...state,
      darklit: { ...state.darklit, stacks: [...state.darklit.stacks, event.targetId] },
    }),
  },
  {
    id: "darklit-stack-swaps",
    eventKind: "Tether",
    match: { id: "006E" },
    // Admit the delayed call only on the fourth distinct edge, before collection commits it.
    condition: (context) =>
      darklitActive(context) &&
      context.state.darklit.chains.length === 3 &&
      nextChain(context) !== undefined,
    delayMs: 2000,
    task: { cancelOn: endOracleMechanic },
    postRun: ({ state, world, context }) => {
      const alert = stackAdvice(
        state.darklit,
        world,
        readFuturesOptions(context.options).darklit === "healerPlantNW",
      );
      return alert === undefined ? undefined : { alerts: [alert] };
    },
  },
  {
    id: "darklit-chains",
    eventKind: "Tether",
    match: { id: "006E" },
    condition: darklitActive,
    postRun: ({ event, state, world, context }) => {
      const chain = nextChain({ event, state, world });
      if (chain === undefined) {
        return undefined;
      }
      const chains = [...state.darklit.chains, chain];
      const next = { ...state, darklit: { ...state.darklit, chains } };
      if (chains.length < 4) {
        return { state: next };
      }
      const alert = initialAdvice(
        chains,
        world,
        readFuturesOptions(context.options).darklit === "healerPlantNW",
      );
      return alert === undefined ? { state: next } : { state: next, alerts: [alert] };
    },
  },
  {
    id: "darklit-spirit-taker",
    eventKind: "StartsUsing",
    match: { source: oracle, abilityId: "9D60" },
    condition: darklitActive,
    delayMs: 500,
    task: { cancelOn: endOracleMechanic },
    response: responses.spread({ durationMs: 2000 }),
  },
  {
    id: "darklit-hallowed-wings",
    eventKind: "StartsUsing",
    match: { source: frost, abilityId: ["9D23", "9D24"] },
    condition: darklitActive,
    delayMs: 1000,
    task: { cancelOn: endOracleMechanic },
    postRun: ({ event }) => ({
      alerts: [
        callout("darklitWingStacks", {
          severity: "info",
          values: { dir: event.abilityId === "9D23" ? "E" : "W" },
        }),
      ],
    }),
  },
];
