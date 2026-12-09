import { type EncounterTriggers, type RuleContext, callout, cardinals } from "$src/content/api";

import type { Cleave, State } from "./state";

const feverDirections = new Map([
  ["A70A", "N"],
  ["A70B", "S"],
  ["A70C", "W"],
  ["A70D", "E"],
]);

const isBoss = ({ id }: Cleave) => id === "A724" || id === "A725";

function observeHustle({ state, event }: RuleContext<"StartsUsing" | "ActionEffect", State>) {
  // Back-up Dance also occurs during the first Frogtourage, before Hustle begins.
  if (event.abilityId === "A778" && state.hustleWave === null) {
    return state;
  }
  const wave = event.abilityId === "A770" ? 0 : 3;
  if (state.hustleWave !== null && state.hustleWave >= wave) {
    return state;
  }
  return { ...state, hustleWave: wave, hustle: [] };
}

function cloneSafe({ id, heading }: Cleave) {
  if (heading === "") {
    return [];
  }
  const left = id === "A776";
  const adjusted = (heading + ((left ? -1 : 1) * Math.PI) / 8) % Math.PI;
  const facing = (Math.round(2 - (adjusted * 2) / Math.PI) + 4) % 4;
  return [cardinals[facing], cardinals[(facing + (left ? 1 : 3)) % 4]];
}

function hustleSafe(cleaves: readonly Cleave[], wave: number) {
  const boss = cleaves.find(isBoss);
  if (wave === 2) {
    if (boss === undefined) {
      return undefined;
    }
    return boss.id === "A725" ? "E" : "W";
  }
  const [first, second] = cleaves.filter((cleave) => !isBoss(cleave));
  if (first === undefined || second === undefined) {
    return undefined;
  }
  const shared = cloneSafe(first).filter((direction) => cloneSafe(second).includes(direction));
  if (wave < 2) {
    return shared[0];
  }
  const center = shared.at(-1);
  if (boss === undefined || (center !== "N" && center !== "S")) {
    return undefined;
  }
  return center + center + (boss.id === "A725" ? "E" : "W");
}

export const dances = [
  {
    id: "fever-collect",
    eventKind: "StartsUsing",
    match: { abilityId: ["A70A", "A70B", "A70C", "A70D"], source: "Frogtourage" },
    updateState: ({ state, event }) => {
      const direction = feverDirections.get(event.abilityId);
      return direction === undefined ? state : { ...state, fever: [...state.fever, direction] };
    },
  },
  {
    id: "lets-dance",
    eventKind: "StartsUsing",
    match: { abilityId: ["A76A", "A390"], source: "Dancing Green" },
    postRun: ({ state, event }) => {
      const durationMs = event.abilityId === "A76A" ? 23000 : 18000;
      const next = { ...state, fever: [] };
      if (state.fever.length !== 8) {
        return {
          state: next,
          diagnostic: "insufficientEvidence",
          alerts: [callout("unknown", { severity: "info", durationMs })],
        };
      }
      const values = Object.fromEntries(state.fever.map((dir, index) => [`d${index + 1}`, dir]));
      return { state: next, alerts: [callout("dance", { severity: "info", durationMs, values })] };
    },
  },
  {
    id: "hustle-phase-cast",
    eventKind: "StartsUsing",
    match: { abilityId: ["A770", "A778"], source: "Dancing Green" },
    updateState: observeHustle,
  },
  {
    id: "hustle-phase-action",
    eventKind: "ActionEffect",
    match: { abilityId: ["A770", "A778"], source: "Dancing Green" },
    updateState: observeHustle,
  },
  {
    id: "hustle-unknown",
    eventKind: "StartsUsing",
    match: { abilityId: ["A724", "A725", "A775", "A776"] },
    condition: ({ state, world }) => state.hustleWave === null && world.combatStart() === undefined,
    suppressMs: 3000,
    alert: callout("unknown", { severity: "info" }),
  },
  {
    id: "hustle",
    eventKind: "StartsUsing",
    match: { abilityId: ["A724", "A725", "A775", "A776"] },
    postRun: ({ state, event, world }) => {
      const wave = state.hustleWave ?? (world.combatStart() === undefined ? null : 0);
      if (wave === null) {
        return { diagnostic: "insufficientEvidence" };
      }
      const expected = [2, 2, 1, 3][wave];
      if (expected === undefined) {
        return {};
      }
      const cleaves = [...state.hustle, { id: event.abilityId, heading: event.heading ?? "" }];
      if (cleaves.length < expected) {
        return { state: { ...state, hustle: cleaves, hustleWave: wave } };
      }
      const dir = hustleSafe(cleaves, wave);
      const next = { ...state, hustle: [], hustleWave: wave + 1 };
      return dir === undefined
        ? {
            state: next,
            diagnostic: "insufficientEvidence",
            alerts: [callout("unknown", { severity: "info" })],
          }
        : { state: next, alerts: [callout("direction", { severity: "info", values: { dir } })] };
    },
  },
] satisfies EncounterTriggers<State>;
