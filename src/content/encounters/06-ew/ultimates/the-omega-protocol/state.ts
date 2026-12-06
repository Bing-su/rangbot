import type { EncounterDefinition, EncounterTriggers } from "$src/content/api";

import type { AlphaOmegaState } from "./alpha-omega";
import type { BeetleState } from "./beetle";
import type { DynamisState } from "./dynamis";
import type { HelloWorldState } from "./hello-world";
import type { PartySynergyState } from "./party-synergy";
import type { settings } from "./settings";

export type Phase = "p1" | "p2" | "p3" | "p4" | "delta" | "sigma" | "omega" | "p6";
export type Target = { id: string; name: string };
export type State = {
  phase: Phase;
  markerOffset: number | null;
  beetle: BeetleState;
  partySynergy: PartySynergyState;
  helloWorld: HelloWorldState;
  dynamis: DynamisState;
  alphaOmega: AlphaOmegaState;
};
export type Settings = typeof settings;
export type Definition = EncounterDefinition<State, { waveCannon: "StartsUsing" }, Settings>;
export type Triggers = EncounterTriggers<State, never, Settings>;

export const omega = "Omega";
export const omegaM = "Omega-M";
export const omegaF = "Omega-F";
export const alphaOmega = "Alpha Omega";

export function markerId(raw: string, offset: number | null): string {
  const value = Number.parseInt(raw, 16) - (offset ?? 0);
  return value.toString(16).toUpperCase().padStart(4, "0");
}
