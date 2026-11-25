import type { EncounterTriggers, RuleContext } from "$src/content/api";

import { type Phase, type State, initialMagic } from "./state";

export const kefka = "Kefka";
export const image = "Graven Image";
export const chaos = "Chaos";
export const exdeath = "Exdeath";
export const neoExdeath = "Neo Exdeath";
export const inP1 = ({ state }: { state: Pick<State, "phase"> }): boolean => state.phase === "p1";
export const inP3 = ({ state }: { state: Pick<State, "phase"> }): boolean => state.phase === "p3";
export const inP4 = ({ state }: { state: Pick<State, "phase"> }): boolean => state.phase === "p4";

export function crossTell(rawCount: string): { enemy: "chaos" | "neo"; real: boolean } | undefined {
  const count = Number.parseInt(rawCount, 16);
  if (count < 0x45f || count > 0x462 || !Number.isFinite(count)) {
    return undefined;
  }
  return { enemy: count <= 0x460 ? "chaos" : "neo", real: count === 0x460 || count === 0x462 };
}
const abilityTransitions = [
  ["C24C", "p2"],
  ["BABC", "p2"],
  ["BABE", "p2"],
  ["BAD2", "p2"],
  ["BAD3", "p2"],
  ["BADC", "p2"],
  ["BADD", "p2"],
  ["C3F7", "p3"],
  ["BAE2", "p3"],
  ["BAF2", "p3"],
  ["BB12", "p3"],
  ["BB13", "p3"],
  ["BB00", "p3"],
  ["BAE5", "p3"],
  ["BAFB", "p3"],
  ["BAFC", "p3"],
  ["BD66", "p3"],
  ["BB11", "p3"],
  ["C2DC", "p4"],
  ["BB14", "p4"],
  ["BAA4", "p4"],
  ["BAA5", "p4"],
  ["C5DE", "p4"],
  ["C392", "p4"],
  ["C393", "p4"],
  ["C3A1", "p4"],
  ["C3A2", "p4"],
  ["BB40", "p5"],
] as const satisfies readonly (readonly [string, Phase])[];
const phases = new Map<string, Phase>(abilityTransitions);
const [[firstPhaseAbility], ...otherAbilityTransitions] = abilityTransitions;
const phaseAbilities = [firstPhaseAbility, ...otherAbilityTransitions.map(([id]) => id)] as const;
const directorPhases = new Map<string, Phase>([
  ["05", "p2"],
  ["0D", "p2"],
  ["06", "p2"],
  ["0E", "p2"],
  ["14", "p3"],
  ["2E", "p4"],
  ["22", "p5"],
]);
const order = { p1: 0, p2: 1, p3: 2, p4: 3, p5: 4 } satisfies Record<Phase, number>;

function abilityPhase({ event }: RuleContext<"StartsUsing" | "ActionEffect", State>) {
  return phases.get(event.abilityId);
}

function directorPhase({ event }: RuleContext<"ActorControl", State>) {
  return directorPhases.get(event.data0.toUpperCase());
}

function advances(current: Phase, next: Phase | undefined): boolean {
  return next !== undefined && order[next] > order[current];
}

export const phaseTriggers: EncounterTriggers<State> = [
  {
    id: "kefka-phase-cast",
    eventKind: "StartsUsing",
    match: { source: [kefka, chaos, exdeath, "Black Hole", neoExdeath], abilityId: phaseAbilities },
    condition: (context) => advances(context.state.phase, abilityPhase(context)),
    updateState: (context) => ({
      ...context.state,
      phase: abilityPhase(context) ?? context.state.phase,
      magic: initialMagic(),
    }),
  },
  {
    id: "kefka-phase-hit",
    eventKind: "ActionEffect",
    match: { source: [kefka, chaos, exdeath, "Black Hole", neoExdeath], abilityId: phaseAbilities },
    condition: (context) => advances(context.state.phase, abilityPhase(context)),
    updateState: (context) => ({
      ...context.state,
      phase: abilityPhase(context) ?? context.state.phase,
      magic: initialMagic(),
    }),
  },
  {
    id: "kefka-phase-blaster",
    eventKind: "AbilityExtra",
    match: { id: "BAE3" },
    condition: ({ state }) => advances(state.phase, "p3"),
    updateState: ({ state }) => ({ ...state, phase: "p3", magic: initialMagic() }),
  },
  {
    id: "kefka-phase-cross-tell",
    eventKind: "GainsEffect",
    match: { effectId: "808" },
    condition: ({ state, event }) =>
      advances(state.phase, "p4") && crossTell(event.count) !== undefined,
    updateState: ({ state }) => ({ ...state, phase: "p4", magic: initialMagic() }),
  },
  {
    id: "kefka-phase-final-middle",
    eventKind: "ActionEffect",
    match: { source: kefka, abilityId: "C3FD", phase: "p5/fight" },
    condition: ({ state }) => advances(state.phase, "p5"),
    updateState: ({ state }) => ({ ...state, phase: "p5", magic: initialMagic() }),
  },
  {
    id: "kefka-phase-final-middle-from-evidence",
    eventKind: "ActionEffect",
    match: { source: kefka, abilityId: "C3FD" },
    condition: ({ state, nowMs }) => {
      if (!inP4({ state })) {
        return false;
      }
      const { openedAtMs, mana } = state.grandCross;
      // The mechanic can recover even when the timeline missed its phase-four anchor.
      return mana.started || (openedAtMs !== null && nowMs - openedAtMs >= 25300);
    },
    updateState: ({ state }) => ({ ...state, phase: "p5", magic: initialMagic() }),
  },
  {
    id: "kefka-phase-director",
    eventKind: "ActorControl",
    match: { command: "80000027", data0: ["05", "06", "0D", "0E", "14", "2E", "22"] },
    condition: (context) => advances(context.state.phase, directorPhase(context)),
    updateState: (context) => ({
      ...context.state,
      phase: directorPhase(context) ?? context.state.phase,
      magic: initialMagic(),
    }),
  },
];

export const endKefkaPhase = {
  triggerId: [
    "kefka-phase-cast",
    "kefka-phase-hit",
    "kefka-phase-blaster",
    "kefka-phase-cross-tell",
    "kefka-phase-final-middle",
    "kefka-phase-final-middle-from-evidence",
    "kefka-phase-director",
  ],
} as const;
