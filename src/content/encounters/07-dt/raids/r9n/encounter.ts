import {
  type Direction16,
  type EncounterDefinition,
  type EncounterTriggers,
  type Point2,
  bearingRadians,
  callout,
  defineEncounter,
  direction16,
  intercardinals as directions,
  headingBearingRadians,
  responses,
} from "$src/content/api";

type State = {
  inner: Direction16[];
  middle: Direction16[];
  flail: Point2 | null;
};
const boss = "Vamp Fatale";
const center = { x: 100, y: 100 };
const info = { severity: "info" } as const;
const bat = { category: "0197", param1: "11D1" };
const rings = [
  ["inner", "batInner", 4100, 5500],
  ["middle", "batMiddle", 9700, 3400],
] as const;

const flailDirection = (point: Point2) => {
  const angle = bearingRadians(center, point);
  return angle === undefined ? undefined : directions[Math.floor(angle / (Math.PI / 2))];
};
const flailRange = (point: Point2) => (Math.abs(point.y - center.y) < 10 ? "Near" : "Far");

export const encounter = defineEncounter({
  id: "dt-raid-r9n",
  zoneId: "528",
  initialState: () => ({ inner: [], middle: [], flail: null }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "party-stack",
      eventKind: "headMarker",
      match: { markerId: "0131" },
      response: responses.stack(),
    },
    {
      id: "huge-buster",
      eventKind: "headMarker",
      match: { markerId: "0289" },
      condition: ({ event, world }) => world.player.matches(event.targetId),
      response: responses.tankBuster(),
    },
    {
      id: "personal-spread",
      eventKind: "StartsUsing",
      match: { abilityId: "B348" },
      condition: ({ event, world }) => world.player.matches(event.targetId),
      response: responses.spread(),
    },
    {
      id: "flaying-fry",
      eventKind: "StartsUsing",
      match: { abilityId: ["B362", "B363"], source: boss },
      condition: ({ event, world }) => world.player.matches(event.targetId),
      response: responses.spread(),
    },
    {
      id: "aetherletting-lines",
      eventKind: "ActionEffect",
      match: { abilityId: "B348" },
      suppressMs: 1000,
      alert: callout("lines", info),
    },
    {
      id: "raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["B361", "B33E", "B340", "B341", "B344", "B333"], source: boss },
      response: responses.aoe(),
    },
    {
      id: "half-moon",
      eventKind: "StartsUsing",
      match: { abilityId: ["BEB7", "BEB8", "BEB9", "BEBA"], source: boss },
      postRun: ({ event }) => {
        const messages = new Map([
          ["BEB7", "global.rightThenLeft"],
          ["BEB8", "rightMax"],
          ["BEB9", "global.leftThenRight"],
          ["BEBA", "leftMax"],
        ]);
        const key = messages.get(event.abilityId);
        return key === undefined ? {} : { alerts: [callout(key, info)] };
      },
    },
    {
      id: "vamp-stomp",
      eventKind: "StartsUsing",
      match: { abilityId: "B34A", source: boss },
      alert: callout("global.getOut"),
    },
    {
      id: "bat-collect",
      eventKind: "ActorControlExtra",
      match: bat,
      condition: ({ event }) => event.id.startsWith("4"),
      updateState: ({ state, world, event }) => {
        const sample = world.actorPosition(event.id, { maxAgeMs: 30000 });
        if (sample.kind !== "available") {
          return state;
        }
        const { x, y, heading } = sample.observation.event;
        if (heading === undefined) {
          return state;
        }
        const distance = Math.hypot(x - center.x, y - center.y);
        if (distance >= 16) {
          return state;
        }
        const ring = distance < 8 ? "inner" : "middle";
        const angle = Math.atan2(x - center.x, y - center.y);
        const difference = heading - (angle - Math.PI / 2);
        const clockwise = Math.cos(difference) > 0;
        const travel = ring === "inner" ? 1.5128 : 1.5513;
        const end = angle + travel * (clockwise ? -1 : 1);
        const dir = direction16(headingBearingRadians(end));
        return { ...state, [ring]: [...state[ring], dir] };
      },
    },
    ...rings.map(([ring, key, delayMs, durationMs]): EncounterTriggers<State>[number] => ({
      id: `blast-beat-${ring}`,
      eventKind: "ActorControlExtra",
      match: bat,
      condition: ({ event }) => event.id.startsWith("4"),
      delayMs,
      suppressMs: 1000,
      postRun: ({ state }) => {
        const [first, second, third] = state[ring];
        const next = { ...state, [ring]: [] };
        if (first === undefined) {
          return {
            state: next,
            diagnostic: "insufficientEvidence",
            alerts: [callout("avoidBats", { ...info, durationMs })],
          };
        }
        const values = {
          first,
          second: second ?? "Unknown",
          ...(ring === "middle" ? { third: third ?? "Unknown" } : {}),
        };
        return { state: next, alerts: [callout(key, { ...info, durationMs, values })] };
      },
    })),
    {
      id: "blast-beat-outer",
      eventKind: "ActorControlExtra",
      match: bat,
      condition: ({ event }) => event.id.startsWith("4"),
      delayMs: 13200,
      suppressMs: 1000,
      alert: callout("middle", { durationMs: 3400 }),
    },
    {
      id: "penetrating-pitch",
      eventKind: "StartsUsing",
      match: { abilityId: "B364", source: boss },
      alert: callout("global.healerGroups", info),
    },
    {
      id: "plummet",
      eventKind: "StartsUsingExtra",
      match: { id: "B33B" },
      postRun: ({ event, state }) => {
        const point = { x: event.x, y: event.y };
        const previous = state.flail;
        if (previous === null) {
          return { state: { ...state, flail: point } };
        }
        const next = { ...state, flail: null };
        const first = flailDirection(previous);
        const second = flailDirection(point);
        if (first === undefined || second === undefined) {
          return { state: next, diagnostic: "insufficientEvidence" };
        }
        return {
          state: next,
          alerts: [
            callout("flails", {
              ...info,
              values: {
                first,
                second,
                range1: flailRange(previous),
                range2: flailRange(point),
              },
            }),
          ],
        };
      },
    },
  ],
} satisfies EncounterDefinition<State>);
