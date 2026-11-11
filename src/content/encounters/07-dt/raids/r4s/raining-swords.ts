import { type EncounterTriggers, callout, produce } from "$src/content/api";
import type { Immutable } from "immer";

import type { State } from "./state";

// Each triplet points to the preceding triplet; the initial 0117 triplet points to the boss.
// Validate targets before counting pairs so a missing tether cannot shift later waves forward.
type SwordTethers = Immutable<State["swords"]["tethers"]>;
function connectedTriplets(tethers: SwordTethers, bossId: string): boolean {
  for (let offset = 0; offset < tethers.length; offset += 3) {
    const group = tethers.slice(offset, offset + 3);
    const targets =
      offset === 0 ? [bossId] : tethers.slice(offset - 3, offset).map((tether) => tether.sourceId);
    if (
      group.some(
        (tether) =>
          tether.id !== (offset === 0 ? "0117" : "0118") || !targets.includes(tether.targetId),
      ) ||
      new Set(group.map((tether) => tether.sourceId)).size !== 3 ||
      (offset > 0 && new Set(group.map((tether) => tether.targetId)).size !== 3)
    ) {
      return false;
    }
  }
  return true;
}
function safePair(tethers: SwordTethers, firstId: number) {
  // Source numbering assumes consecutive actor IDs: left, then right, each south to north.
  const indices = tethers.map((tether) => Number.parseInt(tether.sourceId, 16) - firstId);
  if (new Set(indices).size !== 6 || indices.some((index) => index < 0 || index > 7)) {
    return undefined;
  }
  const first = indices.slice(0, 3);
  const second = indices.slice(3);
  const leftFirst = first.every((index) => index < 4) && second.every((index) => index >= 4);
  const rightFirst = first.every((index) => index >= 4) && second.every((index) => index < 4);
  if (!leftFirst && !rightFirst) {
    return undefined;
  }
  const left = [0, 1, 2, 3].find((index) => !indices.includes(index));
  const right = [4, 5, 6, 7].find((index) => !indices.includes(index));
  if (left === undefined || right === undefined) {
    return undefined;
  }
  return { left: 4 - left, right: 8 - right };
}
function safeSpots(swords: Immutable<State["swords"]>, count: 6 | 18): number[] | undefined {
  if (swords.firstId === null || swords.side === null || swords.tethers.length < count) {
    return undefined;
  }
  const tethers = swords.tethers.slice(0, count);
  if (!connectedTriplets(tethers, swords.bossId)) {
    return undefined;
  }
  const routes: Record<"left" | "right", number[]> = { left: [], right: [] };
  for (let offset = 0; offset < count; offset += 6) {
    const pair = safePair(tethers.slice(offset, offset + 6), swords.firstId);
    if (
      pair === undefined ||
      routes.left.includes(pair.left) ||
      routes.right.includes(pair.right)
    ) {
      return undefined;
    }
    routes.left.push(pair.left);
    routes.right.push(pair.right);
  }
  const spots = routes[swords.side];
  if (count === 18) {
    const last = [1, 2, 3, 4].find((spot) => !spots.includes(spot));
    if (last === undefined) {
      return undefined;
    }
    spots.push(last);
  }
  return spots;
}
function announce(state: Immutable<State>, nowMs: number) {
  const swords = state.swords;
  const route = swords.routeAtMs !== null;
  const atMs = route ? swords.routeAtMs : swords.startAtMs;
  if (atMs === null || swords.announced || (!route && swords.startAnnounced)) {
    return {};
  }
  const spots = safeSpots(swords, route ? 18 : 6);
  if (spots === undefined || swords.side === null || spots[0] === undefined) {
    return { diagnostic: "insufficientEvidence" as const };
  }
  const durationMs = (route ? 24000 : 8000) - (nowMs - atMs);
  const next = { ...state, swords: { ...swords, startAnnounced: true, announced: route } };
  if (durationMs <= 0) {
    return { state: next };
  }
  return {
    state: next,
    alerts: [
      callout(route ? "swordsRoute" : "swordsStart", {
        severity: route ? "info" : "alert",
        durationMs,
        values: { side: swords.side, order: spots.join(" => "), first: spots[0] },
      }),
    ],
  };
}
export const rainingSwords = [
  {
    id: "swords-start",
    eventKind: "StartsUsing",
    match: { abilityId: "9616", source: "Wicked Thunder" },
    updateState: ({ state, event, world }) => ({
      ...state,
      swords: {
        sequence: state.swords.sequence + 1,
        active: true,
        firstId: null,
        side: null,
        bossId: world.actor(event.sourceId).id ?? "",
        tethers: [],
        startAtMs: null,
        startAnnounced: false,
        routeAtMs: null,
        announced: false,
      },
    }),
  },
  {
    id: "swords-discover",
    eventKind: "StartsUsing",
    match: { abilityId: "9616", source: "Wicked Thunder" },
    capture: ({ state }) => ({ sequence: state.swords.sequence }),
    request: () => ({ bnpcId: 17327, maxAgeMs: 1000, timeoutMs: 1000 }),
    task: { key: () => "swords-discovery" },
    postRun: ({ state, query, capture, nowMs }) => {
      if (!state.swords.active || state.swords.sequence !== capture.sequence) {
        return {};
      }
      const ids =
        query?.kind === "positions"
          ? query.positions.map(({ actorId }) => Number.parseInt(actorId, 16))
          : [];
      const first = Math.min(...ids);
      if (ids.length !== 8 || ids.some((id) => id < first || id > first + 7)) {
        return { diagnostic: "insufficientEvidence" };
      }
      const next = { ...state, swords: { ...state.swords, firstId: first } };
      return { state: next, ...announce(next, nowMs) };
    },
  },
  {
    id: "swords-side",
    eventKind: "ActionEffect",
    match: { abilityId: "9617" },
    condition: ({ state, event, world }) =>
      state.swords.active && world.player.matches(event.targetId),
    postRun: ({ state, event, nowMs }) => {
      const x = event.sourceSnapshot.x;
      if (x === "" || x === 100) {
        return { diagnostic: "insufficientEvidence" };
      }
      const next: Immutable<State> = {
        ...state,
        swords: { ...state.swords, side: x < 100 ? "left" : "right" },
      };
      return { state: next, ...announce(next, nowMs) };
    },
  },
  {
    id: "swords-tethers",
    eventKind: "Tether",
    match: { id: ["0117", "0118"] },
    condition: ({ state }) => state.swords.active && state.swords.tethers.length < 18,
    postRun: ({ state, event, world, nowMs }) => {
      const sourceId = world.actor(event.sourceId).id;
      const targetId = world.actor(event.targetId).id;
      const swords = state.swords;
      if (sourceId === undefined || targetId === undefined) {
        return {};
      }
      const tether = { sourceId, targetId, id: event.id.toUpperCase(), time: event.time };
      // The same edge can recur later. Only an identical timestamp and edge is a duplicate.
      if (
        swords.tethers.some(
          (seen) =>
            seen.sourceId === sourceId &&
            seen.targetId === targetId &&
            seen.id === tether.id &&
            seen.time === tether.time,
        )
      ) {
        return {};
      }
      const next = produce(state, (draft) => {
        draft.swords.tethers.push(tether);
        if (draft.swords.tethers.length === 6) {
          draft.swords.startAtMs = nowMs;
        }
        if (draft.swords.tethers.length === 18) {
          draft.swords.routeAtMs = nowMs;
        }
      });
      return { state: next, ...announce(next, nowMs) };
    },
  },
  {
    id: "swords-end",
    eventKind: "StartsUsing",
    match: { abilityId: ["9AB9", "9622", "95F9", "95FA", "95FB"], source: "Wicked Thunder" },
    updateState: ({ state }) => ({ ...state, swords: { ...state.swords, active: false } }),
  },
] satisfies EncounterTriggers<State>;
