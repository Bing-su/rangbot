import {
  type EncounterDefinition,
  beforeCastEnds,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

type HairAssignment = "spread" | "stack";
type State = {
  hairAssignment: HairAssignment | null;
  nextHairAssignment: HairAssignment | null;
  breezeCount: number;
  flayOrUpbraidOnYou: boolean;
  flareOnYou: boolean;
  blowAwayCount: number;
  puddleCount: number;
};

const source = "Barbariccia";
const chains = new Map([
  ["016F", "circle"],
  ["0170", "triangle"],
  ["0171", "square"],
  ["0172", "cross"],
]);

export const encounter = defineEncounter({
  id: "ew-trial-barbariccia-ex",
  zoneId: "430",
  initialState: (): State => ({
    hairAssignment: null,
    nextHairAssignment: null,
    breezeCount: 0,
    flayOrUpbraidOnYou: false,
    flareOnYou: false,
    blowAwayCount: 0,
    puddleCount: 0,
  }),
  triggers: [
    {
      id: "knuckle-drum",
      on: {
        kind: "timelineCue",
        beforeMs: 5000,
        suppressMs: 15000,
        eventId: [
          "fight/main/knuckle-drum-2252",
          "fight/main/knuckle-drum-2933",
          "fight/main/knuckle-drum-4794",
          "fight/main/knuckle-drum-5792",
        ],
      },
      alert: callout("global.bigAoe", { severity: "info" }),
    },
    {
      id: "blow-away-bait",
      on: {
        kind: "timelineCue",
        beforeMs: 10000,
        suppressMs: 15000,
        eventId: ["fight/main/blow-away-2348", "fight/main/blow-away-4890"],
      },
      alert: callout("baitTogether", { severity: "info", durationMs: 5000 }),
    },
    {
      id: "curling-iron",
      eventKind: "StartsUsing",
      match: { abilityId: "75B2", source },
      suppressMs: 5000,
      updateState: ({ state }) => ({ ...state, hairAssignment: null, nextHairAssignment: null }),
    },
    onCast("void-aero-iv", { abilityId: "7570", source }, responses.aoe()),
    onCast("barbery-donut", { abilityId: "7574", source }, callout("global.getIn")),
    onCast("barbery-line", { abilityId: "757A", source }, callout("outAndAway")),
    {
      id: "hair-raid",
      eventKind: "StartsUsing",
      match: { abilityId: ["757E", "757C"], source },
      postRun: ({ state, event }) => {
        const wall = event.abilityId === "757C";
        const next = state.nextHairAssignment;
        if (next === null) {
          return { alerts: [callout(wall ? "wall" : "global.getIn")] };
        }
        const messages = wall
          ? { stack: "wallThenStack", spread: "wallThenSpread" }
          : { stack: "inThenStack", spread: "inThenSpread" };
        return { alerts: [callout(messages[next], { durationMs: 5000 })] };
      },
    },
    {
      id: "hair-raid-move",
      eventKind: "ActionEffect",
      match: { abilityId: ["757F", "757D"], source },
      condition: ({ state }) => state.hairAssignment === "spread",
      suppressMs: 5000,
      alert: callout("spreadOut"),
    },
    {
      id: "hair-spray",
      eventKind: "StartsUsing",
      match: { abilityId: "75A6", source },
      suppressMs: 1000,
      postRun: ({ state }) => {
        const predicted = state.nextHairAssignment === "spread";
        return {
          state: {
            ...state,
            hairAssignment: "spread",
            nextHairAssignment: predicted ? null : "stack",
          },
          alerts: predicted ? [] : [callout("global.spread", { severity: "info" })],
        };
      },
    },
    {
      id: "deadly-twist",
      eventKind: "StartsUsing",
      match: { abilityId: "75A7", source },
      suppressMs: 2000,
      postRun: ({ state }) => {
        const predicted = state.nextHairAssignment === "stack";
        return {
          state: {
            ...state,
            hairAssignment: "stack",
            nextHairAssignment: predicted ? null : "spread",
          },
          alerts: predicted ? [] : [callout("global.healerGroups", { severity: "info" })],
        };
      },
    },
    onCast(
      "void-aero-iii",
      { abilityId: "7571", source },
      responses.tankBusterSwap({ swapWithoutTarget: true }),
    ),
    {
      id: "first-breeze",
      eventKind: "ActionEffect",
      match: { abilityId: "7413", source },
      suppressMs: 1000,
      alert: callout("proteanSpread"),
    },
    {
      id: "later-breeze",
      eventKind: "StartsUsing",
      match: { abilityId: "7580", source },
      postRun: ({ state }) => ({
        state: { ...state, breezeCount: state.breezeCount + 1 },
        alerts: state.breezeCount === 0 ? [] : [callout("global.protean")],
      }),
    },
    onCast("boulder-break", { abilityId: "7383", source }, responses.sharedTankBuster()),
    {
      id: "brittle-boulder",
      eventKind: "ActionEffect",
      match: { abilityId: "7383", source },
      suppressMs: 5000,
      alert: callout("baitThenSpread", { durationMs: 8000 }),
    },
    {
      id: "boulder",
      eventKind: "headMarker",
      match: { markerId: "0173" },
      suppressMs: 2000,
      alert: callout("global.outSpread", { severity: "info" }),
    },
    {
      id: "brutal-rush-tether",
      eventKind: "Tether",
      match: { id: "0011" },
      condition: ({ event, world }) => world.player.matches(event.sourceId),
      alert: callout("rushTether"),
    },
    {
      id: "brutal-rush-move",
      eventKind: "ActionEffect",
      match: { abilityId: ["7583", "7584"], source },
      condition: ({ state, event, world }) =>
        (state.puddleCount === 0 || state.puddleCount === 4) &&
        world.player.matches(event.targetId),
      response: responses.moveAway(),
    },
    {
      id: "hair-flay-upbraid",
      eventKind: "StartsUsing",
      match: { abilityId: ["7413", "75A8"], source },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, flayOrUpbraidOnYou: true }),
      postRun: ({ event }) => ({
        alerts: [callout(event.abilityId === "7413" ? "global.spread" : "partnerStack")],
      }),
    },
    {
      id: "upbraid-untargeted",
      eventKind: "StartsUsing",
      match: { abilityId: "75A8", source },
      delayMs: 500,
      suppressMs: 2000,
      postRun: ({ state }) => ({
        state: { ...state, flayOrUpbraidOnYou: false },
        alerts: state.flayOrUpbraidOnYou ? [] : [callout("partnerStackUnmarked")],
      }),
    },
    {
      id: "bold-boulder",
      eventKind: "StartsUsing",
      match: { abilityId: "759B", source },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, flareOnYou: true }),
      alert: callout("flareOnYou", { severity: "info" }),
    },
    {
      id: "trample",
      eventKind: "StartsUsing",
      match: { abilityId: "759B", source },
      delayMs: 500,
      suppressMs: 1000,
      postRun: ({ state }) => ({
        state: { ...state, flareOnYou: false },
        alerts: state.flareOnYou ? [] : [callout("global.stackMarker", { severity: "info" })],
      }),
    },
    {
      id: "blow-away",
      eventKind: "ActionExecution",
      match: { abilityId: "7595", source },
      updateState: ({ state }) => ({
        ...state,
        blowAwayCount: state.blowAwayCount + 1,
        puddleCount: 0,
      }),
    },
    {
      id: "blow-away-puddle-count",
      eventKind: "StartsUsing",
      match: { abilityId: "7596", source },
      suppressMs: 1000,
      postRun: ({ state }) => {
        const count = state.puddleCount + 1;
        const alerts =
          count <= 4
            ? [
                callout("puddleNumber", {
                  severity: "info",
                  values: { count },
                  speechKey: state.blowAwayCount === 2 && count === 4 ? undefined : "puddleNumber",
                }),
              ]
            : [];
        if (state.blowAwayCount === 2 && count === 4) {
          alerts.unshift(callout("baitMiddle"));
        }
        return { state: { ...state, puddleCount: count }, alerts };
      },
    },
    {
      id: "impact",
      eventKind: "StartsUsing",
      match: { abilityId: "75A0", source },
      delayMs: beforeCastEnds(5000),
      response: responses.knockback(),
    },
    {
      id: "hair-chains",
      eventKind: "headMarker",
      match: { markerId: ["016F", "0170", "0171", "0172"] },
      condition: isYou,
      postRun: ({ event }) => {
        const marker = chains.get(event.markerId);
        return marker === undefined ? {} : { alerts: [callout(marker)] };
      },
    },
  ],
} satisfies EncounterDefinition<State>);
