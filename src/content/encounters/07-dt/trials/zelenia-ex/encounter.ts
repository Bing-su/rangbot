import {
  type EncounterDefinition,
  type EncounterTrigger,
  type RuleContext,
  type SharedState,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";
import { hasCoordinate } from "$src/content/geometry";

import { type Bait, type Phase, type State, bloomTriggers } from "./blooms";
import { type Settings, type Strategy, settings } from "./settings";

const boss = "Zelenia";
const baitEffects = { effectId: "B9A", count: ["2F6", "2F7"] } as const;
const phaseIds = ["A8B5", "A8CD", "A8B9", "AA14", "AA15", "AA16", "AA17", "AA18"] as const;
const phaseByAbility = new Map<string, Phase | undefined>([
  ["A8B5", "adds"],
  ["A8CD", "phase2"],
  ["A8B9", "bloom1"],
  ["AA14", "bloom2"],
  ["AA15", "bloom3"],
  ["AA16", "bloom4"],
  ["AA17", "bloom5"],
  ["AA18", "bloom6"],
]);
type Groups = { phase: "StartsUsing" | "ActionEffect" };
type Definition = EncounterDefinition<State, Groups, Settings>;
type Trigger = EncounterTrigger<State, SharedState, Settings>;

function trackPhase({ state, event }: RuleContext<"StartsUsing" | "ActionEffect", State>): State {
  const phase = phaseByAbility.get(event.abilityId);
  if (phase === undefined || phase === state.phase) {
    return state;
  }
  return {
    ...state,
    phase,
    bloom4Half: null,
    chakram: null,
    bloom5Directions: null,
    bloom6Rose: null,
  };
}

function firstBait(bait: Bait, strategy: Strategy, role: "dps" | "tank" | "healer" | undefined) {
  if (strategy === "none" || role === undefined) {
    return bait;
  }
  const dps = role === "dps";
  if (strategy === "dpsIn") {
    return dps ? "in" : "out";
  }
  const baiting = dps === (strategy === "dpsFirst");
  return baiting === (bait === "near") ? "in" : "out";
}

const escelon = {
  id: "escelon-bait",
  eventKind: "GainsEffect",
  match: baitEffects,
  condition: ({ state, nowMs }) => state.baits.length < 2 || nowMs >= state.baitsUntilMs,
  postRun: ({ state, event, context, world, nowMs }) => {
    const bait: Bait = event.count === "2F6" ? "near" : "far";
    const first = nowMs < state.baitsUntilMs ? state.baits[0] : undefined;
    if (first === undefined) {
      return { state: { ...state, baits: [bait], baitsUntilMs: nowMs + 30000 } };
    }
    const start = firstBait(first, context.options.escelonsFall, world.player.role());
    return {
      state: { ...state, baits: [first, bait] },
      alerts: [
        callout(first === bait ? "swapAfterFirstAndThird" : "swapAfterSecond", {
          severity: "info",
          durationMs: 19000,
          values: { start },
        }),
      ],
    };
  },
} satisfies Trigger;

const powerBreak = {
  id: "power-break",
  eventKind: "StartsUsing",
  match: { abilityId: ["A8B0", "A8B1"], source: "Zelenia's Shade" },
  postRun: ({ event }) => {
    if (!hasCoordinate(event.heading)) {
      return { diagnostic: "insufficientEvidence" };
    }
    const facesSouth = Math.abs(Math.round(2 - (2 * event.heading) / Math.PI) % 4) === 2;
    const cleavesEast = (event.abilityId === "A8B0") !== facesSouth;
    return { alerts: [callout(cleavesEast ? "west" : "east", { severity: "info" })] };
  },
} satisfies EncounterTrigger<State>;

export const encounter = defineEncounter({
  id: "dt-trial-zelenia-ex",
  zoneId: "4F7",
  settings,
  initialState: (): State => ({
    phase: "phase1",
    baits: [],
    baitsUntilMs: 0,
    tiles: {},
    bloom4Half: null,
    chakram: null,
    bloom5Directions: null,
    bloom6Rose: null,
  }),
  triggers: [
    {
      id: "phase",
      eventGroup: "phase",
      match: { abilityId: phaseIds },
      suppressMs: 5000,
      events: {
        StartsUsing: { updateState: trackPhase },
        ActionEffect: { updateState: trackPhase },
      },
    },
    escelon,
    onCast("thorned-catharsis", { abilityId: "A89E", source: boss }, responses.aoe()),
    {
      id: "shock-tower",
      eventKind: "headMarker",
      match: { markerId: "0244" },
      condition: (context) => context.state.phase === "phase1" && isYou(context),
      alert: callout("donutTower", { severity: "info" }),
    },
    {
      id: "shock-spread",
      eventKind: "headMarker",
      match: { markerId: "0245" },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "shock-move",
      eventKind: "headMarker",
      match: { markerId: "0245" },
      condition: isYou,
      delayMs: 7000,
      alert: callout("global.move", { severity: "info" }),
    },
    {
      id: "bloom-4-stack",
      eventKind: "headMarker",
      match: { markerId: "0255" },
      alert: callout("supportDpsStacks", { severity: "info" }),
    },
    powerBreak,
    {
      id: "specter-of-the-lost",
      eventKind: "StartsUsing",
      match: { abilityId: "A89F", source: boss },
      postRun: ({ world }) => ({
        alerts: [
          world.player.isRole("tank")
            ? callout("global.tankTethers")
            : callout("avoidTankTethers", { severity: "info" }),
        ],
      }),
    },
    {
      id: "stock-break",
      eventKind: "StartsUsing",
      match: { abilityId: "A8D5", source: boss },
      alert: callout("stackFive", { severity: "info" }),
    },
    {
      id: "blessed-barricade",
      eventKind: "StartsUsing",
      match: { abilityId: "A8B5", source: boss },
      alert: callout("barricadeSides", { severity: "info" }),
    },
    {
      id: "spearpoint-push",
      eventKind: "headMarker",
      match: { markerId: "0017" },
      condition: isYou,
      alert: callout("swordOut", { severity: "info" }),
    },
    {
      id: "perfumed-quietus",
      eventKind: "StartsUsing",
      match: { abilityId: "A8CD", source: boss },
      delayMs: 3900,
      response: responses.bigAoe(),
    },
    {
      id: "bloom-4-thorns",
      eventKind: "StartsUsing",
      match: { abilityId: "A8C3" },
      alert: callout("bloom4Thorns", { severity: "info" }),
    },
    ...bloomTriggers,
  ],
} satisfies Definition);
