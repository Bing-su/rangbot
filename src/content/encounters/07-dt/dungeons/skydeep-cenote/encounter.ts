import {
  type Direction8,
  type EncounterDefinition,
  callout,
  defineEncounter,
  intercardinals,
  isYou,
  responses,
} from "$src/content/api";

type BubbleLayout = { west: Direction8[]; east: Direction8[] };
type State = {
  bubbles: BubbleLayout | null;
  firstMirror: boolean | null;
  firstThunder: boolean | null;
  seenShatter: boolean;
};
const featherRay = "Feather Ray";
const firearms = "Firearms";
const maulskull = "Maulskull";
const maulwork = ["8F47", "8F48", "8F49", "8F4A"] as const;
const middleShatter = (abilityId: string) => abilityId === "8F47" || abilityId === "8F48";
const info = { severity: "info" } as const;

export const encounter = defineEncounter({
  id: "dt-dungeon-skydeep-cenote",
  zoneId: "4AA",
  initialState: (): State => ({
    bubbles: null,
    firstMirror: null,
    firstThunder: null,
    seenShatter: false,
  }),
  triggers: [
    {
      id: "immersion",
      eventKind: "StartsUsing",
      match: { abilityId: "8F83", source: featherRay },
      response: responses.aoe(),
    },
    {
      id: "nuisance-wave",
      eventKind: "headMarker",
      match: { markerId: "0202" },
      condition: isYou,
      alert: callout("lookAwayFromParty", info),
    },
    {
      id: "blowing-bubbles",
      eventKind: "ActionEffect",
      match: { abilityId: ["8F7C", "9783"], source: featherRay },
      alert: callout("avoidBubbles", info),
    },
    {
      id: "bubble-bomb",
      eventKind: "ActionEffect",
      match: { abilityId: "8F7F", source: featherRay },
      condition: ({ event }) => event.targetIndex === 0,
      updateState: ({ state }) => ({ ...state, bubbles: { west: [], east: [] } }),
    },
    {
      id: "collect-bubble-cells",
      eventKind: "ActorSetPos",
      condition: ({ state }) => state.bubbles !== null,
      updateState: ({ event, state }) => {
        const x = Math.round(event.x);
        const y = Math.round(event.y);
        if (
          state.bubbles === null ||
          ![-117, -109, -101, -93].includes(x) ||
          ![-164, -156].includes(y)
        ) {
          return state;
        }
        // The current shifts the west or east four cells onto the boss's intercards.
        const group = x < -105 ? "west" : "east";
        const westCell = x === -117 || x === -101;
        const cell = `${y === -164 ? "N" : "S"}${westCell ? "W" : "E"}` as const;
        const occupied = state.bubbles[group];
        return occupied.includes(cell)
          ? state
          : { ...state, bubbles: { ...state.bubbles, [group]: [...occupied, cell] } };
      },
    },
    {
      id: "rolling-current",
      eventKind: "StartsUsing",
      match: { abilityId: ["8F80", "8F81"], source: featherRay },
      postRun: ({ event, state }) => {
        const occupied = event.abilityId === "8F80" ? state.bubbles?.west : state.bubbles?.east;
        const safe = intercardinals.filter((direction) => !(occupied ?? []).includes(direction));
        const [direction] = safe;
        return {
          state: { ...state, bubbles: null },
          alerts: [
            safe.length === 1 && direction !== undefined
              ? callout("safeBubbleCell", { values: { direction } })
              : callout("avoidShiftingBubbles"),
          ],
        };
      },
    },
    {
      id: "capture-opening",
      eventKind: "SystemLogMessage",
      match: { id: ["7DC", "7DD"], param1: ["13A8", "13A9"] },
      updateState: ({ event, state }) =>
        event.param1 === "13A8"
          ? { ...state, firstMirror: state.firstMirror ?? true }
          : { ...state, firstThunder: state.firstThunder ?? true },
    },
    {
      id: "dynamic-dominance",
      eventKind: "StartsUsing",
      match: { abilityId: "8E60", source: firearms },
      response: responses.aoe(),
    },
    {
      id: "pummel",
      eventKind: "StartsUsing",
      match: { abilityId: "8E5F", source: firearms },
      response: responses.tankBuster(),
    },
    {
      id: "mirror-maneuver",
      eventKind: "StartsUsing",
      match: { abilityId: "8E5B", source: firearms },
      postRun: ({ state }) => {
        let message = "northWatchOrb";
        if (state.firstMirror !== null) {
          message = state.firstMirror ? "northAwayFromOrb" : "nearNorthOrb";
        }
        return {
          state: { ...state, firstMirror: false },
          alerts: [callout(message, { ...info, durationMs: 8000 })],
        };
      },
    },
    {
      id: "artillery",
      eventKind: "ActionEffect",
      match: { abilityId: "8E5A", source: firearms },
      alert: callout("avoidExplodingTiles", info),
    },
    {
      id: "ashlayer",
      eventKind: "StartsUsing",
      match: { abilityId: "8F67", source: maulskull },
      response: responses.aoe(),
    },
    {
      id: "deep-thunder",
      eventKind: "StartsUsing",
      match: { abilityId: "8F4F", source: maulskull },
      postRun: ({ state }) => {
        let message = "global.stackMarker";
        if (state.firstThunder !== null) {
          message = state.firstThunder ? "stackThree" : "stackFive";
        }
        return {
          state: { ...state, firstThunder: false },
          alerts: [callout(message, info)],
        };
      },
    },
    {
      id: "stonecarver",
      eventKind: "StartsUsingExtra",
      match: { id: ["8F3E", "8F58"] },
      postRun: ({ event }) => {
        if (event.x === 0 || event.x === 100) {
          return { diagnostic: "insufficientEvidence" };
        }
        const leftIsSafe = event.x > 100;
        if (event.id === "8F3E") {
          return {
            alerts: [
              callout(leftIsSafe ? "global.leftThenRight" : "global.rightThenLeft", {
                durationMs: 10000,
              }),
            ],
          };
        }
        return {
          alerts: [
            callout(leftIsSafe ? "knockbackLeftThenRight" : "knockbackRightThenLeft", {
              durationMs: 11000,
            }),
          ],
        };
      },
    },
    {
      id: "initial-skullcrush",
      eventKind: "StartsUsing",
      match: { abilityId: "8F43", source: maulskull },
      alert: callout("knockbackThenSpread", { ...info, durationMs: 6000 }),
    },
    {
      id: "maulwork",
      eventKind: "ActionEffect",
      match: { abilityId: maulwork, source: maulskull },
      condition: ({ event }) => event.targetIndex === 0,
      postRun: ({ event }) => ({
        alerts: [
          callout(middleShatter(event.abilityId) ? "dodgeThenSides" : "dodgeThenMiddle", {
            ...info,
            durationMs: 9000,
          }),
        ],
      }),
    },
    {
      id: "shatter-followup",
      eventKind: "ActionEffect",
      match: { abilityId: maulwork, source: maulskull },
      condition: ({ event }) => event.targetIndex === 0,
      delayMs: 10000,
      postRun: ({ event, state }) => ({
        state: { ...state, seenShatter: true },
        alerts: [callout(middleShatter(event.abilityId) ? "global.sides" : "getMiddle")],
      }),
    },
    {
      id: "colossal-impact",
      eventKind: "StartsUsing",
      match: { abilityId: ["8F60", "8F61"], source: maulskull },
      alert: callout("knockbackDirection", { durationMs: 7500 }),
      resolve: ({ event }) => ({ direction: event.abilityId === "8F60" ? "NE" : "NW" }),
    },
    {
      id: "destructive-heat",
      eventKind: "StartsUsing",
      match: { abilityId: "8F65", source: maulskull },
      condition: ({ state }) => state.seenShatter,
      suppressMs: 1000,
      alert: callout("spreadAfter", { ...info, durationMs: 7000 }),
    },
    {
      id: "building-heat",
      eventKind: "StartsUsing",
      match: { abilityId: "8F66", source: maulskull },
      condition: ({ state }) => state.seenShatter,
      alert: callout("stackAfter", { ...info, durationMs: 7000 }),
    },
  ],
} satisfies EncounterDefinition<State>);
