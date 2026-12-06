import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

import { type State, emptyWings, wingTriggers } from "./wings";

const source = "Athena";
// Match the opening On the Soul sync before the same ability recurs at 84.3s.
const openingRaidwide = { atMs: 7000, latestMs: 27000 };
// The opening resolves at 104.6s and 130.8s. Glaukopis and the next Coil bracket them.
const openingSuperchains = { fromMs: 92500, midpointMs: 117700, untilMs: 144000 };
// The rotation entry allows this much delay between the projected and observed first impact.
const impactToleranceMs = 2500;

export const encounter = defineEncounter({
  id: "ew-raid-p12n",
  zoneId: "481",
  initialState: (): State => ({
    openingOriginMs: null,
    finalSuperchainCount: null,
    pendingSuperchainImpactMs: null,
    wings: emptyWings(),
  }),
  triggers: [
    onCast("on-the-soul", { abilityId: "82D9", source }, responses.aoe()),
    {
      id: "opening-raidwide-clock",
      eventKind: "StartsUsing",
      match: { abilityId: "82D9", source, phase: "fight/opening" },
      updateState: ({ nowMs, state, world }) => {
        const pull = world.combatStart();
        if (pull === undefined || nowMs - pull.elapsedMs > openingRaidwide.latestMs) {
          return state;
        }
        return { ...state, openingOriginMs: nowMs - openingRaidwide.atMs };
      },
    },
    ...wingTriggers,
    onCast("glaukopis", { abilityId: "82D5", source }, responses.tankCleave({ severity: "alert" })),
    {
      id: "superchain-theory",
      eventKind: "StartsUsing",
      match: { abilityId: "82BC", source },
      postRun: ({ event, nowMs, state, world }) => {
        const impactAtMs = nowMs + event.castTimeMs;
        const finalCount = state.finalSuperchainCount;
        if (finalCount !== null) {
          const key = finalCount % 2 === 0 ? "followDonutAvoidCleave" : "avoidSpheres";
          return {
            state: {
              ...state,
              finalSuperchainCount: finalCount + 1,
              pendingSuperchainImpactMs: impactAtMs,
            },
            alerts: [callout(key, { severity: "info" })],
          };
        }
        const originMs = state.openingOriginMs ?? world.combatStart()?.elapsedMs;
        if (originMs === undefined) {
          return { diagnostic: "insufficientEvidence" };
        }
        const impactMs = impactAtMs - originMs;
        const { fromMs, midpointMs, untilMs } = openingSuperchains;
        if (impactMs < fromMs || impactMs >= untilMs) {
          return { diagnostic: "insufficientEvidence" };
        }
        const second = impactMs >= midpointMs;
        const key = second ? "shortThenLongDonuts" : "followDonut";
        return {
          state: second
            ? { ...state, finalSuperchainCount: 0, pendingSuperchainImpactMs: impactAtMs }
            : state,
          alerts: [callout(key, { severity: "info" })],
        };
      },
    },
    {
      id: "superchain-theory-impact",
      eventKind: "ActionExecution",
      match: { abilityId: "82BC", source },
      updateState: ({ nowMs, state }) => {
        const count = state.finalSuperchainCount;
        if (count === null) {
          return state;
        }
        const predicted = state.pendingSuperchainImpactMs;
        const castObserved = predicted !== null && nowMs <= predicted + impactToleranceMs;
        return {
          ...state,
          finalSuperchainCount: castObserved ? count : count + 1,
          pendingSuperchainImpactMs: null,
        };
      },
    },
    {
      id: "final-phase",
      eventKind: "StartsUsing",
      match: { abilityId: ["82D1", "82D2"], source },
      updateState: ({ state }) => ({
        ...state,
        finalSuperchainCount: 0,
        pendingSuperchainImpactMs: null,
      }),
    },
    {
      id: "parthenos",
      eventKind: "StartsUsing",
      match: { abilityId: "82D8", source },
      alert: callout("global.sides"),
    },
    {
      id: "unnatural-enchainment",
      eventKind: "StartsUsing",
      match: { abilityId: "82BF", source },
      alert: callout("avoidChainedPlatforms"),
    },
    {
      id: "dialogos-spread",
      eventKind: "headMarker",
      match: { markerId: "008B" },
      condition: isYou,
      response: responses.spread(),
    },
    onCast("dialogos-stack", { abilityId: "82D6", source }, responses.stack()),
  ],
} satisfies EncounterDefinition<State>);
