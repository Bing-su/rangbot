import {
  type ActorReference,
  type EncounterTrigger,
  type EncounterTriggers,
  bearingRadians,
  callout,
  direction8,
  positionEvidence,
} from "$src/content/api";

import type { State, Weapon } from "./state";

export function weaponType(param: string): Weapon["type"] {
  if (param === "11D1") {
    return "healerGroups";
  }
  if (param === "11D2") {
    return "stack";
  }
  return "protean";
}

function faces(weapon: Weapon, x: number, y: number): boolean {
  // Match the source's undirected heading test: weapon axes point towards the next target.
  const bearing = Math.atan2(weapon.x - x, weapon.y - y);
  return Math.abs(bearing - weapon.heading) % Math.PI < 0.1;
}

export function weaponOrder(
  weapons: readonly Weapon[],
): readonly [Weapon, Weapon, Weapon] | undefined {
  const first = weapons.find((weapon) => faces(weapon, 100, 100));
  if (first === undefined) {
    return undefined;
  }
  const remaining = weapons.filter((weapon) => weapon.id !== first.id);
  const second = remaining.find((weapon) => faces(weapon, first.x, first.y));
  const third = remaining.find((weapon) => weapon.id !== second?.id);
  if (second === undefined || third === undefined) {
    return undefined;
  }
  return [first, second, third];
}

const ultimateTimings = [
  { delay: 0, duration: 8700 },
  { delay: 4700, duration: 5100 },
  { delay: 5800, duration: 5100 },
  { delay: 6900, duration: 5100 },
  { delay: 8000, duration: 5100 },
  { delay: 9100, duration: 5100 },
] as const;

export const weaponTriggers = [
  {
    id: "ultimate-trophy-weapons",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: ["11D1", "11D2", "11D3"] },
    condition: ({ state }) => state.weaponMechCount >= 2 && state.weaponMechCount < 8,
    instance: (event) => event.id,
    capture: ({ state }) => ({ index: state.weaponMechCount }),
    delayMs: ({ capture }) => ultimateTimings[capture.index - 2]?.delay ?? 0,
    postRun: ({ event, state, capture }) => {
      const index = capture.index;
      const type = weaponType(event.param1);
      const timing = ultimateTimings[index - 2];
      if (timing === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      let messageKey = `weaponType${type}`;
      // Source timings use receipt state; follow-up instructions use execution state.
      if (state.weaponMechCount === 7) {
        messageKey = "weaponBait";
      } else if (state.weaponMechCount > 3 && type !== "stack") {
        messageKey = "weaponMove";
      }
      return {
        state: { ...state, weaponMechCount: state.weaponMechCount + 1 },
        alerts: [
          callout(messageKey, {
            severity: "info",
            durationMs: timing.duration,
            countdownMs: timing.duration,
            values: { mechanic: type },
          }),
        ],
      };
    },
  } satisfies EncounterTrigger<State, { index: number }>,
  {
    id: "trophy-weapons-early",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: ["11D1", "11D2", "11D3"] },
    condition: ({ event, state, world }) => {
      if (state.weaponMechCount !== 1) {
        return false;
      }
      const position = positionEvidence(world, event.id, { maxAgeMs: 30000, required: "heading" });
      return (
        position !== undefined &&
        faces({ ...position, id: event.id, type: weaponType(event.param1) }, 100, 100)
      );
    },
    suppressMs: 9999000,
    postRun: ({ event, world }) => {
      const position = world.actorPosition(event.id, { maxAgeMs: 30000 });
      if (position.kind !== "available") {
        return { diagnostic: "insufficientEvidence" };
      }
      const actor = position.observation.event;
      const bearing = bearingRadians({ x: 100, y: 100 }, actor);
      if (bearing === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      return {
        alerts: [
          callout("weaponEarly", {
            severity: "info",
            values: {
              direction: direction8(bearing),
              mechanic: weaponType(event.param1),
            },
          }),
        ],
      };
    },
  },
  {
    id: "trophy-weapons",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: ["11D1", "11D2", "11D3"] },
    condition: ({ state }) => state.weaponMechCount < 2,
    instance: (event) => event.id,
    capture: ({ event, world }) => ({ actor: world.actor(event.id).reference }),
    delayMs: ({ state }) => (state.weaponMechCount === 0 ? 100 : 10600),
    guard: ({ event, world, capture }) => world.actor(event.id).matchesReference(capture.actor),
    postRun: ({ event, state, world }) => {
      const position = positionEvidence(world, event.id, { maxAgeMs: 30000, required: "heading" });
      if (position === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const weapon = {
        ...position,
        id: event.id.toUpperCase(),
        type: weaponType(event.param1),
      };
      const weapons = [...state.weapons.filter((entry) => entry.id !== weapon.id), weapon];
      if (weapons.length < 3) {
        return { state: { ...state, weapons } };
      }
      const order = weaponOrder(weapons);
      const next = { ...state, weapons: [], weaponMechCount: state.weaponMechCount + 1 };
      if (order === undefined) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      return {
        state: next,
        alerts: [
          callout("weaponOrder", {
            severity: "info",
            durationMs: 20900,
            values: { first: order[0].type, second: order[1].type, third: order[2].type },
          }),
        ],
      };
    },
  } satisfies EncounterTrigger<State, { actor: ActorReference | null }>,
] satisfies EncounterTriggers<State>;
