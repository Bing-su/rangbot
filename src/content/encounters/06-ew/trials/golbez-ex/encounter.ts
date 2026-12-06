import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  onCast,
  responses,
  tankCleaveCue,
} from "$src/content/api";
import { tankOrBlueMage } from "$src/content/player-roles";

import { flamesOfEventide } from "./cues";
import { type State, boss, galeTriggers } from "./gale";

const followup = {
  stack: { opening: "backFrontStack", next: "frontStack" },
  spread: { opening: "backFrontSpread", next: "frontSpread" },
} as const;

export const encounter = defineEncounter({
  id: "ew-trial-golbez-ex",
  zoneId: "475",
  initialState: (): State => ({
    shadow: null,
    spheres: {},
    clones: [],
    galeSafeSpots: [],
    firstStack: null,
    secondStack: null,
    terrastormCount: 0,
    meteor: null,
    arcticSlots: [],
    arcticRound: 0,
    arcticSafe: [],
    descentTargets: [],
  }),
  triggers: [
    {
      id: "flames-of-eventide",
      on: { kind: "timelineCue", eventId: flamesOfEventide, suppressMs: 5000 },
      alert: tankCleaveCue(),
    },
    {
      id: "flames-of-eventide-swap",
      eventKind: "GainsEffect",
      match: { effectId: "DF5", count: "01" },
      condition: ({ event, world }) =>
        !world.player.matches(event.targetId) && tankOrBlueMage(world.player),
      suppressMs: 10000,
      alert: callout("global.tankSwap"),
    },
    ...galeTriggers,
    onCast("lingering-spark-bait", { abilityId: "8468", source: boss }, callout("baitCircles")),
    {
      id: "lingering-spark-move",
      eventKind: "StartsUsing",
      match: { abilityId: "846A", source: boss },
      suppressMs: 3000,
      response: responses.moveAway(),
    },
    onCast(
      "blade",
      { abilityId: "86DB", source: boss },
      callout("backThenFront", { durationMs: 4000 }),
    ),
    {
      id: "blade-followup",
      eventKind: "ActionEffect",
      match: { abilityId: "86DB", source: boss },
      suppressMs: 5000,
      alert: callout("front", { severity: "info" }),
    },
    {
      id: "phases-of-the-shadow",
      eventKind: "StartsUsing",
      match: { abilityId: "86E7", source: boss },
      postRun: ({ state }) => ({
        alerts: [
          callout(state.shadow === null ? "backThenFront" : followup[state.shadow].opening, {
            durationMs: 4000,
          }),
        ],
      }),
    },
    {
      id: "shadow-followup",
      eventKind: "ActionEffect",
      match: { abilityId: "86E7", source: boss },
      suppressMs: 5000,
      postRun: ({ state }) => ({
        state: { ...state, shadow: null },
        alerts: [
          callout(state.shadow === null ? "front" : followup[state.shadow].next, {
            severity: "info",
          }),
        ],
      }),
    },
    {
      id: "rising-ring",
      eventKind: "ActionEffect",
      match: { abilityId: "86ED", source: boss },
      suppressMs: 5000,
      alert: callout("spreadOut", { severity: "info" }),
    },
    onCast(
      "binding-cold",
      { abilityId: "84B3", source: boss },
      callout("global.bleedAoe", { severity: "info" }),
    ),
    onCast("void-meteor", { abilityId: "84AD", source: boss }, callout("tankBusters")),
    onCast("black-fang", { abilityId: "8471", source: boss }, responses.bigAoe()),
    {
      id: "abyssal-quasar",
      eventKind: "StartsUsing",
      match: { abilityId: "84AB", source: boss },
      suppressMs: 3000,
      alert: callout("partnerStack"),
    },
    onCast("eventide-triad", { abilityId: "8480", source: boss }, callout("rolePositions")),
    {
      id: "eventide-fall",
      eventKind: "StartsUsing",
      match: { abilityId: "8485", source: boss },
      suppressMs: 3000,
      alert: callout("global.healerGroups"),
    },
    {
      id: "azdajas-shadow",
      eventKind: "StartsUsing",
      match: { abilityId: ["8478", "8479"], source: boss },
      postRun: ({ state, event }) => {
        const isOut = event.abilityId === "8478";
        return {
          state: { ...state, shadow: isOut ? "stack" : "spread" },
          alerts: [callout(isOut ? "outLater" : "inLater", { severity: "info" })],
        };
      },
    },
    {
      id: "dragon-descent",
      eventKind: "headMarker",
      match: { markerId: ["01D9", "01DA"] },
      postRun: ({ state, event, world }) => {
        const id = world.actor(event.targetId).id;
        if (id === undefined || state.descentTargets.includes(id)) {
          return {};
        }
        const targets = [...state.descentTargets, id];
        const onYou = world.player.matches(id);
        const knockback = event.markerId === "01DA";
        const alerts = onYou
          ? [
              callout(knockback ? "knockbackOnYou" : "flareOnYou", {
                severity: knockback ? "alarm" : "alert",
              }),
            ]
          : [];
        if (targets.length === 3 && !targets.some((target) => world.player.matches(target))) {
          alerts.push(callout("getTower", { severity: "info" }));
        }
        return { state: { ...state, descentTargets: targets.length === 3 ? [] : targets }, alerts };
      },
    },
    {
      id: "dragon-descent-resolution",
      eventKind: "ActionEffect",
      match: { abilityId: "8498", source: "Shadow Dragon" },
      updateState: ({ state }) => ({ ...state, descentTargets: [] }),
    },
  ],
} satisfies EncounterDefinition<State>);
