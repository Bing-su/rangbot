import { callout, isYou } from "$src/content/api";
import type { ContentOptionValues } from "$src/content/api";

import type { Settings, Trigger } from "./settings";
import type { Genesis, GenesisColor, GenesisRole, State } from "./state";

type Strategy = ContentOptionValues<Settings>["pangenesisFirstTower"];
const inGenesis = (state: Readonly<State>) => state.phase === "pangenesis";
const shortRoles = new Set<GenesisRole>(["shortLight", "shortDark"]);
const tiltEffects = ["DF8", "DF9"] as const;

function initialAssignment(genesis: Readonly<Genesis>, playerId: string, strategy: Strategy) {
  const role = genesis.assignments[playerId]?.role;
  if (role === undefined) {
    return [];
  }
  if (role !== "not" && role !== "one") {
    const long = role === "longLight" || role === "longDark";
    return [
      callout(long && strategy === "not" ? `${role}Merge` : role, {
        durationMs: long ? 17000 : 12000,
      }),
    ];
  }
  const partner = Object.entries(genesis.assignments).find(
    ([id, value]) => id !== playerId && value.role === role,
  );
  const player = partner?.[1].name ?? "???";
  if (strategy === "agnostic") {
    return [callout(`genesis${role}`, { durationMs: 12000, values: { player } })];
  }
  const first = role === strategy;
  let tower = first ? "firstTower" : "secondTower";
  if (!first && strategy === "not") {
    tower = "secondTowerMerge";
  }
  return [
    callout(`genesis${role}Tower`, {
      durationMs: first ? 12000 : 17000,
      values: { player, tower },
    }),
  ];
}

function nextTower(genesis: Readonly<Genesis>, playerId: string, strategy: Strategy) {
  const { lastTower, towers, tilt } = genesis;
  const role = genesis.assignments[playerId]?.role;
  if (lastTower === null || role === undefined || tilt === null) {
    return [];
  }
  const swap = tilt === lastTower;
  const switchKey = lastTower === "light" ? "darkTowerSwitch" : "lightTowerSwitch";
  if (towers === 1 && strategy === "not") {
    return role === "not" || shortRoles.has(role) ? [callout(switchKey, { severity: "info" })] : [];
  }
  if (swap) {
    return [callout(switchKey)];
  }
  const shouldRemind =
    strategy !== "agnostic" && (towers !== 1 || role === "one" || shortRoles.has(role));
  return shouldRemind
    ? [callout(lastTower === "light" ? "lightTower" : "darkTower", { severity: "info" })]
    : [];
}

function roleFromEffect(
  effectId: string,
  duration: number,
  count: string,
  prior: GenesisRole | undefined,
): GenesisRole | undefined {
  switch (effectId) {
    case "DF8":
      return duration > 18000 ? "longLight" : "shortLight";
    case "DF9":
      return duration > 18000 ? "longDark" : "shortDark";
    case "E09":
      return Number.parseInt(count, 16) === 1 ? "one" : prior;
    case "E22":
      return prior ?? "not";
    default:
      return prior;
  }
}

export const pangenesisTriggers = [
  {
    id: "pangenesis-assignments",
    eventKind: "GainsEffect",
    match: { effectId: ["E22", "E09", ...tiltEffects] },
    condition: ({ state }) => inGenesis(state) && !state.genesis.called,
    updateState: ({ state, event, world }) => {
      const id = world.actor(event.targetId).id;
      if (id === undefined) {
        return state;
      }
      const { genesis } = state;
      const role = roleFromEffect(
        event.effectId,
        event.durationMs,
        event.count,
        genesis.assignments[id]?.role,
      );
      if (role === undefined) {
        return state;
      }
      return {
        ...state,
        genesis: {
          ...genesis,
          assignments: { ...genesis.assignments, [id]: { role, name: event.target } },
        },
      };
    },
  },
  {
    id: "pangenesis-initial",
    eventKind: "GainsEffect",
    match: { effectId: "E22" },
    condition: ({ state }) => inGenesis(state) && !state.genesis.called,
    delayMs: 500,
    task: { policy: "keepPending", cancelOn: { triggerId: "pallas-phase" } },
    postRun: ({ state, world, context }) => {
      const { genesis } = state;
      const playerId = world.player.id;
      if (playerId === undefined) {
        return {};
      }
      return {
        state: { ...state, genesis: { ...genesis, called: true } },
        alerts: initialAssignment(genesis, playerId, context.options.pangenesisFirstTower),
      };
    },
  },
  {
    id: "pangenesis-tilt-gain",
    eventKind: "GainsEffect",
    match: { effectId: tiltEffects },
    condition: (context) => inGenesis(context.state) && isYou(context),
    updateState: ({ state, event }) => ({
      ...state,
      genesis: { ...state.genesis, tilt: event.effectId === "DF8" ? "light" : "dark" },
    }),
  },
  {
    id: "pangenesis-tilt-lose",
    eventKind: "LosesEffect",
    match: { effectId: tiltEffects },
    condition: (context) => inGenesis(context.state) && isYou(context),
    updateState: ({ state, event }) => {
      const lost = event.effectId === "DF8" ? "light" : "dark";
      return lost === state.genesis.tilt
        ? { ...state, genesis: { ...state.genesis, tilt: null } }
        : state;
    },
  },
  {
    id: "pangenesis-last-tower",
    eventKind: "ActionEffect",
    match: { abilityId: ["8343", "8344"] },
    condition: (context) => inGenesis(context.state) && isYou(context),
    updateState: ({ state, event }) => {
      const lastTower: GenesisColor = event.abilityId === "8343" ? "light" : "dark";
      return { ...state, genesis: { ...state.genesis, lastTower } };
    },
  },
  {
    id: "pangenesis-tower-round",
    eventKind: "ActionEffect",
    match: { abilityId: "8343" },
    condition: ({ state }) => inGenesis(state),
    suppressMs: 3000,
    postRun: ({ state, world }) => {
      const { genesis } = state;
      const towers = genesis.towers + 1;
      const role =
        world.player.id === undefined ? undefined : genesis.assignments[world.player.id]?.role;
      return {
        state: { ...state, genesis: { ...genesis, towers } },
        alerts:
          towers === 3 && role === "not" ? [callout("slimeTethers", { severity: "alarm" })] : [],
      };
    },
  },
  {
    id: "pangenesis-next-tower",
    eventKind: "GainsEffect",
    match: { effectId: "DF8" },
    condition: ({ state }) =>
      inGenesis(state) && state.genesis.lastTower !== null && state.genesis.towers < 3,
    delayMs: 500,
    suppressMs: 3000,
    task: { policy: "keepPending", cancelOn: { triggerId: "pallas-phase" } },
    postRun: ({ state, world, context }) => ({
      alerts:
        world.player.id === undefined
          ? []
          : nextTower(state.genesis, world.player.id, context.options.pangenesisFirstTower),
    }),
  },
] satisfies readonly Trigger[];
