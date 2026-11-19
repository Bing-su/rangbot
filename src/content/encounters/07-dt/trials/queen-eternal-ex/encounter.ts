import {
  type EncounterDefinition,
  type EncounterTrigger,
  type RuleContext,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

import { coronationScan, coronationTether, iceTether } from "./positions";
import { type Element, type Phase, type State, emptyCoronation } from "./state";

const boss = "Queen Eternal";
type Groups = { phase: "StartsUsing" | "ActionEffect" };

const phases: Readonly<Record<string, Phase | undefined>> = {
  A019: "wind",
  A01A: "earth",
  A01B: "ice",
  A01C: "p1",
  A04B: "p2",
  A04D: "p2",
};
const slots: Readonly<Record<string, Element | undefined>> = {
  "09": "wind",
  "0A": "earth",
  "0B": "ice",
};

function observePhase({ event, state }: RuleContext<"StartsUsing" | "ActionEffect", State>): State {
  const phase = phases[event.abilityId];
  if (phase === undefined || phase === state.phase) {
    return state;
  }
  if (phase === "wind") {
    return { ...state, phase, windKnockback: null };
  }
  if (phase === "earth") {
    return { ...state, phase, gravity: "tower" };
  }
  return { ...state, phase };
}

const aethertithe = [
  ["04000100", "groupsMiddleEast"],
  ["08000100", "groupsWestEast"],
  ["10000100", "groupsWestMiddle"],
] as const;

const swapBuster = responses.tankBuster({ severity: "alert" });
const prosecution = {
  id: "prosecution-of-war",
  eventKind: "StartsUsing",
  match: { abilityId: "A00A", source: boss },
  postRun: (context) => {
    if (context.world.player.isRole("tank") && !isYou(context)) {
      return { alerts: [callout("tankSwap", { severity: "alarm" })] };
    }
    return swapBuster.evaluate(context);
  },
} satisfies EncounterTrigger<State>;

export const encounter = defineEncounter({
  id: "dt-trial-queen-eternal-ex",
  zoneId: "4DB",
  initialState: (): State => ({
    phase: "p1",
    windKnockback: null,
    gravity: "tower",
    authoritySpread: false,
    clockwise: null,
    counterclockwise: null,
    coronation: emptyCoronation(),
  }),
  triggers: [
    {
      id: "phase",
      eventGroup: "phase",
      match: { source: boss },
      events: {
        StartsUsing: {
          match: { abilityId: ["A019", "A01A", "A01B", "A01C"] },
          updateState: observePhase,
        },
        ActionEffect: {
          match: { abilityId: ["A019", "A01A", "A01B", "A01C", "A04B", "A04D"] },
          updateState: observePhase,
        },
      },
    },
    {
      id: "legitimate-force",
      eventKind: "StartsUsing",
      match: { abilityId: ["A01E", "A020"], source: boss },
      condition: ({ state }) => state.phase !== "wind" && state.phase !== "p2",
      postRun: ({ event }) => ({
        alerts: [
          callout(event.abilityId === "A01E" ? "global.rightThenLeft" : "global.leftThenRight"),
        ],
      }),
    },
    {
      id: "raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["7692", "A01C", "A04E", "A059", "A05A"], source: boss },
      response: responses.aoe(),
    },
    prosecution,
    {
      id: "shift-raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["A019", "A01A", "A01B", "A04F"], source: boss },
      response: responses.bigAoe(),
    },
    ...aethertithe.map(
      ([flags, key]) =>
        ({
          id: "aethertithe-" + flags,
          eventKind: "MapEffect",
          match: { flags, location: "00" },
          alert: callout(key, { severity: "info" }),
        }) satisfies EncounterTrigger<State>,
    ),
    {
      id: "aeroquell",
      eventKind: "StartsUsing",
      match: { abilityId: "A025", source: boss },
      suppressMs: 1000,
      alert: callout("global.healerGroups", { severity: "info" }),
    },
    {
      id: "wind-knockback-direction",
      eventKind: "GainsEffect",
      match: { effectId: ["105D", "105E"] },
      condition: isYou,
      updateState: ({ event, state }) => ({
        ...state,
        windKnockback: event.effectId === "105E" ? "right" : "left",
      }),
    },
    {
      id: "wind-legitimate-force",
      eventKind: "StartsUsing",
      match: { abilityId: ["A01E", "A020"], source: boss },
      condition: ({ state }) => state.phase === "wind",
      delayMs: 500,
      postRun: ({ event, state }) => ({
        alerts: [
          callout("windForce", {
            severity: "info",
            durationMs: 13300,
            values: {
              sequence: event.abilityId === "A01E" ? "rightLeft" : "leftRight",
              knockback: state.windKnockback ?? "unknown",
            },
          }),
        ],
      }),
    },
    {
      id: "divide-and-conquer",
      eventKind: "StartsUsing",
      match: { abilityId: "A017", source: boss },
      response: responses.spread(),
    },
    {
      id: "earth-up",
      eventKind: "ActionEffect",
      match: { abilityId: "A01A" },
      suppressMs: 1000,
      alert: callout("up", { severity: "info" }),
    },
    {
      id: "earth-first-towers",
      eventKind: "ActionEffect",
      match: { abilityId: "A028" },
      delayMs: 14300,
      alert: callout("downSoak", { severity: "info" }),
    },
    {
      id: "earth-pillar",
      eventKind: "StartsUsing",
      match: { abilityId: "A02C" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, gravity: "spread" }),
      response: responses.spread(),
    },
    {
      id: "earth-ray",
      eventKind: "Tether",
      match: { id: "0011" },
      condition: ({ event, world }) => world.player.matches(event.sourceId),
      updateState: ({ state }) => ({ ...state, gravity: "cone" }),
      alert: callout("coneOnYou", { severity: "info" }),
    },
    {
      id: "earth-empire-towers",
      eventKind: "StartsUsing",
      match: { abilityId: "A02B" },
      delayMs: 500,
      postRun: ({ state }) =>
        state.gravity === "tower" ? { alerts: [callout("downSoak", { severity: "info" })] } : {},
    },
    {
      id: "earth-boulder",
      eventKind: "headMarker",
      match: { markerId: "022F" },
      suppressMs: 1000,
      response: responses.spread(),
    },
    {
      id: "weighty-blow",
      eventKind: "StartsUsing",
      match: { abilityId: "A033", source: boss },
      alert: callout("behindRocks", { severity: "info" }),
    },
    coronationScan,
    coronationTether,
    {
      id: "authority-bait",
      eventKind: "StartsUsing",
      match: { abilityId: "A041", source: boss },
      updateState: ({ state }) => ({ ...state, authoritySpread: false }),
      alert: callout("global.baitPuddles", { severity: "info" }),
    },
    {
      id: "authority-debuff",
      eventKind: "GainsEffect",
      match: { effectId: "105A" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, authoritySpread: true }),
    },
    {
      id: "authority-mechanics",
      eventKind: "GainsEffect",
      match: { effectId: "105A" },
      delayMs: 1000,
      suppressMs: 1000,
      postRun: ({ state }) => ({
        alerts: [
          callout(state.authoritySpread ? "flareThenDorito" : "stackThenDorito", {
            severity: "info",
          }),
        ],
      }),
    },
    {
      id: "ice-motion",
      eventKind: "headMarker",
      match: { markerId: "022A" },
      suppressMs: 1000,
      alert: callout("moveAround", { severity: "info" }),
    },
    iceTether,
    {
      id: "radical-shift-platforms",
      eventKind: "MapEffect",
      match: { flags: ["00200010", "00020001"], location: ["09", "0A", "0B"] },
      updateState: ({ event, state }) => {
        const platform = slots[event.location];
        if (platform === undefined) {
          return state;
        }
        return event.flags === "00020001"
          ? { ...state, clockwise: platform }
          : { ...state, counterclockwise: platform };
      },
    },
    {
      id: "radical-shift-rotation",
      eventKind: "MapEffect",
      match: { flags: ["08000400", "01000080"], location: "0C" },
      postRun: ({ state, event }) => ({
        alerts: [
          callout("platformThenSpread", {
            severity: "info",
            values: {
              platform:
                (event.flags === "08000400" ? state.clockwise : state.counterclockwise) ??
                "unknown",
            },
          }),
        ],
      }),
    },
    {
      id: "tyrannys-grasp",
      eventKind: "StartsUsing",
      match: { abilityId: "A055", source: boss },
      alert: callout("backTankTowers", { severity: "info" }),
    },
  ],
} satisfies EncounterDefinition<State, Groups>);
