import { combatInput } from "./combat-input";

export const minotaur = { id: "40000001", name: "Servomechanical Minotaur 16" };
export const octupleOpening = [Math.PI, 0, Math.PI / 2, -Math.PI / 2] as const;
const [front, back, right, left] = octupleOpening;
export const octupleRewind = [...octupleOpening, left, right, back, front] as const;

export function octupleCast(): string {
  return combatInput.cast("7C80", minotaur, undefined, { castTimeSeconds: 10.8 });
}

export function octupleTelegraph(atMs: number, heading: number): string {
  const timestamp = new Date(atMs).toISOString();
  return `263|${timestamp}|40000002|7C7B|100|100|0|${heading}|dd76513d3dd59f5a`;
}
