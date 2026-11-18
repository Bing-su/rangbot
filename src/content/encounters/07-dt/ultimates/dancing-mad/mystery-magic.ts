import { type EncounterTriggers, callout } from "$src/content/api";

import { endKefkaPhase, inP1, kefka } from "./phase";
import { type Magic, type MagicElement, type State, hasOnlyIceTell, initialMagic } from "./state";

const markers: Readonly<Partial<Record<string, readonly [MagicElement, boolean]>>> = {
  "02A1": ["fire", false],
  "02A2": ["fire", true],
  "02A3": ["ice", false],
  "02A4": ["ice", true],
  "02A5": ["thunder", false],
  "02A6": ["thunder", true],
};

export function iceAndThunder(
  ice: boolean,
  thunder: boolean,
): "magicAvoidBoth" | "magicLineOnly" | "magicConeOnly" | "magicConeAndLine" {
  if (ice && thunder) {
    return "magicAvoidBoth";
  }
  if (ice) {
    return "magicLineOnly";
  }
  return thunder ? "magicConeOnly" : "magicConeAndLine";
}

function fireMovement({ tells, fireMarker }: Magic) {
  if (tells.fire === undefined || fireMarker === null) {
    return undefined;
  }
  // A false fire tell reverses the stack/spread interpretation of the player mark.
  return (fireMarker === "spread") === tells.fire ? "spread" : "stack";
}

export const magicTriggers: EncounterTriggers<State> = [
  {
    id: "mystery-magic-tells",
    eventKind: "headMarker",
    match: { markerId: ["02A1", "02A2", "02A3", "02A4", "02A5", "02A6"] },
    condition: ({ state }) => state.phase === "p1" || state.phase === "p4",
    updateState: ({ state, event, nowMs }) => {
      const observation = markers[event.markerId];
      if (observation === undefined) {
        return state;
      }
      const [element, real] = observation;
      return {
        ...state,
        magic: {
          ...state.magic,
          tells: { ...state.magic.tells, [element]: real },
          tellTimes: { ...state.magic.tellTimes, [element]: nowMs },
        },
      };
    },
  },
  {
    id: "mystery-magic-fire-marker",
    eventKind: "headMarker",
    match: { markerId: ["007F", "0080"] },
    condition: inP1,
    suppressMs: 2000,
    updateState: ({ state, event }) => ({
      ...state,
      magic: { ...state.magic, fireMarker: event.markerId === "007F" ? "spread" : "stack" },
    }),
  },
  {
    id: "mystery-magic-ice-fire",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: "BA94" },
    condition: inP1,
    postRun: ({ state }) => {
      const { ice } = state.magic.tells;
      const fire = fireMovement(state.magic);
      if (ice === undefined || fire === undefined) {
        return undefined;
      }
      return {
        alerts: [
          callout("magicIceFire", {
            severity: "info",
            values: { fire, ice: ice ? "avoid" : "inCone" },
          }),
        ],
      };
    },
  },
  {
    id: "mystery-magic-ice-thunder",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: "BA94" },
    postRun: ({ state }) => {
      const { ice, thunder } = state.magic.tells;
      return ice === undefined || thunder === undefined
        ? undefined
        : { alerts: [callout(iceAndThunder(ice, thunder), { severity: "info" })] };
    },
  },
  {
    id: "mystery-magic-ice-puddles",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: "BA95" },
    condition: ({ state }) => inP1({ state }) && hasOnlyIceTell(state.magic),
    postRun: ({ state }) => {
      const ice = state.magic.tells.ice === true ? "avoid" : "inCone";
      const tether = state.image.tether;
      if (tether === "unknown") {
        return { alerts: [callout("magicIcePuddles", { severity: "info", values: { ice } })] };
      }
      const movement = tether === "vitrophyre" ? "spread" : "middle";
      return {
        alerts: [callout("magicIcePuddlesMove", { severity: "info", values: { ice, movement } })],
      };
    },
  },
  {
    id: "mystery-magic-fire-thunder",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: "BA94" },
    condition: inP1,
    postRun: ({ state }) => {
      const fire = fireMovement(state.magic);
      const { thunder } = state.magic.tells;
      if (fire === undefined || thunder === undefined) {
        return undefined;
      }
      const values = { fire, thunder: thunder ? "avoid" : "inLine" };
      const { gaze } = state.towers;
      const alert =
        gaze === null
          ? callout("magicFireThunder", { severity: "info", values })
          : callout("magicFireThunderGaze", { severity: "info", values: { ...values, gaze } });
      return { alerts: [alert] };
    },
  },
  {
    id: "mystery-magic-clear-tells",
    eventKind: "StartsUsing",
    match: { source: [kefka, "Neo Exdeath"], abilityId: ["BA94", "C622", "BB14"] },
    delayMs: 200,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state }) => ({ state: { ...state, magic: initialMagic() } }),
  },
];
