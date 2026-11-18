import {
  type EncounterTriggers,
  beforeCastEnds,
  beforeEffectExpires,
  callout,
  isYou,
} from "$src/content/api";
import { currentPhantomJob } from "$src/content/encounters/07-dt/eureka/phantom-job";

import type { State } from "./state";

export const guardianTriggers = [
  {
    id: "guardian-wraith-scream",
    eventKind: "StartsUsing",
    match: { abilityId: "A7CE", source: "Guardian Wraith" },
    alert: callout("global.getOut"),
  },
  {
    id: "guardian-golem-toxic-minerals",
    eventKind: "GainsEffect",
    match: { effectId: "115C" },
    condition: (context) => {
      const job = currentPhantomJob(context);
      return isYou(context) && (job === null || (job.effectId === "1110" && job.level >= 2));
    },
    delayMs: beforeEffectExpires(19500),
    suppressMs: 1000,
    alert: callout("oracleRecuperation", { severity: "info" }),
  },
  {
    id: "guardian-berserker-slice",
    eventKind: "StartsUsing",
    match: { abilityId: "A7CF", source: "Guardian Berserker" },
    alert: callout("global.awayFromFront"),
  },
  {
    id: "guardian-knight-line",
    eventKind: "StartsUsing",
    match: { abilityId: "A7D5", source: "Guardian Knight" },
    alert: callout("global.awayFromFront"),
  },
  {
    id: "guardian-weapon-smite",
    eventKind: "StartsUsing",
    match: { abilityId: "A707", source: "Guardian Weapon" },
    alert: callout("global.awayFromFront"),
  },
  {
    id: "guardian-knight-buster-knuckles",
    eventKind: "StartsUsing",
    match: { abilityId: "A7D4", source: "Guardian Knight" },
    alert: callout("outThenIn"),
  },
  {
    id: "guardian-knight-earthquake",
    eventKind: "StartsUsing",
    match: { abilityId: "A7D4", source: "Guardian Knight" },
    delayMs: beforeCastEnds(0),
    alert: callout("global.getIn"),
  },
  {
    id: "guardian-weapon-whirl",
    eventKind: "StartsUsing",
    match: { abilityId: "A708", source: "Guardian Weapon" },
    alert: callout("global.outOfMelee", { severity: "info" }),
  },
  {
    id: "master-lockward",
    eventKind: "AddedCombatant",
    match: { name: "Master Lockward" },
    alert: callout("masterLockwardSpawned", { severity: "info" }),
  },
  {
    id: "tower-manticore-hammer",
    eventKind: "StartsUsing",
    match: { source: "Tower Manticore", abilityId: ["A7BF", "A7C0"] },
    postRun: ({ event }) => ({
      alerts: [
        callout(event.abilityId === "A7BF" ? "global.rightThenLeft" : "global.leftThenRight", {
          severity: "info",
        }),
      ],
    }),
  },
  {
    id: "tower-manticore-hammer-follow-up",
    eventKind: "ActionEffect",
    match: { source: "Tower Manticore", abilityId: ["A7BF", "A7C0"] },
    suppressMs: 1000,
    postRun: ({ event }) => ({
      alerts: [callout(event.abilityId === "A7BF" ? "global.goLeft" : "global.goRight")],
    }),
  },
] satisfies EncounterTriggers<State>;
