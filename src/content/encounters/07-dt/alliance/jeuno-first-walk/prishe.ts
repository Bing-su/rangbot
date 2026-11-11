import type { EncounterTriggers } from "$src/content/authoring";
import { callout, isYou, responses } from "$src/content/global/responses";

import type { State } from "./state";

export const prisheTriggers = [
  {
    id: "prishe-banishga",
    eventKind: "StartsUsing",
    match: { source: "Prishe Of The Distant Chains", abilityId: "9FE7" },
    response: responses.aoe({ durationMs: 3000 }),
  },
  {
    id: "prishe-knuckle-sandwich",
    eventKind: "StartsUsing",
    match: { source: "Prishe Of The Distant Chains", abilityId: ["9FE8", "9FE9", "9FEA"] },
    // Wait for the charge cue before announcing its size.
    delayMs: ({ event }) => (event.abilityId === "9FE8" ? 4000 : 6000),
    postRun: ({ event }) => {
      const messageKey = {
        "9FE8": "prishe-knuckle-sandwich.smallCircle",
        "9FE9": "prishe-knuckle-sandwich.midCircle",
        "9FEA": "prishe-knuckle-sandwich.bigCircle",
      }[event.abilityId];
      if (messageKey === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      return {
        alerts: [
          callout(messageKey, {
            severity: "info",
            durationMs: event.abilityId === "9FE8" ? 7700 : 5700,
          }),
        ],
      };
    },
  },
  {
    id: "prishe-nullifying-dropkick",
    eventKind: "headMarker",
    match: { markerId: "023A" },
    response: responses.sharedTankBuster({ durationMs: 3000 }),
  },
  {
    id: "prishe-banish-storm",
    eventKind: "ActionEffect",
    match: { source: "Prishe Of The Distant Chains", abilityId: "9FF2" },
    alert: callout("prishe-banish-storm.avoidCircles", { severity: "alert", durationMs: 3000 }),
  },
  {
    id: "prishe-holy",
    eventKind: "headMarker",
    match: { markerId: "00D7" },
    condition: isYou,
    response: responses.spread({ durationMs: 3000 }),
  },
  {
    id: "prishe-auroral-uppercut",
    eventKind: "StartsUsing",
    match: { source: "Prishe Of The Distant Chains", abilityId: ["9FF6", "9FF7", "9FF8"] },
    delayMs: ({ event }) => (event.abilityId === "9FF6" ? 4000 : 6000),
    postRun: ({ event }) => {
      const messageKey = {
        "9FF6": "prishe-auroral-uppercut.shortKnockback",
        "9FF7": "prishe-auroral-uppercut.midKnockback",
        "9FF8": "prishe-auroral-uppercut.bigKnockback",
      }[event.abilityId];
      if (messageKey === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      return {
        alerts: [
          callout(messageKey, {
            severity: "info",
            durationMs: event.abilityId === "9FF6" ? 7700 : 5700,
          }),
        ],
      };
    },
  },
  {
    id: "prishe-banishga-iv",
    eventKind: "StartsUsing",
    match: { source: "Prishe Of The Distant Chains", abilityId: "9FFA" },
    response: responses.aoe({ durationMs: 3000 }),
  },
  {
    id: "prishe-banishga-iv-orbs",
    eventKind: "ActionEffect",
    match: { source: "Prishe Of The Distant Chains", abilityId: "9FFA" },
    suppressMs: 1000,
    alert: callout("prishe-banishga-iv-orbs.avoidOrbs", { severity: "alert", durationMs: 6000 }),
  },
  {
    id: "prishe-asuran-fists",
    eventKind: "StartsUsing",
    match: { source: "Prishe Of The Distant Chains", abilityId: "9FFC" },
    alert: callout("common.stackMarker", { severity: "alert", durationMs: 6000 }),
  },
  {
    id: "aquarius-hundred-fists",
    eventKind: "StartsUsing",
    match: { source: "Aquarius", abilityId: "9EC8" },
    condition: ({ world }) => world.player.hasCapability("silence"),
    alert: callout("common.interruptTarget", { severity: "alert", durationMs: 3000 }),
    resolve: ({ event }) => ({ name: event.source }),
  },
] satisfies EncounterTriggers<State>;
