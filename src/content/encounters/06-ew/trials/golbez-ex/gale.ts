import { type EncounterTrigger, type Point2, callout, hasCoordinate } from "$src/content/api";

type Cardinal = "N" | "E" | "S" | "W";
type Corner = "NW" | "NE" | "SW" | "SE";
type SafeSpot = Cardinal | "middle" | "unknown";
type StackType = "partner" | "healer";
type Sphere = Point2 & { time: number; side: Cardinal };
export type State = {
  shadow: "spread" | "stack" | null;
  spheres: Readonly<Record<string, Sphere>>;
  clones: readonly Cardinal[];
  galeSafeSpots: readonly SafeSpot[];
  firstStack: StackType | null;
  secondStack: StackType | null;
  terrastormCount: number;
  meteor: "NW" | "NE" | null;
  arcticSlots: readonly string[];
  arcticRound: number;
  arcticSafe: readonly Corner[];
  descentTargets: readonly string[];
};

export const boss = "Golbez";
const galeIds = ["8458", "8459", "845A", "845B"] as const;
const cloneDirections = new Map<string, Cardinal>([
  ["844F", "N"],
  ["8450", "E"],
  ["8451", "W"],
  ["8452", "S"],
]);
const iceWallCorner = new Map<string, Corner>([
  ["00", "NW"],
  ["01", "NE"],
  ["02", "NE"],
  ["03", "SE"],
  ["04", "SW"],
  ["05", "SE"],
  ["06", "NW"],
  ["07", "SW"],
]);
const quadrants = ["NW", "NE", "SW", "SE"] as const;

function sphereSide({ x, y }: Point2): Cardinal {
  if (x > 113) {
    return "E";
  }
  if (y > 113) {
    return "S";
  }
  if (x < 87) {
    return "W";
  }
  return "N";
}

function safeSide(wave: Sphere[], side: Cardinal): SafeSpot {
  const horizontal = side === "N" || side === "S";
  const expected = new Map<number, SafeSpot>([
    [112, horizontal ? "E" : "S"],
    [102, "middle"],
    [87, horizontal ? "W" : "N"],
  ]);
  for (const sphere of wave) {
    expected.delete(Math.floor(horizontal ? sphere.x : sphere.y));
  }
  if (expected.size !== 1) {
    return "unknown";
  }
  const [only] = expected.values();
  return only ?? "unknown";
}

function galeRoute(spheres: Readonly<Record<string, Sphere>>) {
  // Each side has four emitters. The shortest cast on each side determines wave order.
  const waves = new Map<Cardinal, Sphere[]>();
  for (const sphere of Object.values(spheres)) {
    const list = waves.get(sphere.side) ?? [];
    list.push(sphere);
    waves.set(sphere.side, list);
  }
  const waveTimes = Array.from(waves, ([side, wave]) => ({
    side,
    wave,
    firstImpact: Math.min(...wave.map(({ time }) => time)),
  }));
  waveTimes.sort((a, b) => a.firstImpact - b.firstImpact);
  return waveTimes.map(({ side, wave }) => safeSide(wave, side));
}

function galeCall(dir: SafeSpot, mechanic: StackType | null) {
  return mechanic === null
    ? callout("galeDirection", { values: { dir } })
    : callout("galeDirectionStack", { values: { dir, mechanic } });
}

const collectSpheres = {
  id: "gale-spheres",
  eventKind: "StartsUsing",
  match: { abilityId: galeIds, source: "Gale Sphere" },
  postRun: ({ state, event, world }) => {
    const id = world.actor(event.sourceId).id;
    if (
      id === undefined ||
      state.spheres[id] !== undefined ||
      !hasCoordinate(event.x) ||
      !hasCoordinate(event.y)
    ) {
      return {};
    }
    const point = { x: event.x, y: event.y };
    const spheres = {
      ...state.spheres,
      [id]: { ...point, side: sphereSide(point), time: event.castTimeMs },
    };
    if (Object.keys(spheres).length < 16) {
      return { state: { ...state, spheres } };
    }
    const route = galeRoute(spheres);
    const [first, second, third, fourth] = route;
    if (
      first === undefined ||
      second === undefined ||
      third === undefined ||
      fourth === undefined
    ) {
      return { state: { ...state, spheres: {} }, diagnostic: "insufficientEvidence" };
    }
    return {
      state: { ...state, spheres: {}, galeSafeSpots: [second, third, fourth], firstStack: null },
      alerts: [
        galeCall(first, state.firstStack),
        callout("galeRoute", {
          severity: "info",
          speechKey: undefined,
          durationMs: 15000,
          values: { first, second, third, fourth },
        }),
      ],
    };
  },
} satisfies EncounterTrigger<State>;

function arcticCall(spot: SafeSpot, next: SafeSpot, safe: State["arcticSafe"]) {
  const edgeCorners = { W: ["NW", "SW"], E: ["NE", "SE"] } as const;
  if (spot === "E" || spot === "W") {
    const corner = edgeCorners[spot].find((dir) => safe.some((available) => available === dir));
    return corner === undefined ? undefined : callout(`global.direction.${corner}`);
  }
  if (spot !== "middle" || (next !== "N" && next !== "S")) {
    return undefined;
  }
  const lean = quadrants.find((dir) => dir.startsWith(next) && safe.includes(dir));
  return lean === undefined ? undefined : callout("galeMiddleLean", { values: { lean } });
}

const followup = {
  id: "gale-followup",
  eventKind: "ActionEffect",
  match: { abilityId: galeIds, source: "Gale Sphere" },
  condition: ({ state }) => state.galeSafeSpots.length > 0,
  suppressMs: 1000,
  postRun: ({ state }) => {
    const [spot, ...remaining] = state.galeSafeSpots;
    if (spot === undefined) {
      return {};
    }
    const arctic =
      remaining.length === 2
        ? arcticCall(spot, remaining[0] ?? "unknown", state.arcticSafe)
        : undefined;
    return {
      state: {
        ...state,
        galeSafeSpots: remaining,
        secondStack: remaining.length === 0 ? null : state.secondStack,
      },
      alerts: [arctic ?? galeCall(spot, remaining.length === 0 ? state.secondStack : null)],
    };
  },
} satisfies EncounterTrigger<State>;

const arctic = {
  id: "arctic-assault",
  eventKind: "MapEffect",
  match: { location: ["00", "01", "02", "03", "04", "05", "06", "07"], flags: "00020001" },
  postRun: ({ state, event }) => {
    if (state.arcticSlots.includes(event.location)) {
      return {};
    }
    const slots = [...state.arcticSlots, event.location];
    if (slots.length < 2) {
      return { state: { ...state, arcticSlots: slots, arcticSafe: [] } };
    }
    const round = state.arcticRound + 1;
    const unsafe = new Set(slots.map((slot) => iceWallCorner.get(slot)));
    const arcticSafe = quadrants.filter((dir) => !unsafe.has(dir));
    const next = { ...state, arcticRound: round, arcticSafe, arcticSlots: [] };
    if (round !== 2 || state.meteor === null || arcticSafe.length !== 2) {
      return { state: next };
    }
    const safe = state.meteor === "NW" ? (["NE", "SW"] as const) : (["NW", "SE"] as const);
    const available = arcticSafe.filter((dir) => safe.some((diagonal) => diagonal === dir));
    const [dir] = available;
    return {
      state: { ...next, meteor: null },
      alerts:
        available.length === 1 && dir !== undefined
          ? [callout("terrastormGroups", { values: { dir } })]
          : [],
    };
  },
} satisfies EncounterTrigger<State>;

export const galeTriggers: readonly EncounterTrigger<State>[] = [
  {
    id: "gale-cycle",
    eventKind: "StartsUsing",
    match: { abilityId: "844D", source: boss },
    updateState: ({ state }) => ({ ...state, spheres: {}, clones: [], galeSafeSpots: [] }),
  },
  {
    id: "gale-stack-type",
    eventKind: "StartsUsing",
    match: { abilityId: ["845C", "845D"], source: boss },
    suppressMs: 30000,
    updateState: ({ state, event }) => ({
      ...state,
      firstStack: event.abilityId === "845D" ? "healer" : "partner",
      secondStack: event.abilityId === "845D" ? "partner" : "healer",
    }),
  },
  {
    id: "gale-clones",
    eventKind: "ActionEffect",
    match: { abilityId: ["844F", "8450", "8451", "8452"], source: "Golbez's Shadow" },
    postRun: ({ state, event }) => {
      const direction = cloneDirections.get(event.abilityId);
      if (direction === undefined || state.clones.includes(direction)) {
        return {};
      }
      const clones = [...state.clones, direction];
      const [first, second, third, fourth] = clones;
      return {
        state: { ...state, clones },
        alerts:
          first !== undefined && second !== undefined && third !== undefined && fourth !== undefined
            ? [
                callout("cloneOrder", {
                  severity: "info",
                  values: { first, second, third, fourth },
                }),
              ]
            : [],
      };
    },
  },
  {
    id: "terrastorm",
    eventKind: "MapEffect",
    match: { location: ["08", "09"], flags: "00010004" },
    postRun: ({ state, event }) => {
      const count = state.terrastormCount + 1;
      const meteor = event.location === "08" ? "NW" : "NE";
      return {
        state: { ...state, terrastormCount: count, meteor },
        alerts: count === 2 ? [] : [callout(meteor === "NW" ? "neSw" : "nwSe")],
      };
    },
  },
  collectSpheres,
  followup,
  arctic,
];
