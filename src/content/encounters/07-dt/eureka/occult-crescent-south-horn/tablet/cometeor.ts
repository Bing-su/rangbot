import { type EncounterTrigger, type EncounterTriggers, callout, isYou } from "$src/content/api";
import type { State } from "$src/content/encounters/07-dt/eureka/occult-crescent-south-horn/state";

import { evidenceDeadlineMs, meteorSide, tablet } from "./positions";
import type { Platform, TabletState } from "./state";

const cometMarkers = ["023E", "023F"] as const;
const sideOfMarker = (id: string): Platform => (id === "023E" ? "N" : "S");
const otherSide = (side: Platform): Platform => (side === "N" ? "S" : "N");

function hasMeteor(state: TabletState) {
  return (
    state.meteorApplication !== null &&
    state.cometeorAt !== null &&
    state.meteorApplication >= state.cometeorAt - 250
  );
}

const resetMeteor = {
  id: "tablet-meteor-status-lost",
  eventKind: "LosesEffect",
  match: { effectId: "1102" },
  condition: isYou,
  capture: ({ state }) => ({ application: state.tablet.meteorApplication }),
  delayMs: 6000,
  guard: ({ state, capture }) => state.tablet.meteorApplication === capture.application,
  postRun: ({ state }) => ({
    state: { ...state, tablet: { ...state.tablet, meteorApplication: null } },
  }),
} satisfies EncounterTrigger<State, { application: number | null }>;

const cometLaunch = {
  id: "tablet-portentous-comet",
  eventKind: "headMarker",
  match: { markerId: cometMarkers },
  condition: ({ event, state }) => {
    const { cometTargets, cometeorAt } = state.tablet;
    const side = sideOfMarker(event.markerId);
    return (
      cometeorAt !== null &&
      !Object.hasOwn(cometTargets, event.targetId) &&
      Object.values(cometTargets).filter((value) => value === side).length < 2
    );
  },
  updateState: ({ event, state }) => ({
    ...state,
    tablet: {
      ...state.tablet,
      cometTargets: {
        ...state.tablet.cometTargets,
        [event.targetId]: sideOfMarker(event.markerId),
      },
    },
  }),
  capture: ({ state, world }) => {
    const { cometTargets, cometeorAt, cometeor } = state.tablet;
    const localId = Object.keys(cometTargets).find((id) => world.player.matches(id));
    return {
      complete: Object.keys(cometTargets).length === 4,
      markedSide: localId === undefined ? null : (cometTargets[localId] ?? null),
      waveAt: cometeorAt,
      movement: cometeor,
    };
  },
  delayMs: ({ capture }) => (capture.complete && capture.markedSide === null ? 9700 : 0),
  guard: ({ capture, state }) => capture.waveAt === state.tablet.cometeorAt,
  postRun: ({ state, capture }) => {
    if (!capture.complete || capture.movement === null) {
      return undefined;
    }
    if (capture.markedSide !== null) {
      return {
        alerts: [
          callout("cometLaunch." + otherSide(capture.markedSide) + "." + capture.movement, {
            durationMs: 16700,
          }),
        ],
      };
    }
    return {
      alerts: [
        hasMeteor(state.tablet)
          ? callout("launchOverBoss", { durationMs: 7000 })
          : callout("launchTowardsBoss", { durationMs: 7000, severity: "info" }),
      ],
    };
  },
} satisfies EncounterTrigger<
  State,
  {
    complete: boolean;
    markedSide: Platform | null;
    waveAt: number | null;
    movement: TabletState["cometeor"];
  }
>;

export const cometeorTriggers = [
  {
    id: "tablet-cometeor",
    eventKind: "StartsUsing",
    match: { source: tablet, abilityId: ["A2E4", "A2E5"] },
    updateState: ({ event, nowMs, state }) => ({
      ...state,
      tablet: {
        ...state.tablet,
        cometeor: event.abilityId === "A2E4" ? "out" : "inKnockback",
        cometeorAt: nowMs,
        cometTargets: {},
        meteorSide: null,
      },
    }),
    delayMs: evidenceDeadlineMs,
    postRun: ({ state, world, nowMs }) => {
      const current = state.tablet;
      if (
        current.cometeor === null ||
        current.cometeorAt !== nowMs - evidenceDeadlineMs ||
        Object.keys(current.cometTargets).some((id) => world.player.matches(id))
      ) {
        return undefined;
      }
      const meteor = hasMeteor(current);
      const side = meteorSide(current, current.cometeorAt);
      if (side === null) {
        return {
          alerts: [
            meteor
              ? callout("meteorMovement", { values: { movement: current.cometeor } })
              : callout("tabletMovement." + current.cometeor),
          ],
        };
      }
      return {
        alerts: [
          callout(meteor ? "meteorSideMovement" : "tabletSideMovement", {
            values: { direction: meteor ? side : otherSide(side), movement: current.cometeor },
          }),
        ],
      };
    },
  },
  {
    id: "tablet-meteor-status",
    eventKind: "GainsEffect",
    match: { effectId: "1102" },
    condition: isYou,
    updateState: ({ state, nowMs }) => ({
      ...state,
      tablet: { ...state.tablet, meteorApplication: nowMs },
    }),
  },
  resetMeteor,
  cometLaunch,
] satisfies EncounterTriggers<State>;
