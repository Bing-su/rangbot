import { type EncounterTrigger, type RuleContext, callout, isYou } from "$src/content/api";

type Color = "red" | "grey";
type Phase =
  | "phase1"
  | "adds"
  | "phase2"
  | "bloom1"
  | "bloom2"
  | "bloom3"
  | "bloom4"
  | "bloom5"
  | "bloom6";
type Bait = "near" | "far";
type Corner = "NE" | "SE" | "SW" | "NW";
type Pose = { x: number; y: number; heading: number };
type State = {
  phase: Phase;
  baits: readonly Bait[];
  baitsUntilMs: number;
  tiles: Readonly<Record<string, Color>>;
  bloom4Half: "north" | "south" | null;
  chakram: Pose | null;
  bloom5Directions: readonly [Corner, Corner] | null;
  bloom6Rose: boolean | null;
};
type MarkerContext = RuleContext<"headMarker", State>;

const tileSlots = [
  "04",
  "05",
  "06",
  "07",
  "08",
  "09",
  "0A",
  "0B",
  "0C",
  "0D",
  "0E",
  "0F",
  "10",
  "11",
  "12",
  "13",
] as const;
const flags = ["01000040", "00020001", "00800040"] as const;
const tileUpdates = { location: tileSlots, flags };

const innerWNW = "0A";
const outerNNE = "0C";
const outerENE = "0D";
const outerSSE = "0F";
const outerSSW = "10";
const roseMarker = { markerId: "0250" };
const thunderIV = { abilityId: ["A9BA", "A9BB"] } as const;

function rosesHalf(tiles: State["tiles"]): State["bloom4Half"] {
  const southeast = tiles[outerSSE];
  const southwest = tiles[outerSSW];
  if (southeast === "red" || southwest === "red") {
    return "north";
  }
  return southeast === "grey" && southwest === "grey" ? "south" : null;
}

function roseOnYou(context: MarkerContext): boolean | undefined {
  if (isYou(context)) {
    return true;
  }
  const { world, event } = context;
  const role = world.player.role();
  const marked = world.actor(event.targetId).role();
  if (role === undefined || marked === undefined) {
    return undefined;
  }
  return (role === "dps") === (marked === "dps");
}

function safeChakramDirections(
  { x, y, heading }: Pose,
  tile: Color,
): readonly [Corner, Corner] | null {
  const safe: readonly Corner[] = tile === "grey" ? ["NE", "SW"] : ["SE", "NW"];
  const facing = Math.round(2 - (2 * heading) / Math.PI);
  let cleaved: readonly Corner[];
  if (facing % 2 !== 0) {
    cleaved = y < 100 ? ["NE", "NW"] : ["SE", "SW"];
  } else {
    cleaved = x < 100 ? ["NW", "SW"] : ["NE", "SE"];
  }
  const first = safe.find((corner) => !cleaved.includes(corner));
  const second = safe.find((corner) => cleaved.includes(corner));
  return first === undefined || second === undefined ? null : [first, second];
}

function chakramDecision(state: State) {
  const tile = state.tiles[outerNNE];
  if (
    state.phase !== "bloom5" ||
    state.chakram === null ||
    tile === undefined ||
    state.bloom5Directions !== null
  ) {
    return { state };
  }
  const directions = safeChakramDirections(state.chakram, tile);
  if (directions === null) {
    return { state };
  }
  return {
    state: { ...state, bloom5Directions: directions },
    alerts: [callout("bloom5Start", { severity: "info", values: { direction: directions[0] } })],
  };
}

const tileTracker = {
  id: "bloom-tiles",
  eventKind: "MapEffect",
  match: tileUpdates,
  postRun: ({ event, state }) => {
    const color: Color = event.flags === "00020001" ? "grey" : "red";
    return chakramDecision({ ...state, tiles: { ...state.tiles, [event.location]: color } });
  },
} satisfies EncounterTrigger<State>;

const bloom1 = {
  id: "bloom-1",
  eventKind: "headMarker",
  match: { markerId: ["00A7", "00A8"] },
  postRun: ({ event }) => ({
    alerts: [
      callout(event.markerId === "00A7" ? "bloom1Clockwise" : "bloom1Counterclockwise", {
        severity: "info",
      }),
    ],
  }),
} satisfies EncounterTrigger<State>;

const bloom2 = {
  id: "bloom-2",
  eventKind: "StartsUsing",
  match: thunderIV,
  condition: ({ state }) => state.phase === "bloom2" && state.tiles[innerWNW] !== undefined,
  suppressMs: 30000,
  postRun: ({ state, event }) => {
    const innerWest = state.tiles[innerWNW] === "red";
    let key = innerWest ? "bloom2OutEast" : "bloom2OutWest";
    if (event.abilityId === "A9BB") {
      key = innerWest ? "bloom2InWest" : "bloom2InEast";
    }
    return { alerts: [callout(key, { severity: "info", durationMs: 11400 })] };
  },
} satisfies EncounterTrigger<State>;

const bloom3 = {
  id: "bloom-3-rose-marker",
  eventKind: "headMarker",
  match: roseMarker,
  condition: (context) => context.state.phase === "bloom3" && roseOnYou(context) !== undefined,
  suppressMs: 10000,
  postRun: (context) => ({
    alerts: [
      callout(roseOnYou(context) === true ? "roseOnYou" : "soakTower", { severity: "info" }),
    ],
  }),
} satisfies EncounterTrigger<State>;

const bloom4Half = {
  id: "bloom-4-rose-half",
  eventKind: "MapEffect",
  match: tileUpdates,
  condition: ({ state }) => state.phase === "bloom4",
  delayMs: 500,
  suppressMs: 100000,
  postRun: ({ state }) => {
    const half = rosesHalf(state.tiles);
    return {
      state: { ...state, bloom4Half: half },
      ...(half === null
        ? { diagnostic: "insufficientEvidence" }
        : {
            alerts: [callout(half === "north" ? "rosesNorth" : "rosesSouth", { severity: "info" })],
          }),
    };
  },
} satisfies EncounterTrigger<State>;

const bloom4Rose = {
  id: "bloom-4-rose-marker",
  eventKind: "headMarker",
  match: roseMarker,
  condition: (context) => context.state.phase === "bloom4" && roseOnYou(context) !== undefined,
  suppressMs: 10000,
  postRun: (context) => {
    const rose = roseOnYou(context) === true;
    const half = context.state.bloom4Half ?? rosesHalf(context.state.tiles);
    if (half === null) {
      return { alerts: [callout(rose ? "roseOnYou" : "spreadOnYou", { severity: "info" })] };
    }
    const north = rose === (half === "north");
    return {
      alerts: [
        callout(rose ? "bloom4PersonalRose" : "bloom4PersonalSpread", {
          severity: "info",
          values: { half: north ? "north" : "south" },
        }),
      ],
    };
  },
} satisfies EncounterTrigger<State>;

const bloom5Chakram = {
  id: "bloom-5-chakram",
  eventKind: "ActorSetPos",
  condition: ({ state, event }) =>
    state.phase === "bloom5" &&
    state.chakram === null &&
    /^40[0-9A-F]{6}$/i.test(event.id) &&
    Math.abs(100 - event.x) >= 2 &&
    Math.abs(100 - event.y) >= 2,
  postRun: ({ state, event }) =>
    chakramDecision({
      ...state,
      chakram: { x: event.x, y: event.y, heading: event.heading },
    }),
} satisfies EncounterTrigger<State>;

const bloom5Movement = {
  id: "bloom-5-movement",
  eventKind: "StartsUsing",
  match: thunderIV,
  condition: ({ state }) => state.phase === "bloom5",
  suppressMs: 30000,
  postRun: ({ state, event }) => ({
    alerts: [
      callout(event.abilityId === "A9BB" ? "bloom5InFirst" : "bloom5OutFirst", {
        severity: "info",
        durationMs: 11400,
        values: {
          first: state.bloom5Directions?.[0] ?? "unknown",
          second: state.bloom5Directions?.[1] ?? "unknown",
        },
      }),
    ],
  }),
} satisfies EncounterTrigger<State>;

const bloom6Rose = {
  id: "bloom-6-rose-marker",
  eventKind: "headMarker",
  match: roseMarker,
  condition: (context) => context.state.phase === "bloom6" && roseOnYou(context) !== undefined,
  suppressMs: 10000,
  postRun: (context) => {
    const rose = roseOnYou(context) === true;
    return {
      state: { ...context.state, bloom6Rose: rose },
      alerts: [callout(rose ? "roseOnYou" : "towerLater", { severity: "info" })],
    };
  },
} satisfies EncounterTrigger<State>;

function bloom6Message(state: State, abilityId: string) {
  if (state.bloom6Rose === null) {
    return "bloom6Dodge";
  }
  if (!state.bloom6Rose) {
    return "bloom6Tower";
  }
  const tile = state.tiles[outerENE];
  if (tile === undefined) {
    return "bloom6RoseUnknown";
  }
  const inside = (abilityId === "A8E1") === (tile === "red");
  return inside ? "bloom6RoseIn" : "bloom6RoseOut";
}

const bloom6Movement = {
  id: "bloom-6-movement",
  eventKind: "StartsUsing",
  match: { abilityId: ["A8DF", "A8E1"] },
  // These Holy Hazard casts follow the sixth Bloom and use its rose assignment.
  condition: ({ state }) => state.phase === "bloom6",
  suppressMs: 30000,
  postRun: ({ state, event }) => ({
    alerts: [
      callout(bloom6Message(state, event.abilityId), { severity: "info", durationMs: 11400 }),
    ],
  }),
} satisfies EncounterTrigger<State>;

const bloomTriggers = [
  tileTracker,
  bloom1,
  bloom2,
  bloom3,
  bloom4Half,
  bloom4Rose,
  bloom5Chakram,
  bloom5Movement,
  bloom6Rose,
  bloom6Movement,
] as const;

export { type Bait, type Phase, type State, bloomTriggers };
