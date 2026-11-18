import { type EncounterTriggers, type RuleContext, callout } from "$src/content/api";

import { endKefkaPhase, inP3 } from "./phase";
import { readDancingMadOptions } from "./settings";
import type { Accretion, InLine, State } from "./state";

type World = RuleContext["world"];
type HealOrder = ReturnType<typeof readDancingMadOptions>["accretion"];
type Target = { id: string; name: string };
const lineEffects = ["BBC", "BBD", "BBE"] as const;
const lines: Readonly<Partial<Record<string, InLine["number"]>>> = { BBC: 1, BBD: 2, BBE: 3 };

function targetsByPriority(accretion: Accretion, world: World, order: HealOrder) {
  const first: Target[] = [];
  const second: Target[] = [];
  for (const [id, name] of Object.entries(accretion.active)) {
    const actor = world.actor(id);
    const line = accretion.lines[id]?.number;
    if (order === "line" ? line === 1 : actor.isRole("healer")) {
      first.push({ id, name });
    } else if (order === "line" ? line === 2 : actor.isRole("dps")) {
      second.push({ id, name });
    }
  }
  return {
    first: first.length === 1 ? first[0] : undefined,
    second: second.length === 1 ? second[0] : undefined,
  };
}

function linePreview(accretion: Accretion, world: World, order: HealOrder) {
  const own = accretion.lines[world.player.id ?? ""];
  if (own === undefined) {
    return undefined;
  }
  const options = { severity: "info", durationMs: 5000 } as const;
  const number = own.number;
  if (world.player.isRole("healer")) {
    const { first, second } = targetsByPriority(accretion, world, order);
    if (first !== undefined && second !== undefined && first.name !== "" && second.name !== "") {
      const selfSecond = world.player.matches(second.id) ? "second" : "neither";
      const self = world.player.matches(first.id) ? "first" : selfSecond;
      return callout("accretionHealingOrder", {
        ...options,
        values: {
          number,
          first: first.name,
          second: second.name,
          self,
        },
      });
    }
  }
  const partners = Object.entries(accretion.lines)
    .filter(([id, line]) => !world.player.matches(id) && line.number === number && line.name !== "")
    .map(([, line]) => line.name);
  return partners.length === 0
    ? callout("accretionLine", { ...options, values: { number } })
    : callout("accretionLinePartners", {
        ...options,
        values: { number, players: partners.join(", ") },
      });
}

function nextHeal(accretion: Accretion, world: World, order: HealOrder) {
  const active = Object.entries(accretion.active);
  if (active.length === 0) {
    return undefined;
  }
  const severity = world.player.isRole("healer") ? "alert" : "info";
  if (active.length === 1) {
    const [id, name] = active[0] ?? [];
    if (world.player.matches(id)) {
      return callout("accretionHealYou", { severity });
    }
    if (name !== undefined && name !== "") {
      return callout("accretionHealTarget", { severity, values: { player: name } });
    }
  }
  const { first, second } = targetsByPriority(accretion, world, order);
  if (first !== undefined && second !== undefined && first.name !== "") {
    return world.player.matches(first.id)
      ? callout("accretionHealYou", { severity })
      : callout("accretionHealTarget", { severity, values: { player: first.name } });
  }
  return callout("accretionCheckTarget", { severity });
}

export const accretionTriggers: EncounterTriggers<State> = [
  {
    id: "accretion-in-line",
    eventKind: "GainsEffect",
    match: { effectId: lineEffects },
    condition: inP3,
    updateState: ({ state, event, world }) => {
      const id = world.actor(event.targetId).id;
      const number = lines[event.effectId];
      if (id === undefined || number === undefined) {
        return state;
      }
      return {
        ...state,
        accretion: {
          ...state.accretion,
          lines: {
            ...state.accretion.lines,
            [id]: { number, name: event.target },
          },
        },
      };
    },
  },
  {
    id: "accretion-targets",
    eventKind: "GainsEffect",
    match: { effectId: "644" },
    condition: inP3,
    updateState: ({ state, event, world }) => {
      const id = world.actor(event.targetId).id;
      if (id === undefined) {
        return state;
      }
      const observed = state.accretion.observedTargets;
      return {
        ...state,
        accretion: {
          ...state.accretion,
          active: { ...state.accretion.active, [id]: event.target },
          observedTargets: observed.includes(id) ? observed : [...observed, id],
        },
      };
    },
  },
  {
    id: "accretion-preview",
    eventKind: "GainsEffect",
    match: { effectId: lineEffects },
    condition: inP3,
    delayMs: 200,
    suppressMs: 1000,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, world, context }) => {
      const alert = linePreview(
        state.accretion,
        world,
        readDancingMadOptions(context.options).accretion,
      );
      return alert === undefined ? undefined : { alerts: [alert] };
    },
  },
  {
    id: "accretion-cleared",
    eventKind: "LosesEffect",
    match: { effectId: "644" },
    condition: inP3,
    updateState: ({ state, event, world }) => {
      const id = world.actor(event.targetId).id;
      if (id === undefined || state.accretion.active[id] === undefined) {
        return state;
      }
      const { [id]: _removed, ...active } = state.accretion.active;
      return { ...state, accretion: { ...state.accretion, active } };
    },
  },
  {
    id: "accretion-next-heal",
    eventKind: "GainsEffect",
    match: { effectId: "D2C" },
    condition: ({ state }) => inP3({ state }) && Object.keys(state.accretion.active).length > 0,
    delayMs: ({ event }) => event.durationMs,
    suppressMs: 1000,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, world, context }) => {
      const alert = nextHeal(
        state.accretion,
        world,
        readDancingMadOptions(context.options).accretion,
      );
      return alert === undefined ? undefined : { alerts: [alert] };
    },
  },
];
