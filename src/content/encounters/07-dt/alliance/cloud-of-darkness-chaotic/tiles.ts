import {
  type EncounterTriggers,
  type RuleContext,
  beforeEffectExpires,
  callout,
  canInterrupt,
  isYou,
  missingPositionRequest,
  positionEvidence,
  responses,
} from "$src/content/api";

import type { State } from "./encounter";

const boss = "Cloud of Darkness";
const shadow = "Stygian Shadow";
const info = { severity: "info" } as const;
const positionAge = { maxAgeMs: 1000 };
const artMarkers: Readonly<Partial<Record<string, Art>>> = {
  "00EF": "right",
  "00F0": "left",
  "00F1": "stacks",
  "00F2": "protean",
};

type Art = "right" | "left" | "stacks" | "protean";
type Side = "lowX" | "highX";
export type TileState = {
  outerDarkness: boolean;
  playerSide: Side | null;
  sideInvalidatedAt: number;
  arts: Record<string, Art[]>;
};

function side(x: number | "" | undefined): Side | null {
  if (typeof x !== "number" || x === 0 || x === 100) {
    return null;
  }
  return x < 100 ? "lowX" : "highX";
}

function sameOuterSide({ event, state }: RuleContext<"StartsUsing", TileState>) {
  return state.outerDarkness && state.playerSide !== null && state.playerSide === side(event.x);
}

const thirdArt = {
  eventKind: "StartsUsing",
  match: { abilityId: ["9E20", "9E23"], source: shadow },
} as const;

export const tileTriggers = [
  {
    id: "outer-darkness-gain",
    eventKind: "GainsEffect",
    match: { effectId: "1052" },
    condition: isYou,
    updateState: ({ state }) => ({ ...state, outerDarkness: true }),
  },
  {
    id: "outer-darkness-lose",
    eventKind: "LosesEffect",
    match: { effectId: "1052" },
    condition: isYou,
    updateState: ({ state }) => ({ ...state, outerDarkness: false }),
  },
  {
    id: "tile-side",
    eventKind: "ActionEffect",
    match: { abilityId: ["9E08", "9E2E"] },
    suppressMs: 1000,
    task: { cancelOn: { triggerId: "looming-chaos" } },
    request: ({ world, state }) =>
      missingPositionRequest(
        world,
        [world.player.reference],
        { ...positionAge, notBeforeMs: state.sideInvalidatedAt },
        { maxAgeMs: 1000, timeoutMs: 750 },
      ),
    postRun: ({ world, state, query }) => {
      const sample = positionEvidence(
        world,
        world.player.id,
        { ...positionAge, notBeforeMs: state.sideInvalidatedAt },
        query,
      );
      return { state: { ...state, playerSide: side(sample?.x) } };
    },
  },
  {
    id: "atomos",
    eventKind: "AddedCombatant",
    match: { npcNameId: "13626" },
    suppressMs: 1000,
    alert: callout("killAdds", info),
  },
  {
    id: "particle-concentration",
    eventKind: "ActionEffect",
    match: { abilityId: "9E18", source: boss },
    alert: callout("global.getTowers", { ...info, durationMs: 6000 }),
  },
  {
    id: "ghastly-gloom",
    eventKind: "StartsUsing",
    match: { abilityId: ["9E09", "9E0B"], source: boss },
    postRun: ({ event }) => ({
      alerts: [callout(event.abilityId === "9E09" ? "corners" : "global.getUnder")],
    }),
  },
  {
    id: "shadow-flood",
    eventKind: "StartsUsing",
    match: { abilityId: "9E37", source: shadow },
    condition: (context) => sameOuterSide(context) && canInterrupt(context),
    alert: callout("interruptShadow"),
  },
  {
    id: "chaos-condensed-particle-beam",
    eventKind: "StartsUsing",
    match: { abilityId: "9E0D", source: boss },
    alert: callout("global.stackMarker"),
  },
  {
    id: "diffusive-force-particle-beam",
    eventKind: "StartsUsing",
    match: { abilityId: "9E10", source: boss },
    response: responses.spread(),
  },
  {
    id: "active-pivot-particle-beam",
    eventKind: "StartsUsing",
    match: { abilityId: ["9E13", "9E15"], source: boss },
    postRun: ({ event }) => ({
      alerts: [
        callout(event.abilityId === "9E13" ? "rotateClockwise" : "rotateCounterclockwise", info),
      ],
    }),
  },
  {
    id: "curse-of-darkness",
    eventKind: "StartsUsing",
    match: { abilityId: "9E33", source: shadow },
    response: responses.aoe(),
  },
  {
    id: "curse-of-darkness-laser",
    eventKind: "GainsEffect",
    match: { effectId: "953" },
    condition: isYou,
    delayMs: beforeEffectExpires(3000),
    alert: callout("faceLaserOut"),
  },
  {
    id: "excruciate",
    eventKind: "StartsUsing",
    match: { abilityId: "9E36", source: shadow },
    condition: (context) => isYou(context) || sameOuterSide(context),
    response: responses.tankCleave(),
  },
  {
    id: "phaser",
    eventKind: "StartsUsing",
    match: { abilityId: ["9E2F", "9E30"], source: shadow },
    condition: sameOuterSide,
    postRun: ({ event }) => ({
      alerts: [callout(event.abilityId === "9E2F" ? "sidesThenMiddle" : "middleThenSides", info)],
    }),
  },
  {
    id: "evil-seed",
    eventKind: "headMarker",
    match: { markerId: "0227" },
    condition: isYou,
    alert: callout("placeBramble", info),
  },
  {
    id: "thorny-vine",
    eventKind: "GainsEffect",
    match: { effectId: "1BD" },
    condition: isYou,
    alert: callout("breakChains", info),
  },
  {
    id: "third-art-telegraph",
    eventKind: "headMarker",
    match: { target: shadow },
    updateState: ({ event, state }) => {
      const step = artMarkers[event.markerId];
      const actor = event.targetId;
      const steps = state.arts[actor] ?? [];
      if (step === undefined || steps.length >= 3) {
        return state;
      }
      return { ...state, arts: { ...state.arts, [actor]: [...steps, step] } };
    },
  },
  {
    id: "third-art-initial",
    ...thirdArt,
    condition: sameOuterSide,
    delayMs: 2000,
    postRun: ({ event, state }: RuleContext<"StartsUsing", State>) => ({
      alerts: [
        callout("thirdArtStart", {
          ...info,
          values: { first: state.arts[event.sourceId]?.[0] ?? "unknown" },
        }),
      ],
    }),
  },
  {
    id: "third-art-order",
    ...thirdArt,
    condition: sameOuterSide,
    delayMs: 7500,
    postRun: ({ event, state }: RuleContext<"StartsUsing", State>) => {
      const [first = "unknown", second = "unknown", third = "unknown"] =
        state.arts[event.sourceId] ?? [];
      return { alerts: [callout("thirdArtOrder", { values: { first, second, third } })] };
    },
  },
  {
    id: "third-art-cleanup",
    eventKind: "ActionEffect",
    match: thirdArt.match,
    updateState: ({ event, state }) => ({
      ...state,
      arts: { ...state.arts, [event.sourceId]: [] },
    }),
  },
  {
    id: "looming-chaos",
    eventKind: "StartsUsing",
    match: { abilityId: "A2CB", source: boss },
    updateState: ({ nowMs, state }) => ({ ...state, playerSide: null, sideInvalidatedAt: nowMs }),
    alert: callout("playerSwaps", info),
  },
  {
    id: "looming-chaos-enmity",
    eventKind: "ActionEffect",
    match: { abilityId: "A2CB", source: boss },
    condition: ({ world }) => world.player.isRole("tank"),
    delayMs: 3000,
    suppressMs: 1000,
    alert: callout("provokeBoss"),
  },
  {
    id: "feint-particle-beam",
    eventKind: "headMarker",
    match: { markerId: "00C5" },
    condition: isYou,
    alert: callout("chasingAoeOnYou"),
  },
] satisfies EncounterTriggers<State>;
