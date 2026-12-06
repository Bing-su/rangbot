import {
  type EncounterTriggers,
  type RelativeDirection,
  type RuleContext,
  beforeEffectExpires,
  callout,
  isYou,
} from "$src/content/api";

import type { ActionId } from "./actions";
import { addStatus } from "./evidence";
import type { Lala, State, Status, Turns } from "./state";

const boss = "Lala";
const directions = ["front", "right", "back", "left"] as const;
const emptyTurns: Turns = { direction: null, count: null };
const unseenStatuses = new Map<string, RelativeDirection>([
  ["E8E", "front"],
  ["E8F", "back"],
  ["E90", "right"],
  ["E91", "left"],
]);
const radianceIds = [
  "lala/opening/radiance-1-20469",
  "lala/opening/radiance-2-20541",
  "lala/opening/radiance-1-22812",
  "lala/opening/radiance-2-22909",
] as const;

function saferSide(initial: RelativeDirection, turns: Turns, inverse: boolean) {
  if (turns.direction === null || turns.count === null) {
    return undefined;
  }
  const clockwise = turns.direction === "cw";
  const sign = clockwise === inverse ? -1 : 1;
  const index = (directions.indexOf(initial) + sign * turns.count + 8) % 4;
  return directions[index];
}

function planarSmallTwo(players: readonly Status[], world: RuleContext["world"]) {
  const partner = players.find(({ id }) => !world.player.matches(id));
  if (partner === undefined) {
    return [callout("planarSmallTwo", { durationMs: 7000 })];
  }
  return [
    callout("planarEitherTwo", {
      durationMs: 7000,
      severity: "alarm",
      values: { player: partner.name },
    }),
  ];
}

function planarOtherRoles(number: number, players: readonly Status[]) {
  const keyByNumber = new Map([
    [1, "planarOne"],
    [2, "planarBigTwo"],
    [3, "planarThree"],
  ]);
  const message = keyByNumber.get(number) ?? "planarThree";
  return [
    callout(message, { durationMs: 7000 }),
    {
      messageKey: "planarSmallTwoOn",
      severity: "info" as const,
      values: { players: players.map(({ name }) => name).join(", ") },
    },
  ];
}

function tacticNumber(count: string): number | undefined {
  const number = Number.parseInt(count, 16);
  return number >= 1 && number <= 4 ? number : undefined;
}

function planarWarnings(statuses: readonly Status[], world: RuleContext["world"]) {
  const stacks = statuses.filter(({ effectId }) => effectId === "E8B");
  const numbered = statuses.filter(({ effectId }) => effectId === "E8C");
  const mine = numbered.find(({ id }) => world.player.matches(id));
  const number = tacticNumber(mine?.count ?? "");
  if (number === undefined) {
    return [];
  }
  const generic = [callout("number", { durationMs: 7000, values: { number } })];
  const one = numbered.find(({ count }) => tacticNumber(count) === 1);
  if (numbered.length !== 4 || stacks.length !== 2 || one === undefined) {
    return generic;
  }
  const isStack = (player: Status) => stacks.some(({ id }) => id === player.id);
  const oneStack = isStack(one);
  const smallTwos = numbered.filter(
    (status) => tacticNumber(status.count) === 2 && isStack(status) !== oneStack,
  );
  if (smallTwos.length === 0) {
    return generic;
  }
  const small = smallTwos.some(({ id }) => world.player.matches(id));
  return small ? planarSmallTwo(smallTwos, world) : planarOtherRoles(number, smallTwos);
}

const radiance: EncounterTriggers<State> = [...directions, "unknown" as const].map((direction) => ({
  id: `radiance-${direction}`,
  on: { kind: "timelineCue", eventId: radianceIds, beforeMs: 4000 },
  condition: ({ state }) => (state.lala.unseen ?? "unknown") === direction,
  alert: callout(`radiance.${direction}`),
}));

export function lalaRules(idFor: ActionId): EncounterTriggers<State> {
  const blightSafe = new Map<string, RelativeDirection>([
    [idFor("888B"), "back"],
    [idFor("888C"), "front"],
    [idFor("888D"), "right"],
    [idFor("888E"), "left"],
  ]);
  return [
    ...radiance,
    {
      id: "boss-rotation",
      eventKind: "headMarker",
      match: { markerId: ["01E4", "01E5"], target: boss },
      updateState: ({ state, event }) => ({
        ...state,
        lala: {
          ...state.lala,
          boss: { ...state.lala.boss, direction: event.markerId === "01E4" ? "cw" : "ccw" },
        },
      }),
    },
    {
      id: "angular-addition",
      eventKind: "ActionEffect",
      match: { abilityId: [idFor("8889"), idFor("8D2E")], source: boss },
      updateState: ({ state, event }) => ({
        ...state,
        lala: {
          ...state.lala,
          boss: { ...state.lala.boss, count: event.abilityId === idFor("8889") ? 3 : 5 },
        },
      }),
    },
    {
      id: "arcane-blight",
      eventKind: "StartsUsing",
      match: {
        abilityId: [idFor("888B"), idFor("888C"), idFor("888D"), idFor("888E")],
        source: boss,
      },
      postRun: ({ state, event }) => {
        const initial = blightSafe.get(event.abilityId);
        const direction =
          initial === undefined ? undefined : saferSide(initial, state.lala.boss, false);
        return {
          state: { ...state, lala: { ...state.lala, boss: emptyTurns } },
          alerts: direction === undefined ? [] : [callout(`direction.${direction}`)],
        };
      },
    },
    {
      id: "analysis-direction",
      eventKind: "GainsEffect",
      match: { effectId: ["E8E", "E8F", "E90", "E91"] },
      condition: isYou,
      updateState: ({ state, event }) => ({
        ...state,
        lala: { ...state.lala, unseen: unseenStatuses.get(event.effectId) ?? null },
      }),
    },
    {
      id: "personal-angular-addition",
      eventKind: "GainsEffect",
      match: { effectId: ["E89", "ECE"] },
      condition: isYou,
      updateState: ({ state, event }) => ({
        ...state,
        lala: {
          ...state.lala,
          player: { ...state.lala.player, count: event.effectId === "E89" ? 3 : 5 },
        },
      }),
    },
    {
      id: "personal-rotation",
      eventKind: "headMarker",
      match: { markerId: ["01ED", "01EE"] },
      condition: isYou,
      updateState: ({ state, event }) => ({
        ...state,
        lala: {
          ...state.lala,
          player: { ...state.lala.player, direction: event.markerId === "01ED" ? "ccw" : "cw" },
        },
      }),
    },
    {
      id: "targeted-light",
      eventKind: "StartsUsing",
      match: { abilityId: idFor("8CDE"), source: boss },
      postRun: ({ state }) => {
        const { unseen, player } = state.lala;
        const direction = unseen === null ? undefined : saferSide(unseen, player, true);
        return {
          state: {
            ...state,
            lala: { ...state.lala, unseen: null, player: { ...player, count: null } },
          },
          alerts: direction === undefined ? [] : [callout(`faceLala.${direction}`)],
        };
      },
    },
    {
      id: "planar-tactics",
      eventKind: "GainsEffect",
      match: { effectId: ["E8B", "E8C"] },
      condition: ({ state, event }) =>
        !state.lala.planarResolved &&
        (event.effectId !== "E8C" || tacticNumber(event.count) !== undefined),
      postRun: ({ state, event, world }) => {
        const planar = addStatus(state.lala.planar, event);
        const planarResolved = planar.length === 6;
        const lala = { ...state.lala, planar, planarResolved };
        return {
          state: { ...state, lala },
          alerts: planarResolved ? planarWarnings(planar, world) : [],
        };
      },
    },
    {
      id: "forward-march",
      eventKind: "GainsEffect",
      match: { effectId: "E83" },
      condition: isYou,
      delayMs: beforeEffectExpires(8000),
      postRun: ({ state }) => {
        const direction = saferSide("front", state.lala.player, true);
        return {
          state: { ...state, lala: { ...state.lala, player: emptyTurns } },
          alerts:
            direction === undefined ? [] : [callout(`march.${direction}`, { durationMs: 4000 })],
        };
      },
    },
    {
      id: "spatial-tactics",
      eventKind: "GainsEffect",
      match: { effectId: "E8D" },
      condition: (context) => isYou(context) && !context.state.lala.spatialResolved,
      postRun: ({ state, event }) => {
        const number = tacticNumber(event.count);
        if (number === undefined) {
          return {};
        }
        const lala: Lala = { ...state.lala, spatialResolved: true };
        return { state: { ...state, lala }, alerts: [callout(`spatial.${number}`)] };
      },
    },
  ];
}
