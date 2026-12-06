import {
  type EncounterTriggers,
  actionExecutionKey,
  callout,
  hasCoordinate,
  isYou,
} from "$src/content/api";
import {
  requestThrallPositions,
  safeThrallDirection,
} from "$src/content/encounters/06-ew/dungeons/mount-rokkon/thrall-position";

import type { ActionId } from "./actions";
import type { Settings } from "./settings";
import { collectStatus, stackSequence } from "./stacks";
import type { State } from "./state";

const boss = "Shishio";
const yuki = "Shishu Yuki";
const rairinMatch = { npcNameId: "12430" } as const;
const wailEffects = { effectId: ["DEB", "DEC"], source: boss } as const;
const center = { x: 0, y: -100 };
export function shishioRules(idFor: ActionId): EncounterTriggers<State, never, Settings> {
  const thrallSwipe = {
    abilityId: [idFor("840B"), idFor("840C")],
    source: "Devilish Thrall",
  } as const;
  const unnaturalWail = { abilityId: idFor("8417"), source: boss } as const;
  const wailingSpread = idFor("8418");
  const wailingStack = idFor("8419");
  return [
    {
      id: "barreling-smash",
      eventKind: "StartsUsing",
      match: { abilityId: idFor("8653"), source: "Shishu Raiko" },
      postRun: (context) => ({
        alerts: [
          isYou(context)
            ? callout("chargeOnYou", { severity: "alarm" })
            : callout("chargeOn", { values: { player: context.event.target || "???" } }),
        ],
      }),
    },
    {
      id: "yuki-auto",
      eventKind: "ActionEffect",
      match: { abilityId: "7A58", source: yuki },
      updateState: ({ state }) => ({ ...state, yukiAttacked: true }),
    },
    {
      id: "yuki-swipes",
      eventKind: "StartsUsing",
      match: { abilityId: [idFor("8685"), idFor("8686")], source: yuki },
      postRun: ({ state, event }) => {
        const right = event.abilityId === idFor("8685");
        const relative = right ? "global.goLeft" : "global.goRight";
        const cardinal = right ? "global.direction.E" : "global.direction.W";
        const key = state.yukiAttacked ? relative : cardinal;
        return { alerts: [callout(key)] };
      },
    },
    {
      id: "smokeater-count",
      eventKind: "ActionEffect",
      match: { abilityId: [idFor("83F9"), idFor("83FA")], source: boss },
      postRun: ({ state, event }) => {
        const action = actionExecutionKey(event);
        if (action === state.smokeaterAction) {
          return {};
        }
        const smokeaters =
          event.abilityId === idFor("83F9") ? 1 : Math.min(state.smokeaters + 1, 3);
        return {
          state: { ...state, smokeaters, smokeaterAction: action },
          alerts: [{ messageKey: "number", severity: "info", values: { num: smokeaters } }],
        };
      },
    },
    {
      id: "noble-pursuit",
      eventKind: "AddedCombatant",
      match: rairinMatch,
      postRun: ({ state, event }) => {
        if (
          !hasCoordinate(event.x) ||
          !hasCoordinate(event.y) ||
          state.rairin.some(({ id }) => id === event.id)
        ) {
          return {};
        }
        const rairin = [...state.rairin, { id: event.id, x: event.x, y: event.y }];
        const [, , third, fourth] = rairin;
        if (third === undefined || fourth === undefined || rairin.length !== 4) {
          return { state: { ...state, rairin } };
        }
        const isEast = third.x > 0;
        const isDiagonal = Math.abs(fourth.x) < 18;
        const west = isDiagonal ? "SW" : "NW";
        const east = isDiagonal ? "SE" : "NE";
        const direction = isEast ? west : east;
        return { state: { ...state, rairin }, alerts: [callout(`global.direction.${direction}`)] };
      },
    },
    {
      id: "wailing-round",
      eventKind: "StartsUsing",
      match: unnaturalWail,
      updateState: ({ state }) => ({
        ...state,
        wailing: {
          round: state.wailing.round + 1,
          effects: [],
          first: null,
          second: null,
          vortex: null,
        },
      }),
    },
    {
      id: "wailing-first-impact",
      eventKind: "ActionEffect",
      match: unnaturalWail,
      condition: ({ state }) => state.wailing.round === 0,
      updateState: ({ state }) => ({ ...state, wailing: { ...state.wailing, round: 1 } }),
    },
    {
      id: "wailing-status",
      eventKind: "GainsEffect",
      match: wailEffects,
      updateState: ({ state, event }) => ({
        ...state,
        wailing: { ...state.wailing, effects: collectStatus(state.wailing.effects, event) },
      }),
    },
    {
      id: "first-wailing",
      eventKind: "GainsEffect",
      match: wailEffects,
      condition: ({ state }) => state.wailing.round === 1,
      delayMs: 500,
      suppressMs: 1000,
      postRun: ({ state, world, context }) => {
        const groups = stackSequence(
          state.wailing.effects,
          "DEC",
          "DEB",
          world,
          context.options.stackOrder,
        );
        return groups === undefined
          ? {}
          : {
              state: {
                ...state,
                wailing: { ...state.wailing, first: groups.first, second: groups.second },
              },
              alerts: [
                callout("groupSequence", {
                  values: { first: groups.first, second: groups.second },
                }),
                groups.info,
              ],
            };
      },
    },
    {
      id: "vortex-of-the-thunder-eye",
      eventKind: "StartsUsing",
      match: { abilityId: [idFor("8413"), idFor("8415")], source: boss },
      postRun: ({ state, event, world, context }) => {
        const groups = stackSequence(
          state.wailing.effects,
          "DEC",
          "DEB",
          world,
          context.options.stackOrder,
        );
        if (groups === undefined) {
          return {};
        }
        const firstRange = event.abilityId === idFor("8415") ? "in" : "out";
        const secondRange = firstRange === "in" ? "out" : "in";
        return {
          state: {
            ...state,
            wailing: {
              ...state.wailing,
              first: groups.first,
              second: groups.second,
              vortex: {
                range: secondRange,
                firstImpactId: groups.first === "spread" ? wailingSpread : wailingStack,
              },
            },
          },
          alerts: [
            callout("vortexSequence", {
              durationMs: 7000,
              values: { firstRange, secondRange, first: groups.first, second: groups.second },
            }),
            groups.info,
          ],
        };
      },
    },
    {
      id: "thunder-eye-followup",
      eventKind: "ActionEffect",
      match: { abilityId: [wailingSpread, wailingStack], source: boss },
      postRun: ({ state, event }) => {
        const { second, vortex } = state.wailing;
        if (second === null || vortex === null) {
          return {};
        }
        return {
          state: {
            ...state,
            wailing: { ...state.wailing, first: null, second: null, vortex: null },
          },
          alerts:
            event.abilityId === vortex.firstImpactId
              ? [
                  callout("vortexFollowup", {
                    severity: "info",
                    values: { range: vortex.range, group: second },
                  }),
                ]
              : [],
        };
      },
    },
    {
      id: "thrall-collect",
      eventKind: "StartsUsing",
      match: thrallSwipe,
      updateState: ({ state, event, world }) => {
        const actor = world.actor(event.sourceId).reference;
        if (actor === null || state.thralls.some(({ id }) => id === actor.id)) {
          return state;
        }
        return { ...state, thralls: [...state.thralls, actor] };
      },
    },
    {
      id: "thrall-safe",
      eventKind: "StartsUsing",
      match: thrallSwipe,
      delayMs: 500,
      suppressMs: 1000,
      request: ({ state, world }) => requestThrallPositions(world, state.thralls),
      postRun: (context) => {
        const direction = safeThrallDirection(
          center,
          context.world,
          context.state.thralls,
          context.query,
        );
        const { state } = context;
        if (direction === undefined) {
          return { state: { ...state, thralls: [] }, diagnostic: "insufficientEvidence" };
        }
        const { first, second } = state.wailing;
        return {
          state: {
            ...state,
            thralls: [],
            wailing: { ...state.wailing, first: null, second: first === null ? null : second },
          },
          alerts: [
            callout("thrallPosition", {
              durationMs: 6000,
              values: { direction, group: first ?? second ?? "unknown" },
            }),
          ],
        };
      },
    },
    {
      id: "reisho",
      eventKind: "ActionEffect",
      match: { abilityId: idFor("840D") },
      suppressMs: 500,
      postRun: ({ state }) => {
        const num = state.reisho + 1;
        const alerts = [
          { messageKey: "number", durationMs: 1500, severity: "info" as const, values: { num } },
        ];
        return {
          state: { ...state, reisho: num },
          alerts:
            state.ghostTask === "tower" && num === 8
              ? [...alerts, callout("tower", { durationMs: 1500, severity: "alarm" })]
              : alerts,
        };
      },
    },
    {
      id: "haunting-thrall",
      eventKind: "headMarker",
      match: { markerId: "01D8" },
      postRun: ({ state, event, world }) => {
        if (state.ghosts.some(({ id }) => id === event.targetId) || state.ghosts.length >= 2) {
          return {};
        }
        const ghosts = [...state.ghosts, { id: event.targetId, name: event.target }];
        if (ghosts.length < 2) {
          return { state: { ...state, ghosts } };
        }
        const ghostTask = ghosts.some(({ id }) => world.player.matches(id)) ? "spread" : "tower";
        const partner =
          ghostTask === "spread"
            ? ghosts.find(({ id }) => !world.player.matches(id))?.name
            : world
                .partyRoster()
                ?.event.party.find(
                  ({ id, inParty }) =>
                    inParty &&
                    !world.player.matches(id) &&
                    !ghosts.some((ghost) => world.actor(id).matches(ghost.id)),
                )?.name;
        return {
          state: { ...state, ghosts, ghostTask },
          alerts: [callout(`ghost.${ghostTask}`, { values: { player: partner ?? "???" } })],
        };
      },
    },
  ];
}
