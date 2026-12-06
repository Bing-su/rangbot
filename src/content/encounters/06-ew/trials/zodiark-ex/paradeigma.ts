import {
  type Direction16,
  type Direction8,
  type EncounterTrigger,
  callout,
} from "$src/content/api";

import { type Cardinal, type ZodiarkState, zodiark } from "./state";

// Locations are in clockwise order around the platform, including each snake's outside lane.
const behemoths = ["09", "0A", "0C", "0B"] as const;
const birds = ["15", "16", "18", "17"] as const;
const snakes = ["0D", "0E", "13", "14", "10", "0F", "12", "11"] as const;
const animalLocations = [...behemoths, ...birds, ...snakes] as const;
const birdCorners = [
  { location: "15", dir: "NW", sides: ["N", "W"], leanByAxis: ["SW", "NE"] },
  { location: "16", dir: "NE", sides: ["N", "E"], leanByAxis: ["SE", "NW"] },
  { location: "17", dir: "SW", sides: ["S", "W"], leanByAxis: ["NW", "SE"] },
  { location: "18", dir: "SE", sides: ["S", "E"], leanByAxis: ["NE", "SW"] },
] as const;

const snakeLanes = {
  N: ["11", "13"],
  S: ["12", "14"],
  W: ["0D", "0F"],
  E: ["0E", "10"],
} as const;

// Order matches the original callout preference when two outside lanes are reported.
const affectedSides = ["N", "S", "W", "E"] as const;
const leanForSnakes = {
  N: { W: ["SW", "ESE"], E: ["SE", "WSW"] },
  S: { W: ["WNW", "NE"], E: ["ENE", "NW"] },
  W: { W: ["SSE", "NE"], E: ["SE", "NNE"] },
  E: { W: ["SW", "NNW"], E: ["SSW", "NW"] },
} as const;

function rotatedAnimals(locations: readonly string[], clockwise: boolean) {
  const turn = clockwise ? 1 : -1;
  const groups: readonly { locations: readonly string[]; steps: number }[] = [
    { locations: behemoths, steps: turn },
    { locations: birds, steps: turn },
    { locations: snakes, steps: 2 * turn },
  ];
  const rotated = new Set<string>();
  for (const group of groups) {
    for (const id of locations) {
      const index = group.locations.indexOf(id);
      if (index < 0) {
        continue;
      }
      const next =
        group.locations[(index + group.steps + group.locations.length) % group.locations.length];
      if (next !== undefined) {
        rotated.add(next);
      }
    }
  }
  return rotated;
}

function hitsOutside(locations: ReadonlySet<string>, side: Cardinal) {
  return snakeLanes[side].some((location) => locations.has(location));
}

function snakeLanesCall(locations: ReadonlySet<string>, sigil: Cardinal | null) {
  if (hitsOutside(locations, "N")) {
    return callout("insideNorth");
  }
  if (hitsOutside(locations, "S")) {
    return callout("outsideNorth");
  }
  if (sigil === "W" && hitsOutside(locations, "W")) {
    return callout("insideWest");
  }
  if (sigil === "W" && hitsOutside(locations, "E")) {
    return callout("outsideWest");
  }
  if (sigil === "E" && hitsOutside(locations, "W")) {
    return callout("outsideEast");
  }
  if (sigil === "E" && hitsOutside(locations, "E")) {
    return callout("insideEast");
  }
  return undefined;
}

function birdWarning(dir: Direction8, lean: Direction16, severity: "info" | "alert" = "alert") {
  return callout("birdLean", { severity, values: { dir, lean } });
}

function birdFirebarCall(locations: ReadonlySet<string>, sigil: Cardinal | null, axis: 0 | 1) {
  const bird = birdCorners.find(
    ({ location, sides }) =>
      locations.has(location) && (sigil === null || sides.some((side) => side === sigil)),
  );
  if (bird !== undefined) {
    return birdWarning(bird.dir, bird.leanByAxis[axis]);
  }
  return undefined;
}

function snakeFirebarCall(locations: ReadonlySet<string>, sigil: Cardinal | null, axis: 0 | 1) {
  const affected = affectedSides.find((side) => hitsOutside(locations, side));
  if (affected !== undefined && (sigil === "W" || sigil === "E")) {
    return birdWarning(sigil === "W" ? "NW" : "NE", leanForSnakes[affected][sigil][axis]);
  }
  return undefined;
}

function astralFlowCall(state: Readonly<ZodiarkState>, clockwise: boolean) {
  const locations = rotatedAnimals(state.animalLocations, clockwise);
  switch (state.paradeigmaNumber) {
    case 3:
    case 7:
      return snakeLanesCall(locations, state.lastSigilDir);
    case 5:
    case 6:
    case 8:
    case 9: {
      if (state.firebarFlags === null) {
        return undefined;
      }
      const eastWest = clockwise
        ? state.firebarFlags === "00400020"
        : state.firebarFlags === "00020001";
      const axis = eastWest ? 0 : 1;
      if (state.paradeigmaNumber === 5) {
        return birdFirebarCall(locations, null, axis);
      }
      if (state.paradeigmaNumber === 8) {
        return state.lastSigilDir === null
          ? undefined
          : birdFirebarCall(locations, state.lastSigilDir, axis);
      }
      return snakeFirebarCall(
        locations,
        state.paradeigmaNumber === 6 ? "W" : state.lastSigilDir,
        axis,
      );
    }
    default:
      return undefined;
  }
}

function algedonCombo(first: Direction8, second: Direction8) {
  return callout("algedonCombo", { severity: "info", values: { first, second } });
}

function algedonCall(state: Readonly<ZodiarkState>, eastSafe: boolean) {
  if (state.paradeigmaNumber === 2) {
    const northeast = state.animalLocations.includes("16");
    const northwest = state.animalLocations.includes("15");
    if (eastSafe && northeast) {
      return birdWarning("NE", "NE", "info");
    }
    if (!eastSafe && northwest) {
      return birdWarning("NW", "NW", "info");
    }
    if (eastSafe && northwest) {
      return algedonCombo("NW", "SW");
    }
    if (!eastSafe && northeast) {
      return algedonCombo("NE", "SE");
    }
  }
  if (state.paradeigmaNumber === 5 && state.lastSigilDir === "E") {
    return eastSafe
      ? callout("algedonLean", { severity: "info", values: { dir: "NE" } })
      : algedonCombo("NE", "SE");
  }
  if (state.paradeigmaNumber === 5 && state.lastSigilDir === "W") {
    return eastSafe
      ? algedonCombo("NW", "SW")
      : callout("algedonLean", { severity: "info", values: { dir: "NW" } });
  }
  return eastSafe ? algedonCombo("NE", "SW") : algedonCombo("NW", "SE");
}

function adikiaCall(state: Readonly<ZodiarkState>) {
  const locations = new Set(state.animalLocations);
  if (hitsOutside(locations, "S")) {
    return callout("adikiaOutsideNorth");
  }
  if (hitsOutside(locations, "N")) {
    return callout("adikiaInsideNorth");
  }
  return callout(state.seenAdikia ? "adikia" : "adikiaCheckSnakes");
}

export const paradeigmaTriggers = [
  {
    id: "paradeigma",
    eventKind: "ActionExecution",
    match: { abilityId: "67BF", source: zodiark },
    postRun: ({ state }) => {
      const paradeigmaNumber = state.paradeigmaNumber + 1;
      return {
        state: {
          ...state,
          paradeigmaNumber,
          animalLocations: [],
          firebarFlags: null,
        },
        alerts: paradeigmaNumber === 1 ? [callout("underQuetzalcoatl")] : [],
      };
    },
  },
  {
    id: "paradeigma-animals",
    eventKind: "MapEffect",
    match: { flags: "00200010", location: animalLocations },
    updateState: ({ state, event }) =>
      state.animalLocations.includes(event.location)
        ? state
        : { ...state, animalLocations: [...state.animalLocations, event.location] },
  },
  {
    id: "paradeigma-firebar",
    eventKind: "MapEffect",
    match: { location: "05", flags: ["00020001", "00400020"] },
    updateState: ({ state, event }) => ({ ...state, firebarFlags: event.flags }),
  },
  {
    id: "astral-flow",
    eventKind: "StartsUsing",
    match: { abilityId: ["6662", "6663"], source: zodiark },
    delayMs: ({ state }) => (state.paradeigmaNumber === 3 ? 0 : 1000),
    task: { cancelOn: { triggerId: "paradeigma" } },
    postRun: ({ state, event }) => {
      const warning = astralFlowCall(state, event.abilityId === "6662");
      return {
        state: {
          ...state,
          animalLocations: [],
          firebarFlags: null,
          lastSigilDir: null,
          portalRevision: state.portalRevision + 1,
        },
        alerts: warning === undefined ? [] : [warning],
      };
    },
  },
  {
    id: "algedon",
    eventKind: "StartsUsing",
    match: { abilityId: ["67EC", "67ED"], source: zodiark },
    postRun: ({ state, event }) => ({
      alerts: [algedonCall(state, event.abilityId === "67EC")],
      state: state.paradeigmaNumber === 2 ? { ...state, animalLocations: [] } : state,
    }),
  },
  {
    id: "adikia",
    eventKind: "StartsUsing",
    match: { abilityId: "63A9", source: zodiark },
    postRun: ({ state }) => ({
      alerts: [adikiaCall(state)],
      state: { ...state, seenAdikia: true, animalLocations: [] },
    }),
  },
] satisfies readonly EncounterTrigger<ZodiarkState>[];
