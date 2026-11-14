import { type EncounterTriggers, callout } from "$src/content/api";

import type { State } from "./encounter";

export type Spear = { sourceId: string; x: number; y: number; heading: number };
const puddlePositions = [
  ["N", -820, -835],
  ["NE", -807, -828],
  ["SE", -807, -813],
  ["S", -820, -805],
  ["SW", -833, -813],
  ["NW", -833, -828],
] as const;
export type PuddleDirection = (typeof puddlePositions)[number][0] | "unknown";

function spearCall(spears: readonly Spear[]) {
  const fallback = callout("avoidSpears", { severity: "info" });
  if (spears.length < 4) {
    return fallback;
  }
  const [first, second] = spears.filter(({ x, y }) => x === 0 && y === 360);
  if (first === undefined) {
    const north = spears.find(({ x, y }) => x === 0 && y < 345);
    if (north === undefined) {
      return fallback;
    }
    return callout(north.heading > 0 ? "spearClockwise" : "spearCounterclockwise", {
      severity: "info",
    });
  }
  if (second === undefined) {
    return fallback;
  }
  const sum = Math.round(first.heading + second.heading);
  let direction = sum < 0 ? "E" : "W";
  if (sum === 0 && Math.abs(first.heading) !== 1.5) {
    direction = Math.abs(first.heading) < 1.5 ? "N" : "S";
  }
  return callout("spearClose", { severity: "info", values: { direction } });
}

function earthboundCall(puddles: readonly PuddleDirection[]) {
  let key = "avoidExplosions";
  if (puddles.includes("N") && puddles.includes("S")) {
    key = "explosionWest";
  } else if (puddles.includes("NE") && puddles.includes("SW")) {
    key = "explosionSoutheast";
  } else if (puddles.includes("NW") && puddles.includes("SE")) {
    key = "explosionNortheast";
  }
  return callout(key, { severity: "info" });
}

function eternityCall(observations: readonly PuddleDirection[]) {
  const puddles = [...new Set(observations)];
  const fallback = callout("avoidExplosions", { severity: "info" });
  if (puddles.includes("unknown")) {
    return fallback;
  }
  let safe: readonly string[] = [];
  if (puddles.length === 4) {
    safe = puddlePositions
      .map(([direction]) => direction)
      .filter((direction) => !puddles.includes(direction));
  } else if (puddles.length !== 2) {
    return fallback;
  } else if (puddles.includes("N") && puddles.includes("S")) {
    safe = ["E", "W"];
  } else if (puddles.includes("NE") && puddles.includes("SW")) {
    safe = ["NW", "SE"];
  } else if (puddles.includes("SE") && puddles.includes("NW")) {
    safe = ["SW", "NE"];
  }
  const [first, second] = safe;
  if (first === undefined || second === undefined) {
    return fallback;
  }
  return callout("explosionPair", { severity: "info", values: { first, second } });
}

const spearCast = { abilityId: "C3DF", source: "Alexander Resurrected" };
const explosionCast = { abilityId: "C490", source: "Promathia" };
const wheelBastion = { abilityId: ["C491", "C492"], source: "Promathia" } as const;
const blessing = { abilityId: ["C496", "C497"], source: "Promathia" } as const;
const penance = { abilityId: "C49C", source: "Link Of Promathia" };

export const alexanderAndPromathiaTriggers: EncounterTriggers<State> = [
  {
    id: "divine-spear-collect",
    eventKind: "StartsUsingExtra",
    match: { id: "C3DF" },
    updateState: ({ event, state }) => {
      const sourceId = event.sourceId.toUpperCase();
      if (state.spears.some((spear) => spear.sourceId === sourceId)) {
        return state;
      }
      return {
        ...state,
        spears: [
          ...state.spears,
          {
            sourceId,
            x: Math.round(event.x),
            y: Math.round(event.y),
            heading: event.heading,
          },
        ],
      };
    },
  },
  {
    id: "divine-spear",
    eventKind: "StartsUsing",
    match: spearCast,
    delayMs: 500,
    suppressMs: 1000,
    postRun: ({ state }) => ({ alerts: [spearCall(state.spears)] }),
  },
  {
    id: "divine-spear-cleanup",
    eventKind: "StartsUsing",
    match: spearCast,
    delayMs: 10000,
    postRun: ({ state }) => ({ state: { ...state, spears: [] } }),
  },
  {
    id: "wheel-bastion-start",
    eventKind: "StartsUsing",
    match: wheelBastion,
    updateState: ({ state }) => ({ ...state, wheelBastionActive: true }),
  },
  {
    id: "wheel-bastion-end",
    eventKind: "ActionEffect",
    match: { abilityId: ["C493", "C494"], source: "Promathia" },
    updateState: ({ state }) => ({ ...state, wheelBastionActive: false }),
  },
  {
    id: "penance-start",
    eventKind: "StartsUsing",
    match: penance,
    suppressMs: 5000,
    updateState: ({ state }) => ({ ...state, penanceActive: true }),
  },
  {
    id: "penance-end",
    eventKind: "ActionEffect",
    match: penance,
    delayMs: 5000,
    suppressMs: 5000,
    postRun: ({ state }) => ({ state: { ...state, penanceActive: false } }),
  },
  {
    id: "malevolent-blessing",
    eventKind: "StartsUsing",
    match: blessing,
    postRun: ({ state, event }) => {
      const blessingSafe = event.abilityId === "C497" ? "right" : "left";
      return {
        state: { ...state, blessingSafe },
        alerts: state.wheelBastionActive
          ? []
          : [callout(blessingSafe === "right" ? "global.goRight" : "global.goLeft")],
      };
    },
  },
  {
    id: "malevolent-blessing-end",
    eventKind: "ActionEffect",
    match: blessing,
    delayMs: 5000,
    postRun: ({ state }) => ({ state: { ...state, blessingSafe: null } }),
  },
  {
    id: "wheel-bastion",
    eventKind: "ActionEffect",
    match: wheelBastion,
    delayMs: 6000,
    postRun: ({ event, state }) => {
      const wheel = event.abilityId === "C491";
      let key = wheel ? "wheel" : "bastion";
      if (state.penanceActive) {
        key = wheel ? "wheelLasers" : "bastionLasers";
      } else if (state.blessingSafe === "left") {
        key = wheel ? "wheelLeft" : "bastionLeft";
      } else if (state.blessingSafe === "right") {
        key = wheel ? "wheelRight" : "bastionRight";
      }
      return { alerts: [callout(key)] };
    },
  },
  {
    id: "deadly-rebirth",
    eventKind: "StartsUsing",
    match: { abilityId: "C4AB", source: "Promathia" },
    updateState: ({ state }) => ({ ...state, seenIntermission: true }),
    alert: callout("deadlyRebirth"),
  },
  {
    id: "deadly-rebirth-recovery",
    eventKind: "ActionEffect",
    match: { abilityId: "C4AB", source: "Promathia" },
    updateState: ({ state }) => ({ ...state, seenIntermission: true }),
  },
  {
    id: "explosion-pattern",
    eventKind: "StartsUsing",
    match: { abilityId: ["C48E", "C49D"], source: "Promathia" },
    updateState: ({ event, state }) => ({ ...state, earthbound: event.abilityId === "C49D" }),
  },
  {
    id: "explosion-collect",
    eventKind: "StartsUsingExtra",
    match: { id: "C490" },
    updateState: ({ event, state }) => {
      const x = Math.round(event.x);
      const y = Math.round(event.y);
      const puddle = puddlePositions.find(([, px, py]) => x === px && y === py);
      return { ...state, puddles: [...state.puddles, puddle?.[0] ?? "unknown"] };
    },
  },
  {
    id: "eternity-explosion",
    eventKind: "StartsUsing",
    match: explosionCast,
    condition: ({ state }) => !state.earthbound,
    delayMs: ({ state }) => (state.seenIntermission && state.explosionWave !== 0 ? 1600 : 500),
    suppressMs: 1000,
    postRun: ({ state }) => ({
      state: {
        ...state,
        puddles: [],
        explosionWave: state.seenIntermission ? (state.explosionWave + 1) % 3 : 0,
      },
      alerts: [eternityCall(state.puddles)],
    }),
  },
  {
    id: "earthbound-explosion",
    eventKind: "StartsUsing",
    match: explosionCast,
    condition: ({ state }) => state.earthbound,
    delayMs: 500,
    suppressMs: 2000,
    postRun: ({ state }) => ({
      state: { ...state, puddles: [] },
      alerts: [earthboundCall(state.puddles)],
    }),
  },
];
