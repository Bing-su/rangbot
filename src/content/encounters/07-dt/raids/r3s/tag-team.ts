import {
  type Direction8,
  type EncounterTrigger,
  type EncounterTriggers,
  type Point2,
  callout,
  direction8,
  headingBearingRadians,
  isYou,
  rotate8,
} from "$src/content/api";

import { type Clone, actorDirection, cloneSafeSpots } from "./geometry";

export type State = { tetherId: string | null; clones: readonly Clone[]; resolved: boolean };
export const emptyTagTeam = (): State => ({ tetherId: null, clones: [], resolved: false });

function resolveClones(state: State, mist?: Direction8) {
  const mine = state.clones.find((clone) => clone.id === state.tetherId);
  const other = state.clones.find((clone) => clone.id !== state.tetherId);
  const safe =
    mine === undefined || other === undefined ? undefined : cloneSafeSpots(mine, other, mist);
  if (state.resolved) {
    return {};
  }
  const [first, second] = safe?.first ?? [];
  if (safe === undefined || first === undefined) {
    return { diagnostic: "insufficientEvidence" as const };
  }
  return {
    state: { ...state, resolved: true },
    alerts: [
      callout(second === undefined ? "safeOne" : "safeTwo", {
        severity: "info",
        durationMs: mist === undefined ? 10700 : 12700,
        values: {
          first,
          ...(second === undefined ? {} : { second }),
          last: safe.last,
        },
      }),
    ],
  };
}

export const tagTeam = [
  {
    id: "tag-team-reset",
    eventKind: "StartsUsing",
    match: { abilityId: "93E7", source: "Brute Bomber" },
    updateState: emptyTagTeam,
  },
  {
    id: "tag-team-tether",
    eventKind: "Tether",
    match: { id: "0112" },
    condition: isYou,
    capture: ({ event, world }) => {
      const generation = world.actor(event.sourceId).generation;
      return generation === undefined ? {} : { generation };
    },
    updateState: ({ event, state, world }) => ({
      ...state,
      tetherId: world.actor(event.sourceId).id ?? null,
    }),
    guard: ({ event, world, capture }) =>
      world.actor(event.sourceId).generation === capture.generation,
    request: ({ event, world }) =>
      world.actorPosition(event.sourceId, { maxAgeMs: 1000 }).kind === "available"
        ? undefined
        : { actorIds: [event.sourceId], maxAgeMs: 1000, timeoutMs: 1000 },
    task: {
      key: () => "tether",
      cancelOn: {
        on: { eventKind: "StartsUsing", match: { abilityId: "93E7" } },
        matches: () => true,
      },
    },
    postRun: ({ event, world, query, capture }) => {
      if (world.actor(event.sourceId).generation !== capture.generation) {
        return { diagnostic: "insufficientEvidence" };
      }
      const sample = world.actorPosition(event.sourceId, { maxAgeMs: 1000 });
      let point: Point2 | undefined =
        sample.kind === "available" ? sample.observation.event : undefined;
      if (query?.kind === "positions") {
        point = query.positions.find((value) => world.actor(event.sourceId).matches(value.actorId));
      }
      const dir = actorDirection(point?.x, point?.y);
      if (dir === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      return { alerts: [callout("tethered", { severity: "info", values: { dir } })] };
    },
  } satisfies EncounterTrigger<State, { generation?: number }>,
  {
    id: "tag-team-clone",
    eventKind: "StartsUsing",
    match: { abilityId: ["9B2C", "9B2E", "9BD8", "9BDA"], source: "Brute Distortion" },
    postRun: ({ event, state, world }) => {
      const dir = actorDirection(event.x, event.y);
      const id = world.actor(event.sourceId).id;
      if (dir === undefined || id === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const clone = {
        id,
        cleave: rotate8(dir, event.abilityId === "9B2C" || event.abilityId === "9BD8" ? 6 : 2),
      };
      const clones = [...state.clones.filter((value) => value.id !== id), clone];
      const next = { ...state, clones };
      if (clones.length !== 2 || event.abilityId === "9BD8" || event.abilityId === "9BDA") {
        return { state: next };
      }
      return { state: next, ...resolveClones(next) };
    },
  },
  {
    id: "tag-team-mist",
    eventKind: "StartsUsingExtra",
    match: { id: "9BD7" },
    delayMs: 100,
    postRun: ({ event, state }) => {
      return resolveClones(state, direction8(headingBearingRadians(event.heading)));
    },
  },
] satisfies EncounterTriggers<State>;
