import { callout, defineEncounter, isYou, responses } from "$src/content/api";

import { addTriggers } from "./adds";
import { gazeTriggers } from "./gaze";
import { positionTriggers } from "./positions";
import { type Definition, settings } from "./settings";
import type { State } from "./state";

const boss = "Enuo";
const info = { severity: "info" } as const;

const encounter = defineEncounter({
  id: "dt-trial-enuo-ex",
  zoneId: "552",
  settings,
  initialState: (): State => ({
    rotation: "clockwise",
    gazeCone: null,
    darkOrbs: [],
    stack: "unknown",
    portals: [],
    passages: [],
    flareTargets: [],
    towers: [],
    cones: [],
  }),
  triggers: [
    {
      id: "raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["C381", "C334"], source: boss },
      response: responses.aoe(),
    },
    {
      id: "lightless-world",
      eventKind: "StartsUsing",
      match: { abilityId: "C36D", source: boss },
      response: responses.bigAoe(),
    },
    {
      id: "meltdown",
      eventKind: "StartsUsing",
      match: { abilityId: "C378", source: boss },
      alert: callout("meltdown", info),
    },
    {
      id: "chains-of-condemnation",
      eventKind: "ActionEffect",
      match: { abilityId: "C378", source: boss },
      suppressMs: 5000,
      alert: callout("stopThenSpread", { durationMs: 5000, countdownMs: 2000 }),
    },
    {
      id: "airy-emptiness",
      eventKind: "StartsUsing",
      match: { abilityId: "C370", source: boss },
      alert: callout("global.stackWithPartner", info),
    },
    {
      id: "healer-groups",
      eventKind: "StartsUsing",
      match: { abilityId: ["C371", "C37D"], source: boss },
      alert: callout("global.healerGroups", info),
    },
    {
      id: "deep-freeze",
      eventKind: "StartsUsing",
      match: { abilityId: "C37C", source: boss },
      delayMs: 100,
      task: { key: () => "flares", policy: "once" },
      updateState: ({ state, event }) =>
        state.flareTargets.includes(event.targetId)
          ? state
          : { ...state, flareTargets: [...state.flareTargets, event.targetId] },
      postRun: ({ state, world }) => {
        const next = { ...state, flareTargets: [] };
        if (state.flareTargets.length < 2) {
          return { state: next, diagnostic: "insufficientEvidence" };
        }
        const personal = state.flareTargets.some((id) => world.player.matches(id));
        const key = personal ? "tankFlareKeepMoving" : "awayFromFlaresKeepMoving";
        return { state: next, alerts: [callout(key, { ...info, durationMs: 6000 })] };
      },
    },
    {
      id: "dimension-zero",
      eventKind: "StartsUsing",
      match: { abilityId: "C37F", source: boss },
      alert: callout("global.stackMarker"),
    },
    {
      id: "endless-chase",
      eventKind: "Tether",
      match: { id: ["0194", "0195"] },
      condition: isYou,
      suppressMs: 8000,
      alert: callout("chasingPuddle", { ...info, durationMs: 13800, countdownMs: 13800 }),
    },
    ...positionTriggers,
    ...gazeTriggers,
    ...addTriggers,
  ],
} satisfies Definition);

export { encounter };
