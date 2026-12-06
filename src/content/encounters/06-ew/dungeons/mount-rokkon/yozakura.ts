import {
  type EncounterTriggers,
  callout,
  hasCoordinate,
  isYou,
  matchTable,
  onCast,
  responses,
} from "$src/content/api";

import type { Seal, State } from "./state";

const source = "Yozakura the Fleeting";
const sealByAction = matchTable<Seal>("abilityId", [
  ["837A", "fire"],
  ["837B", "wind"],
  ["837C", "thunder"],
  ["837D", "rain"],
]);
const sealDamage = matchTable<Seal>("abilityId", [
  ["8375", "fire"],
  ["8376", "wind"],
  ["8377", "rain"],
  ["8378", "thunder"],
]);
const tatamiSpots = [
  ["38", "insideNorth"],
  ["39", "insideSouth"],
  ["37", "outsideNorth"],
  ["3A", "outsideSouth"],
] as const;

function bloomWarning(seals: readonly Seal[]) {
  if (seals.length !== 2) {
    return undefined;
  }
  if (seals.includes("wind")) {
    return seals.includes("rain") ? "inAndCards" : "inAndIntercards";
  }
  return seals.includes("rain") ? "outAndCards" : "outAndIntercards";
}

export const yozakura = [
  onCast("glory-neverlasting", { abilityId: "83A9", source }, responses.tankBuster()),
  onCast(
    "windblossom",
    { abilityId: "8369", source },
    callout("global.getIn", { severity: "info" }),
  ),
  onCast(
    "fireblossom",
    { abilityId: "8368", source },
    callout("global.getOut", { severity: "info" }),
  ),
  onCast("shadowflight", { abilityId: "8380", source: "Mirrored Yozakura" }, responses.moveAway()),
  onCast("kuge-rantsui", { abilityId: "83AA", source }, responses.aoe()),
  onCast("drifting-petals", { abilityId: "8393", source }, callout("unavoidableKnockback")),
  {
    id: "seal-collect",
    eventKind: "ActionEffect",
    match: { abilityId: sealByAction.keys, source },
    updateState: ({ state, event }) => {
      const seal = sealByAction.get(event.abilityId);
      if (seal === undefined || state.seals.includes(seal)) {
        return state;
      }
      return { ...state, seals: [...state.seals, seal] };
    },
  },
  {
    id: "riotous-bloom",
    eventKind: "StartsUsing",
    match: { abilityId: "8374", source },
    postRun: ({ state }) => {
      const warning = bloomWarning(state.seals);
      return warning === undefined ? {} : { alerts: [callout(warning)] };
    },
  },
  {
    id: "seal-resolved",
    eventKind: "StartsUsing",
    match: { abilityId: sealDamage.keys, source },
    updateState: ({ state, event }) => ({
      ...state,
      seals: state.seals.filter((seal) => seal !== sealDamage.get(event.abilityId)),
    }),
  },
  {
    id: "art-of-the-fluff",
    eventKind: "StartsUsing",
    match: { abilityId: "839E", source: "Shiromaru" },
    postRun: ({ event }) =>
      hasCoordinate(event.x)
        ? { alerts: [callout(event.x > 737 ? "lookWest" : "lookEast")] }
        : { diagnostic: "insufficientEvidence" },
  },
  {
    id: "tatami-trap",
    eventKind: "StartsUsing",
    match: { abilityId: "8394", source },
    updateState: ({ state }) => ({ ...state, tatami: [] }),
  },
  {
    id: "tatami-collect",
    eventKind: "MapEffect",
    match: { flags: "00020001", location: ["37", "38", "39", "3A"] },
    updateState: ({ state, event }) =>
      state.tatami.includes(event.location)
        ? state
        : { ...state, tatami: [...state.tatami, event.location] },
  },
  {
    id: "tatami-gaeshi",
    eventKind: "StartsUsing",
    match: { abilityId: "8395", source },
    postRun: ({ state }) => {
      const safe =
        state.tatami.length >= 2
          ? tatamiSpots.find(([location]) => !state.tatami.includes(location))
          : undefined;
      return {
        state: { ...state, tatami: [] },
        alerts: [callout(safe?.[1] ?? "avoidShakenTatami")],
      };
    },
  },
  {
    id: "root-arrangement",
    eventKind: "headMarker",
    match: { markerId: "00C5" },
    condition: isYou,
    alert: callout("chasingAoe"),
  },
] satisfies EncounterTriggers<State>;
