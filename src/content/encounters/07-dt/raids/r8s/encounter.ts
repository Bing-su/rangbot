import {
  type EncounterDefinition,
  type EncounterTrigger,
  type EncounterTriggers,
  beforeCastEnds,
  callout,
  defineEncounter,
  responses,
} from "$src/content/api";

import { opening } from "./opening";
import { platforms } from "./platforms";
import { type State, initialState } from "./state";
import { wolves } from "./wolves";

const boss = "Howling Blade";
const info = { severity: "info" } as const;
const advanceWarnings = [
  ["platform", ["quake-iii-6623", "quake-iii-7184", "quake-iii-8387"], 7000, "platform"],
  [
    "ultraviolent",
    [
      "ultraviolent-ray-1-6743",
      "ultraviolent-ray-2-7074",
      "ultraviolent-ray-3-8527",
      "ultraviolent-ray-4-9246",
    ],
    8000,
    "uvPositions",
  ],
] as const;
const bossWarnings = [
  ["windfang-intercard", "A39D", "inIntercards"],
  ["windfang-cardinal", "A39E", "inCardinals"],
  ["stonefang-intercard", "A3A1", "outIntercards"],
  ["stonefang-cardinal", "A3A2", "outCardinals"],
  ["mooncleaver", "A465", "changePlatform"],
] as const;

export const encounter = defineEncounter({
  id: "dt-raid-r8s",
  zoneId: "4EF",
  initialState,
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    ...opening,
    ...wolves,
    ...platforms,
    ...advanceWarnings.flatMap(([name, events, beforeMs, key]) =>
      events.map((eventId): EncounterTriggers<State>[number] => ({
        id: `cue-${name}-${eventId}`,
        on: { kind: "timelineCue", eventId: `fight/platforms/${eventId}`, beforeMs },
        alert: callout(key, info),
      })),
    ),
    {
      id: "cue-mooncleaver",
      on: { kind: "timelineCue", eventId: "fight/platforms/mooncleaver-7266", beforeMs: 7000 },
      alert: callout("baitMooncleaver", info),
    },
    {
      id: "cue-howling-eight",
      on: { kind: "timelineCue", eventId: "fight/platforms/ultraviolent-ray-4-9246" },
      alert: callout("eightPosition", info),
    },
    ...bossWarnings.map(([id, abilityId, key]): EncounterTriggers<State>[number] => ({
      id,
      eventKind: "StartsUsing",
      match: { abilityId, source: boss },
      alert: callout(key, info),
    })),
    {
      id: "phase-two",
      eventKind: "ActionEffect",
      match: { abilityId: "A82D", source: boss },
      updateState: ({ state }) => ({
        ...state,
        phase: "two",
        platforms: state.platforms ?? 5,
        purgeTarget: null,
      }),
    },
    {
      id: "circuit-end",
      eventKind: "ActionEffect",
      match: { abilityId: "A45A", source: boss },
      condition: ({ state }) => state.phase === "champion",
      // Quake III follows Circuit's last Barrage, which shares the UV beam signal.
      updateState: ({ state }) => ({ ...state, phase: "two", beams: [], barrage: [], uv: false }),
    },
    {
      id: "heavy-raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["A3DA", "A3B2"], source: boss },
      response: responses.bigAoe(),
    },
    {
      id: "ravenous-saber",
      eventKind: "StartsUsing",
      match: { abilityId: "A749", source: boss },
      response: responses.bigAoe({ durationMs: 7000 }),
    },
    {
      id: "titanic-pursuit",
      eventKind: "StartsUsing",
      match: { abilityId: "A3C7", source: boss },
      response: responses.aoe(),
    },
    {
      id: "aero",
      eventKind: "StartsUsing",
      match: { abilityId: "A3B7", source: boss },
      suppressMs: 16000,
      response: responses.knockback(),
    },
    {
      id: "tracking-tremors",
      eventKind: "StartsUsing",
      match: { abilityId: "A3B9", source: boss },
      alert: callout("stackEight", { ...info, durationMs: 9000 }),
    },
    {
      id: "great-divide",
      eventKind: "headMarker",
      match: { markerId: "0256" },
      response: responses.sharedTankBuster(),
    },
    {
      id: "howling-havoc",
      eventKind: "StartsUsing",
      match: { abilityId: "A3DD", source: "Wolf of Stone" },
      delayMs: beforeCastEnds(2000),
      response: responses.aoe(),
    },
    {
      id: "shadowchase-rotate",
      eventKind: "StartsUsing",
      match: { abilityId: "A3BD", source: boss },
      delayMs: ({ event }) => event.castTimeMs,
      suppressMs: 1000,
      alert: callout("rotate", info),
    },
    {
      id: "weal-of-stone",
      eventKind: "StartsUsing",
      match: { abilityId: "A78E", source: "Wolf of Stone" },
      suppressMs: 1000,
      alert: callout("lines"),
    },
    {
      id: "quake",
      eventKind: "StartsUsing",
      match: { abilityId: "A45A", source: boss },
      alert: callout("global.healerGroups"),
    },
    {
      id: "twinbite",
      eventKind: "StartsUsing",
      match: { abilityId: "A4CD", source: boss },
      response: responses.tankBuster(),
    },
    {
      id: "elemental-purge",
      eventKind: "headMarker",
      match: { markerId: "0017" },
      condition: ({ state }) => state.phase === "two",
      postRun: ({ event, state }) => {
        if (state.purgeTarget === null) {
          return { state: { ...state, purgeTarget: event.target } };
        }
        return {
          state: { ...state, purgeTarget: null },
          alerts: [
            callout("purge", {
              ...info,
              values: { first: state.purgeTarget, second: event.target },
            }),
          ],
        };
      },
    },
    {
      id: "lone-wolf",
      eventKind: "Tether",
      match: { id: ["013E", "013D"] },
      condition: ({ event, world }) =>
        world.player.matches(event.targetId) || world.player.matches(event.sourceId),
      postRun: ({ event }) => ({
        alerts: [callout(event.id === "013E" ? "farTether" : "closeTether", info)],
      }),
    },
    {
      id: "howling-eight",
      eventKind: "StartsUsing",
      match: { abilityId: ["AA02", "A494"], source: boss },
      condition: ({ state }) => state.platforms !== 0,
      updateState: ({ state, event }) => ({
        ...state,
        platforms: event.abilityId === "AA02" ? (state.platforms ?? 5) : state.platforms,
      }),
      alert: callout("stackEight", { ...info, durationMs: 15000 }),
    },
    {
      id: "platform-count",
      eventKind: "StartsUsing",
      match: { abilityId: ["AA0A", "A49C"], source: boss },
      updateState: ({ state, event, world }) => {
        if (event.abilityId === "AA0A") {
          return { ...state, platforms: Math.min(state.platforms ?? 4, 4) };
        }
        const remaining = state.platforms ?? (world.combatStart() === undefined ? null : 5);
        return { ...state, platforms: remaining === null ? null : Math.max(0, remaining - 1) };
      },
    },
    {
      id: "enrage-platform-change",
      eventKind: "StartsUsing",
      match: { abilityId: ["AA0A", "A49C"], source: boss },
      condition: ({ state }) => state.platforms !== 0,
      capture: ({ state }) => ({ remaining: state.platforms }),
      delayMs: ({ event }) => event.castTimeMs,
      postRun: ({ capture }) => {
        if (capture.remaining === null) {
          return { alerts: [callout("unknownPlatform", info)] };
        }
        return {
          alerts: [
            capture.remaining === 1
              ? callout("finalPlatform", info)
              : callout("numberedPlatform", {
                  ...info,
                  values: { number: 5 - capture.remaining },
                }),
          ],
        };
      },
    } satisfies EncounterTrigger<State, { remaining: number | null }>,
  ],
} satisfies EncounterDefinition<State>);
