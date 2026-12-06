import {
  type EncounterDefinition,
  type RuleContext,
  callout,
  defineEncounter,
  hasCoordinate,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

type Quadrant = "SW" | "SE" | "NE" | "NW";
type ClusterRay = { abilityId: string; quadrant: Quadrant; endsAtMs: number };
type State = {
  hasSeenTopazStones: boolean;
  stoneCount: number;
  acidicSlaver: boolean;
  clusterRay: ClusterRay | null;
};

const source = "Proto-Carbuncle";
const rayQuadrant = new Map<string, Quadrant>([
  ["0,1", "SW"],
  ["1,0", "SE"],
  ["0,-1", "NE"],
  ["-1,0", "NW"],
]);

function topazCluster({ state, event, nowMs }: RuleContext<"StartsUsing", State>) {
  const { x, y } = event;
  if (!hasCoordinate(x) || !hasCoordinate(y)) {
    return { diagnostic: "insufficientEvidence" as const };
  }
  // Adjacent stones are 7.5 yalms from the arena center along one axis.
  const offset = `${Math.round((x - 100) / 7.5)},${Math.round((y - 100) / 7.5)}`;
  const quadrant = rayQuadrant.get(offset);
  if (quadrant === undefined) {
    return {};
  }
  const { abilityId, castTimeMs } = event;
  const prior = state.clusterRay;
  // The short and long rays start together. A resolved ray cannot belong to a new cast.
  if (prior === null || prior.abilityId === abilityId || nowMs >= prior.endsAtMs) {
    return {
      state: { ...state, clusterRay: { abilityId, quadrant, endsAtMs: nowMs + castTimeMs } },
    };
  }
  const firstRay = abilityId === "76E7" ? quadrant : prior.quadrant;
  const lastRay = abilityId === "76EA" ? quadrant : prior.quadrant;
  return {
    state: { ...state, clusterRay: null },
    alerts: [
      callout("topazCluster", {
        severity: "info",
        durationMs: 7000,
        values: { start: lastRay, end: firstRay },
      }),
    ],
  };
}

export const encounter = defineEncounter({
  id: "ew-raid-p5n",
  zoneId: "439",
  initialState: (): State => ({
    hasSeenTopazStones: false,
    stoneCount: 0,
    acidicSlaver: false,
    clusterRay: null,
  }),
  triggers: [
    onCast("searing-ray", { abilityId: "76D7", source }, responses.getBehind()),
    {
      id: "searing-ray-reflected",
      eventKind: "StartsUsing",
      match: { abilityId: "76D8", source },
      postRun: ({ state }) => ({
        alerts: [
          callout(state.acidicSlaver && state.stoneCount > 0 ? "goFrontAvoid" : "global.goFront"),
        ],
      }),
    },
    {
      id: "ruby-glow",
      eventKind: "StartsUsing",
      match: { abilityId: ["76D4", "76D5"], source },
      suppressMs: 1000,
      response: responses.aoe(),
    },
    onCast("crunch", { abilityId: ["76F0", "76F1"], source }, responses.tankBuster()),
    {
      id: "count-topaz-stones",
      eventKind: "StartsUsing",
      match: { abilityId: "76DF", source },
      updateState: ({ state }) => ({ ...state, stoneCount: state.stoneCount + 1 }),
    },
    {
      id: "topaz-stones",
      eventKind: "ActionEffect",
      match: { abilityId: "76DE", source, targetIndex: 0 },
      postRun: ({ state }) => {
        const { hasSeenTopazStones, stoneCount, acidicSlaver } = state;
        const next = { ...state, hasSeenTopazStones: true };
        if (!hasSeenTopazStones || stoneCount === 0 || (stoneCount === 2 && acidicSlaver)) {
          return { state: next };
        }
        return {
          state: next,
          alerts: [callout(stoneCount < 4 ? "emptyTile" : "avoidPuddles", { severity: "info" })],
        };
      },
    },
    {
      id: "clear-topaz-stones",
      eventKind: "ActionEffect",
      match: { abilityId: "76DE", source, targetIndex: 0 },
      delayMs: 9000,
      postRun: ({ state }) => ({ state: { ...state, stoneCount: 0 } }),
    },
    {
      id: "topaz-cluster",
      eventKind: "StartsUsing",
      match: { abilityId: ["76E7", "76EA"], source },
      postRun: topazCluster,
    },
    {
      id: "clear-topaz-cluster",
      eventKind: "ActionEffect",
      match: { abilityId: "76E6", source },
      updateState: ({ state }) => ({ ...state, clusterRay: null }),
    },
    onCast("sonic-howl", { abilityId: "76F2", source }, responses.aoe()),
    {
      id: "acidic-slaver",
      eventKind: "StartsUsing",
      match: { abilityId: "78EB", source },
      updateState: ({ state }) => ({ ...state, acidicSlaver: true }),
    },
    {
      id: "venom-rain",
      eventKind: "headMarker",
      match: { markerId: "0178" },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "venom-pool",
      eventKind: "headMarker",
      match: { markerId: "0064" },
      response: responses.stack(),
    },
    {
      id: "starving-stampede",
      eventKind: "StartsUsing",
      match: { abilityId: "79E9", source },
      delayMs: 2000,
      suppressMs: 5000,
      alert: callout("starvingStampede", { severity: "info", durationMs: 5000 }),
    },
  ],
} satisfies EncounterDefinition<State>);
