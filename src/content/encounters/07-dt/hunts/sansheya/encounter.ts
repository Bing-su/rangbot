import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

const boss = "Sansheya";

export const encounter = defineEncounter({
  id: "dt-hunt-sansheya",
  zoneId: "4A6",
  triggers: [
    {
      id: "veil-of-heat",
      eventKind: "StartsUsing",
      match: { abilityId: "9973", source: boss },
      alert: callout("global.getOut"),
    },
    {
      id: "halo-of-heat",
      eventKind: "StartsUsing",
      match: { abilityId: "9974", source: boss },
      alert: callout("global.getIn"),
    },
    {
      id: "fires-domain",
      eventKind: "StartsUsing",
      match: { abilityId: "9975", source: boss },
      alert: callout("avoidCleave", { severity: "info" }),
    },
    {
      id: "twinscorch-left",
      eventKind: "StartsUsing",
      match: { abilityId: "9AB1", source: boss },
      response: responses.rightThenLeft({ severity: "alert", durationMs: 6700 }),
    },
    {
      id: "twinscorch-right",
      eventKind: "StartsUsing",
      match: { abilityId: "9AB2", source: boss },
      response: responses.leftThenRight({ severity: "alert", durationMs: 6700 }),
    },
    {
      id: "captive-bolt",
      eventKind: "StartsUsing",
      match: { abilityId: "9980", source: boss },
      response: responses.stack(),
    },
    {
      id: "culling-blade",
      eventKind: "StartsUsing",
      match: { abilityId: "997F", source: boss },
      response: responses.aoe(),
    },
    {
      id: "pyre-of-rebirth",
      eventKind: "GainsEffect",
      match: { effectId: "102C", source: boss },
      condition: isYou,
      delayMs: ({ event }) => Math.max(0, event.durationMs - 3000),
      response: responses.stopMoving({ durationMs: 6000 }),
    },
    {
      id: "twinscorched-halo-left",
      eventKind: "StartsUsing",
      match: { abilityId: "9979", source: boss },
      alert: callout("haloLeft", { durationMs: 7300 }),
    },
    {
      id: "twinscorched-halo-right",
      eventKind: "StartsUsing",
      match: { abilityId: "997B", source: boss },
      alert: callout("haloRight", { durationMs: 7300 }),
    },
    {
      id: "twinscorched-veil-left",
      eventKind: "StartsUsing",
      match: { abilityId: "997A", source: boss },
      alert: callout("veilLeft", { durationMs: 7300 }),
    },
    {
      id: "twinscorched-veil-right",
      eventKind: "StartsUsing",
      match: { abilityId: "997C", source: boss },
      alert: callout("veilRight", { durationMs: 7300 }),
    },
  ],
} satisfies EncounterDefinition);
