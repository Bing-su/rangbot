import {
  type EncounterDefinition,
  type EncounterTriggers,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

type State = { firstHead: string | null; blobs: number };
const boss = "Lindwurm";
const info = { severity: "info" } as const;
const tiles = ["outW", "inW", "inE", "outE"] as const;

function tileAt(x: number) {
  if (x < 90) {
    return "outW";
  }
  if (x < 100) {
    return "inW";
  }
  if (x < 110) {
    return "inE";
  }
  return "outE";
}

function headCall(first: (typeof tiles)[number], second: (typeof tiles)[number]) {
  const options = { ...info, durationMs: 7000 };
  if (first.startsWith("out") && second.startsWith("out")) {
    return callout("middle", options);
  }
  if (first.endsWith("E") && second.endsWith("E")) {
    return callout("west", options);
  }
  if (first.endsWith("W") && second.endsWith("W")) {
    return callout("east", options);
  }
  const [safeFirst, safeSecond] = tiles.filter((tile) => tile !== first && tile !== second);
  if (safeFirst === undefined || safeSecond === undefined) {
    throw new Error("Expected two safe head lanes");
  }
  return callout("tiles", { ...options, values: { first: safeFirst, second: safeSecond } });
}

// Count every matching animation; only the announcement is suppressed.
const burstBlob = {
  eventKind: "ActorControlExtra",
  match: { category: "019D", param1: "10", param2: "20" },
  condition: ({ event }: { event: { id: string } }) => /^4[0-9a-f]{7}$/i.test(event.id),
} as const;

const positionTriggers = [
  {
    id: "burst-blobs-collect",
    ...burstBlob,
    updateState: ({ state }: { state: State }) => ({ ...state, blobs: state.blobs + 1 }),
  },
  {
    id: "burst-blobs",
    ...burstBlob,
    task: { cancelOn: { triggerId: "phase-two" } },
    delayMs: 300,
    suppressMs: 1000,
    postRun: ({ state }: { state: State }) => ({
      state: state.blobs < 3 ? state : { ...state, blobs: 0 },
      alerts: [callout(state.blobs < 3 ? "launchAway" : "moveAway", { ...info, durationMs: 6600 })],
    }),
  },
  {
    id: "wyrm-heads",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: "11D3" },
    postRun: ({ event, state, world }) => {
      const firstId = state.firstHead;
      const secondId = event.id.toUpperCase();
      if (firstId === null) {
        return { state: { ...state, firstHead: secondId } };
      }
      if (firstId === secondId) {
        return undefined;
      }
      const next = { ...state, firstHead: null };
      const first = world.actorPosition(firstId, { maxAgeMs: 30000 });
      const second = world.actorPosition(secondId, { maxAgeMs: 30000 });
      if (first.kind !== "available" || second.kind !== "available") {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      return {
        state: next,
        alerts: [headCall(tileAt(first.observation.event.x), tileAt(second.observation.event.x))],
      };
    },
  },
] satisfies EncounterTriggers<State>;

const projection = new Map([
  ["408", "front"],
  ["409", "right"],
  ["40A", "back"],
  ["40B", "left"],
]);

export const encounter = defineEncounter({
  id: "dt-raid-r12n",
  zoneId: "52E",
  initialState: () => ({ firstHead: null, blobs: 0 }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "phase-two",
      eventKind: "ActorControl",
      match: { command: "80000027" },
      updateState: () => ({ firstHead: null, blobs: 0 }),
    },
    {
      id: "feral-stack",
      eventKind: "headMarker",
      match: { markerId: "005D" },
      response: responses.stack({ durationMs: 5100 }),
    },
    {
      id: "buster",
      eventKind: "headMarker",
      match: { markerId: "0158" },
      condition: isYou,
      response: responses.tankBuster({ durationMs: 5100 }),
    },
    {
      id: "feral-spread",
      eventKind: "headMarker",
      match: { markerId: "0178" },
      condition: isYou,
      suppressMs: 1000,
      response: responses.spread({ ...info, durationMs: 5000 }),
    },
    {
      id: "lysis-spread",
      eventKind: "headMarker",
      match: { markerId: "008B" },
      condition: isYou,
      suppressMs: 1000,
      response: responses.spread(),
    },
    {
      id: "fixer",
      eventKind: "StartsUsing",
      match: { abilityId: "B494", source: boss },
      response: responses.aoe({ durationMs: 4700 }),
    },
    {
      id: "bloodshed-west",
      eventKind: "StartsUsing",
      match: { abilityId: "B465", source: boss },
      alert: callout("east", { durationMs: 7600 }),
    },
    {
      id: "bloodshed-east",
      eventKind: "StartsUsing",
      match: { abilityId: "B466", source: boss },
      alert: callout("west", { durationMs: 7600 }),
    },
    {
      id: "reach",
      eventKind: "StartsUsingExtra",
      match: { id: "B46D" },
      postRun: ({ event }) => ({
        alerts: [callout(event.x < 100 ? "west" : "east", { durationMs: 10300 })],
      }),
    },
    ...positionTriggers,
    {
      id: "launch",
      eventKind: "GainsEffect",
      match: { effectId: ["128B", "128C"] },
      condition: isYou,
      postRun: ({ event }) => ({
        alerts: [
          callout(event.effectId === "128B" ? "forward" : "back", { ...info, durationMs: 7000 }),
        ],
      }),
    },
    {
      id: "coil",
      eventKind: "ActionEffect",
      match: { abilityId: ["B11B", "B11C"], source: boss },
      delayMs: 3000,
      task: { cancelOn: { triggerId: "phase-two" } },
      postRun: ({ event }) => ({
        alerts: [
          callout("coil", {
            durationMs: 6100,
            values: { dir: event.abilityId === "B11B" ? "NW" : "SE" },
          }),
        ],
      }),
    },
    {
      id: "projection",
      eventKind: "GainsEffect",
      match: { effectId: "808", count: ["408", "409", "40A", "40B"] },
      condition: isYou,
      postRun: ({ event }) => {
        const dir = projection.get(event.count);
        return dir === undefined
          ? { diagnostic: "insufficientEvidence" }
          : { alerts: [callout("projection", { ...info, durationMs: 7000, values: { dir } })] };
      },
    },
    {
      id: "splattershed",
      eventKind: "StartsUsing",
      match: { abilityId: ["B9BD", "B9C0", "BBE0"], source: boss },
      response: responses.aoe(),
    },
    {
      id: "fission",
      eventKind: "ActionEffect",
      match: { abilityId: "B478", source: boss },
      alert: callout("fission", { ...info, durationMs: 6000 }),
    },
    {
      id: "mindless-flesh",
      eventKind: "StartsUsing",
      match: { abilityId: ["BBD8", "BBD9", "BBDA", "BBDB", "BBDC", "BBDD", "BBDE"], source: boss },
      suppressMs: 1000,
      alert: callout("lines", info),
    },
    {
      id: "mindless-flesh-huge",
      eventKind: "StartsUsingExtra",
      match: { id: "BBDF" },
      delayMs: 9000,
      postRun: ({ event }) => ({
        alerts: [callout(event.x < 100 ? "east" : "west", { ...info, durationMs: 6800 })],
      }),
    },
  ],
} satisfies EncounterDefinition<State>);
