import { type EncounterDefinition, callout, isYou, responses } from "$src/content/api";

import { actorDirection, towerSafeSpots } from "./geometry";
import { r3sSettings, readR3sOptions } from "./settings";
import { type State, emptyTagTeam, tagTeam } from "./tag-team";

export const encounter = {
  id: "dt-raid-r3s",
  zoneId: "4CE",
  settings: r3sSettings,
  initialState: emptyTagTeam,
  triggers: [
    ...tagTeam,
    {
      id: "knuckle-sandwich",
      eventKind: "StartsUsing",
      match: { abilityId: "9423", source: "Brute Bomber" },
      response: responses.sharedTankBuster(),
    },
    {
      id: "brutal-impact",
      eventKind: "StartsUsing",
      match: { abilityId: "9425", source: "Brute Bomber" },
      response: responses.aoe(),
    },
    {
      id: "lariat-out-spread",
      eventKind: "StartsUsing",
      match: { abilityId: "93D8", source: "Brute Bomber" },
      alert: callout("outSpread", { severity: "info" }),
    },
    {
      id: "lariat-in-spread",
      eventKind: "StartsUsing",
      match: { abilityId: "93D9", source: "Brute Bomber" },
      alert: callout("inSpread", { severity: "info" }),
    },
    {
      id: "dive-away-spread",
      eventKind: "StartsUsing",
      match: { abilityId: "93DE", source: "Brute Bomber" },
      alert: callout("awaySpread", { severity: "info" }),
    },
    {
      id: "dive-knockback-spread",
      eventKind: "StartsUsing",
      match: { abilityId: "93DF", source: "Brute Bomber" },
      alert: callout("knockbackSpread", { severity: "info" }),
    },
    {
      id: "lariat-out-partners",
      eventKind: "StartsUsing",
      match: { abilityId: "93DA", source: "Brute Bomber" },
      alert: callout("outPartners", { severity: "info" }),
    },
    {
      id: "lariat-in-partners",
      eventKind: "StartsUsing",
      match: { abilityId: "93DB", source: "Brute Bomber" },
      alert: callout("inPartners", { severity: "info" }),
    },
    {
      id: "dive-away-partners",
      eventKind: "StartsUsing",
      match: { abilityId: "93E0", source: "Brute Bomber" },
      alert: callout("awayPartners", { severity: "info" }),
    },
    {
      id: "dive-knockback-partners",
      eventKind: "StartsUsing",
      match: { abilityId: "93E1", source: "Brute Bomber" },
      alert: callout("knockbackPartners", { severity: "info" }),
    },
    {
      id: "barbarous-barrage-knockback",
      eventKind: "StartsUsing",
      match: { abilityId: "93FB", source: "Brute Bomber" },
      condition: ({ context }) =>
        readR3sOptions(context.options).barbarousBarrageKnockback !== "none",
      delayMs: ({ context }) => {
        const option = readR3sOptions(context.options).barbarousBarrageKnockback;
        if (option === "first") {
          return 9000;
        }
        return option === "two" ? 12000 : 15000;
      },
      alert: callout("global.knockback", { severity: "info" }),
    },
    {
      id: "murderous-mist",
      eventKind: "StartsUsing",
      match: { abilityId: "93FE", source: "Brute Bomber" },
      alert: callout("global.getBehind", { severity: "info" }),
    },
    {
      id: "fuses",
      eventKind: "GainsEffect",
      match: { effectId: ["FB8", "FB9"] },
      condition: isYou,
      postRun: ({ event }) => ({
        alerts: [
          callout(event.effectId === "FB8" ? "shortFuse" : "longFuse", { severity: "info" }),
        ],
      }),
    },
    {
      id: "fusefield",
      eventKind: "GainsEffect",
      match: { effectId: "FB4" },
      condition: isYou,
      postRun: ({ event }) => ({
        alerts: [callout(event.durationMs < 30000 ? "shortFuse" : "longFuse")],
      }),
    },
    {
      id: "special-spread",
      eventKind: "StartsUsing",
      match: { abilityId: "9752", source: "Brute Bomber" },
      alert: callout("specialSpread", { severity: "info" }),
    },
    {
      id: "special-partners",
      eventKind: "StartsUsing",
      match: { abilityId: "940A", source: "Brute Bomber" },
      alert: callout("specialPartners", { severity: "info" }),
    },
    {
      id: "special-spread-reminder",
      eventKind: "StartsUsing",
      match: { abilityId: "9752", source: "Brute Bomber" },
      delayMs: 20000,
      alert: callout("global.spread", { durationMs: 7000 }),
    },
    {
      id: "special-partners-reminder",
      eventKind: "StartsUsing",
      match: { abilityId: "940A", source: "Brute Bomber" },
      delayMs: 20000,
      alert: callout("global.stackWithPartner", { durationMs: 7000 }),
    },
    {
      id: "towers-lariat",
      eventKind: "StartsUsing",
      match: { abilityId: ["9AE8", "9AE9", "9AEA", "9AEB"], source: "Brute Bomber" },
      postRun: ({ event }) => {
        const dir = actorDirection(event.x, event.y);
        const safe = dir === undefined ? undefined : towerSafeSpots(dir, event.abilityId);
        if (safe === undefined) {
          return { diagnostic: "insufficientEvidence" };
        }
        return {
          alerts: [
            callout(safe.move ? "comboGo" : "comboStay", {
              severity: "info",
              durationMs: 11000,
              values: {
                firstDir1: safe.firstDir1,
                firstDir2: safe.firstDir2,
                secondDir: safe.secondDir,
              },
            }),
          ],
        };
      },
    },
  ],
} satisfies EncounterDefinition<State>;
