import {
  type EncounterDefinition,
  type EncounterTriggers,
  beforeEffectExpires,
  callout,
  defineEncounter,
  responses,
} from "$src/content/api";

import { canvas } from "./canvas";
import { river } from "./river";
import type { State } from "./state";

const boss = "Sugar Riot";
export const encounter = defineEncounter({
  id: "dt-raid-r6s",
  zoneId: "4EB",
  initialState: () => ({
    tint: null,
    style: null,
    tethers: {},
    drawingPlacements: {},
    cloud: null,
    firstTowersGone: false,
    towers: [],
  }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "mousse-mural",
      eventKind: "StartsUsing",
      match: { abilityId: "A6BC", source: boss },
      response: responses.aoe(),
    },
    {
      id: "ready-ore-not",
      eventKind: "StartsUsing",
      match: { abilityId: "A6AA", source: boss },
      response: responses.bigAoe(),
    },
    {
      id: "sticky-mousse",
      eventKind: "StartsUsing",
      match: { abilityId: "A695", source: boss },
      alert: callout("sticky"),
    },
    {
      id: "single-style",
      eventKind: "StartsUsing",
      match: { abilityId: "9A3D", source: boss },
      alert: callout("arrows", { severity: "info" }),
    },
    {
      id: "twister",
      eventKind: "StartsUsing",
      match: { abilityId: "A69D", source: boss },
      suppressMs: 1000,
      alert: callout("moveAway", { severity: "info" }),
    },
    {
      id: "color-tint",
      eventKind: "GainsEffect",
      match: { effectId: ["1163", "1164"] },
      condition: ({ event, world }) => world.player.matches(event.targetId),
      updateState: ({ event, state }) => ({
        ...state,
        tint: event.effectId === "1163" ? "warm" : "cool",
      }),
    },
    {
      id: "color-riot",
      eventKind: "StartsUsing",
      match: { abilityId: ["A691", "A692"], source: boss },
      postRun: ({ event, state, world }) => {
        const role = world.player.role();
        if (role === undefined) {
          return { diagnostic: "insufficientEvidence" };
        }
        if (role !== "tank") {
          return { alerts: [callout("avoidCleave")] };
        }
        if (state.tint === null) {
          return { alerts: [callout("global.tankCleaveOnYou")] };
        }
        const color = state.tint === "warm" ? "blue" : "red";
        const inside = event.abilityId === (color === "blue" ? "A691" : "A692");
        return { alerts: [callout(`${color}.${inside ? "in" : "out"}`)] };
      },
    },
    ...(
      [
        ["healers", "global.healerGroups", "A68B", "storedHealers"],
        ["partners", "global.stackWithPartner", "A68D", "storedPartners"],
      ] as const
    ).flatMap(([id, key, abilityId, stored]): EncounterTriggers<State> => [
      {
        id: `color-clash-${id}`,
        eventKind: "StartsUsing",
        match: { abilityId, source: boss },
        alert: callout(stored, { severity: "info" }),
      },
      {
        id: `color-clash-${id}-followup`,
        eventKind: "StartsUsing",
        match: { abilityId, source: boss },
        delayMs: 18000,
        alert: callout(key),
      },
    ]),
    {
      id: "heating-up-early",
      eventKind: "GainsEffect",
      match: { effectId: "1166" },
      condition: ({ event, world }) => {
        const job = world.player.job();
        return (
          world.player.matches(event.targetId) &&
          (job.kind !== "available" || job.definition?.combatRole !== "healer")
        );
      },
      alert: callout("defamationLater", { severity: "info" }),
    },
    {
      id: "heating-up",
      eventKind: "GainsEffect",
      match: { effectId: "1166" },
      condition: ({ event, world }) => world.player.matches(event.targetId),
      delayMs: beforeEffectExpires(5000),
      alert: callout("defamation", { countdownMs: 5000 }),
    },
    {
      id: "pudding-graf",
      eventKind: "Tether",
      match: { id: ["013F", "0140"] },
      condition: ({ event, world }) => world.player.matches(event.sourceId),
      postRun: ({ event }) => ({
        alerts: [callout(event.id === "013F" ? "wingedBomb" : "bomb", { severity: "info" })],
      }),
    },
    {
      id: "jabberwock",
      eventKind: "headMarker",
      match: { markerId: "0017" },
      condition: ({ event, world }) => world.player.matches(event.targetId),
      alert: callout("jabberwock"),
    },
    {
      id: "elemental-arrows",
      eventKind: "StartsUsing",
      match: { abilityId: ["A687", "A689"], source: boss },
      suppressMs: 1000,
      postRun: ({ event }) => ({
        alerts: [callout(event.abilityId === "A687" ? "fire" : "thunder")],
      }),
    },
    {
      id: "lightning-storm",
      eventKind: "headMarker",
      match: { markerId: "025A" },
      condition: ({ event, world }) => world.player.matches(event.targetId),
      response: responses.spread({ severity: "alert" }),
    },
    {
      id: "pudding-party",
      eventKind: "headMarker",
      match: { markerId: "0131" },
      postRun: ({ event, world }) => ({
        alerts: [
          world.player.matches(event.targetId)
            ? callout("stackSelf", { severity: "info" })
            : callout("stackOther", { severity: "info", values: { target: event.target } }),
        ],
      }),
    },
    ...canvas,
    ...river,
  ],
} satisfies EncounterDefinition<State>);
