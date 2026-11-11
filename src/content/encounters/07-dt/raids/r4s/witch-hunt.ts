import { type EncounterTriggers, callout, isYou } from "$src/content/api";

import { readR4sOptions } from "./settings";
import type { State } from "./state";

function witchStep(abilityId: string, bait: State["bait"], index: number, dn: boolean) {
  const firstIn = abilityId === "95E1";
  const inOut = firstIn === (index % 2 === 0) ? "in" : "out";
  if (bait === null) {
    return { inOut, bait: "unknown", role: "unknown" };
  }
  const near = (bait === "near") === (index % 2 === 0);
  if (!dn) {
    return { inOut, bait: near ? "near" : "far", role: near ? "near" : "far" };
  }
  let role = near ? "melee" : "ranged";
  if (index < 2) {
    role = near ? "tank" : "healer";
  }
  return { inOut, bait: role, role };
}

const reminders = [
  { delayMs: 7000, durationMs: 7000 },
  { delayMs: 14000, durationMs: 3200 },
  { delayMs: 17400, durationMs: 3200 },
  { delayMs: 20800, durationMs: 3200 },
].map(({ delayMs, durationMs }, index): EncounterTriggers<State>[number] => ({
  id: `witch-hunt-${index + 1}`,
  eventKind: "StartsUsing",
  match: { abilityId: ["95E0", "95E1"], source: "Wicked Thunder" },
  delayMs,
  postRun: ({ state, event, context }) => ({
    alerts: [
      callout("witchStep", {
        durationMs,
        values: witchStep(
          event.abilityId,
          state.sequenceBait,
          index,
          readR4sOptions(context.options).witchHunt === "DN",
        ),
      }),
    ],
  }),
}));

export const witchHunt = [
  {
    id: "bewitching-flight",
    eventKind: "StartsUsing",
    match: { abilityId: ["9671", "8DEF"], source: "Wicked Thunder" },
    alert: callout("avoidCleaves", { severity: "info" }),
  },
  {
    id: "burst-position",
    eventKind: "StartsUsingExtra",
    match: { id: "95EA" },
    suppressMs: 1000,
    updateState: ({ state, event }) => ({
      ...state,
      burstSafe: event.x > 110 || event.x < 90 ? "in" : "out",
    }),
  },
  {
    id: "electrifying-witch-hunt",
    eventKind: "StartsUsing",
    match: { abilityId: "95E5", source: "Wicked Thunder" },
    postRun: ({ state }) => ({
      state: { ...state, burstSafe: null },
      alerts: [
        callout(state.burstSafe === null ? "spreadAvoid" : "electrifying", {
          values: { inOut: state.burstSafe ?? "unknown" },
        }),
      ],
    }),
  },
  {
    id: "basic-bait-collect",
    eventKind: "GainsEffect",
    match: { effectId: "B9A", count: ["2F6", "2F7"] },
    condition: ({ state }) => !state.seenBasicWitchHunt,
    updateState: ({ state, event }) => ({ ...state, bait: event.count === "2F6" ? "near" : "far" }),
  },
  {
    id: "forked-lightning",
    eventKind: "GainsEffect",
    match: { effectId: "24B" },
    condition: isYou,
    updateState: ({ state }) => ({ ...state, forkedLightning: true }),
  },
  {
    id: "basic-witch-hunt",
    eventKind: "StartsUsing",
    match: { abilityId: "95DE", source: "Wicked Thunder" },
    delayMs: 200,
    postRun: ({ state }) => {
      const next = { ...state, seenBasicWitchHunt: true, burstSafe: null, bait: null };
      if (state.bait === null || state.burstSafe === null) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      const near = (state.bait === "near") !== state.forkedLightning;
      return {
        state: next,
        alerts: [
          callout("basicWitch", {
            values: { inOut: state.burstSafe, distance: near ? "near" : "far" },
          }),
        ],
      };
    },
  },
  {
    id: "alternating-bait-collect",
    eventKind: "GainsEffect",
    match: { effectId: "B9A", count: ["2F6", "2F7"] },
    condition: ({ state }) => state.seenBasicWitchHunt,
    suppressMs: 15000,
    updateState: ({ state, event }) => ({ ...state, bait: event.count === "2F6" ? "near" : "far" }),
  },
  {
    id: "witch-hunt-order",
    eventKind: "StartsUsing",
    match: { abilityId: ["95E0", "95E1"], source: "Wicked Thunder" },
    delayMs: 200,
    postRun: ({ state, event, context }) => {
      const dn = readR4sOptions(context.options).witchHunt === "DN";
      const values: Record<string, string> = {};
      for (let index = 0; index < 4; index += 1) {
        const step = witchStep(event.abilityId, state.bait, index, dn);
        values[`inOut${index + 1}`] = step.inOut;
        values[`bait${index + 1}`] = step.role;
      }
      return {
        state: { ...state, sequenceBait: state.bait },
        alerts: [callout("witchOrder", { severity: "info", durationMs: 24000, values })],
      };
    },
  },
  ...reminders,
] satisfies EncounterTriggers<State>;
