import { type EncounterTrigger, callout } from "$src/content/api";

import { type EclipseState, type ZodiarkState, zodiark } from "./state";

const eclipseFlags = ["00020001", "00200010", "00800040", "10000800"] as const;
const thirdFlag = new Map([
  ["00020001,00200010", "00800040"],
  ["10000800,00800040", "00020001"],
  ["00020001,10000800", "00200010"],
  ["10000800,00200010", "00800040"],
  ["00200010,10000800", "00800040"],
  ["00200010,00800040", "00020001"],
]);

export function emptyEclipse(): EclipseState {
  return { flags: [], locations: [], explosions: 0 };
}

function eclipseDirection(index: number, flags: string): string {
  if (index === 0) {
    return flags === "00020001" ? "W" : "NW";
  }
  if (flags === "00200010") {
    return "middle";
  }
  if (index === 1) {
    return flags === "10000800" ? "N" : "W";
  }
  return flags === "00020001" ? "N" : "NE";
}

export const eclipseTriggers = [
  {
    id: "eclipse-start",
    eventKind: "StartsUsing",
    match: { abilityId: "67C3", source: zodiark },
    updateState: ({ state }) => ({ ...state, eclipse: emptyEclipse() }),
  },
  {
    id: "eclipse-stars",
    eventKind: "MapEffect",
    match: { location: ["06", "07", "08"], flags: eclipseFlags },
    condition: ({ state, event }) =>
      state.eclipse.explosions === 0 &&
      state.eclipse.flags.length < 2 &&
      !state.eclipse.locations.includes(event.location),
    postRun: ({ state, event }) => {
      const { eclipse } = state;
      const flags = [...eclipse.flags, event.flags];
      const third = thirdFlag.get(flags.join(","));
      if (third !== undefined) {
        flags.push(third);
      }
      const next = {
        ...state,
        eclipse: { ...eclipse, flags, locations: [...eclipse.locations, event.location] },
      };
      if (flags.length === 1) {
        return {
          state: next,
          alerts: [
            callout("eclipseDirection", { values: { dir: eclipseDirection(0, event.flags) } }),
          ],
        };
      }
      if (third !== undefined && eclipse.flags[0] !== undefined) {
        return {
          state: next,
          alerts: [
            callout("eclipseRoute", {
              severity: "info",
              durationMs: 19000,
              values: {
                first: eclipseDirection(0, eclipse.flags[0]),
                second: eclipseDirection(1, event.flags),
                third: eclipseDirection(2, third),
              },
            }),
          ],
        };
      }
      return { state: next };
    },
  },
  {
    id: "eclipse-explosion",
    eventKind: "ActionEffect",
    match: { abilityId: "67E7", source: zodiark },
    condition: ({ state }) => state.eclipse.explosions < 3,
    suppressMs: 2000,
    postRun: ({ state }) => {
      const explosions = state.eclipse.explosions + 1;
      const next = { ...state, eclipse: { ...state.eclipse, explosions } };
      if (explosions >= 3) {
        return { state: next };
      }
      const flags = state.eclipse.flags[explosions];
      const dir = flags === undefined ? "unknown" : eclipseDirection(explosions, flags);
      return { state: next, alerts: [callout("eclipseDirection", { values: { dir } })] };
    },
  },
] satisfies readonly EncounterTrigger<ZodiarkState>[];
