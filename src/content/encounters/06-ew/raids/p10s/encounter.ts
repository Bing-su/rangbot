import {
  type ActorReference,
  type EncounterDefinition,
  type EncounterTrigger,
  callout,
  defineEncounter,
  hasCoordinate,
  isYou,
  onCast,
  positionLookup,
  responses,
} from "$src/content/api";

import { type State, bondTriggers, boss, newBonds } from "./bonds";

const firstHeadmarker = 0x01d3;
const webStackMarker = 0x01ac;
const entanglingWebMarker = 0x01ae;
const meltdownSpreadMarker = 0x0017;
const wingPosition = positionLookup({ maxAgeMs: 1000 }).withQuery({
  maxAgeMs: 500,
  timeoutMs: 500,
});

function markerId(state: Readonly<State>, raw: string) {
  return Number.parseInt(raw, 16) - (state.markerOffset ?? 0);
}

const pointWing = {
  id: "point-wing-tether",
  eventKind: "Tether",
  match: { id: "00F2", source: boss },
  condition: isYou,
  updateState: ({ state }) => ({ ...state, wingAssignment: "tether" }),
  capture: ({ event, world }) => ({ actor: world.actor(event.sourceId).reference }),
  task: { policy: "replacePending", cancelOn: { triggerId: "dividing-wings" } },
  request: ({ world, capture }) => wingPosition.request(world, capture.actor),
  postRun: ({ capture, world, query }) => {
    const position = wingPosition.sample(world, capture.actor, query);
    if (position === undefined || position.x === 100) {
      return { alerts: [callout("pointTetherAway", { severity: "alarm" })] };
    }
    return {
      alerts: [
        callout(position.x < 100 ? "pointTetherWest" : "pointTetherEast", { severity: "alarm" }),
      ],
    };
  },
} satisfies EncounterTrigger<State, { actor: ActorReference | null }>;

export const encounter = defineEncounter({
  id: "ew-raid-p10s",
  zoneId: "47E",
  initialState: (): State => ({
    markerOffset: null,
    wingAssignment: null,
    meltdownSpread: false,
    bonds: newBonds(0),
  }),
  triggers: [
    {
      id: "marker-offset",
      eventKind: "headMarker",
      condition: ({ state }) => state.markerOffset === null,
      updateState: ({ state, event }) => ({
        ...state,
        markerOffset: Number.parseInt(event.markerId, 16) - firstHeadmarker,
      }),
    },
    {
      id: "soul-grasp",
      eventKind: "headMarker",
      condition: ({ event, state }) => markerId(state, event.markerId) === firstHeadmarker,
      response: responses.sharedTankBuster(),
    },
    onCast(
      "ultima",
      { abilityId: "82A5", source: boss },
      callout("global.bleedAoe", { severity: "info" }),
    ),
    onCast("pandaemons-holy", { abilityId: "82A6", source: boss }, callout("global.getOut")),
    onCast("circles", { abilityId: "82A7", source: boss }, callout("global.getIn")),
    {
      id: "wicked-step",
      eventKind: "StartsUsing",
      match: { abilityId: "8299", source: boss },
      postRun: ({ world }) => ({
        alerts: [
          world.player.isRole("tank")
            ? callout("soakTower")
            : callout("avoidTowers", { severity: "info" }),
        ],
      }),
    },
    {
      id: "dividing-wings",
      eventKind: "StartsUsing",
      match: { abilityId: "8297", source: boss },
      updateState: ({ state }) => ({ ...state, wingAssignment: null }),
    },
    pointWing,
    {
      id: "break-wing-tether",
      eventKind: "ActionEffect",
      match: { abilityId: "827F", source: boss },
      condition: ({ state }) => state.wingAssignment === "tether",
      suppressMs: 5000,
      alert: callout("breakTethers"),
    },
    {
      id: "personal-web",
      eventKind: "headMarker",
      condition: isYou,
      postRun: ({ event, state }) => {
        switch (markerId(state, event.markerId)) {
          case webStackMarker:
            return {
              state: { ...state, wingAssignment: "stack" },
              alerts: [callout("global.stackOnYou")],
            };
          case entanglingWebMarker:
            return {
              state: { ...state, wingAssignment: "web" },
              alerts: [callout("overlapWebs")],
            };
          case meltdownSpreadMarker:
            return {
              state: { ...state, meltdownSpread: true },
              alerts: [callout("global.spread", { severity: "alarm" })],
            };
          default:
            return {};
        }
      },
    },
    {
      id: "wing-stacks",
      eventKind: "headMarker",
      condition: ({ state, event }) => markerId(state, event.markerId) === webStackMarker,
      delayMs: 500,
      suppressMs: 5000,
      task: { cancelOn: { triggerId: "dividing-wings" } },
      postRun: ({ state }) => ({
        alerts: state.wingAssignment === null ? [callout("stack", { severity: "info" })] : [],
      }),
    },
    onCast("towers", { abilityId: ["8280", "87AF"], source: boss }, callout("global.getTowers")),
    onCast(
      "silkspit",
      { abilityId: "827C", source: boss },
      callout("spreadForWebs", { severity: "info" }),
    ),
    {
      id: "meltdown-line-stack",
      eventKind: "StartsUsing",
      match: { abilityId: "829D", source: boss },
      postRun: ({ state }) => ({
        state: { ...state, meltdownSpread: false },
        alerts: state.meltdownSpread ? [] : [callout("lineStack")],
      }),
    },
    {
      id: "meltdown-resolved",
      eventKind: "ActionEffect",
      match: { abilityId: "829E", source: boss },
      updateState: ({ state }) => ({ ...state, meltdownSpread: false }),
    },
    ...bondTriggers,
    {
      id: "pandaemoniac-ray",
      eventKind: "StartsUsing",
      match: { abilityId: ["8289", "828B"], source: boss },
      postRun: ({ event }) => ({
        alerts: [
          callout(event.abilityId === "8289" ? "getRightAndEast" : "getLeftAndWest", {
            severity: "info",
          }),
        ],
      }),
    },
    {
      id: "jade-passage",
      eventKind: "AddedCombatant",
      match: { npcNameId: "12356" },
      condition: ({ event }) => hasCoordinate(event.y),
      suppressMs: 5000,
      postRun: ({ event }) => {
        if (!hasCoordinate(event.y)) {
          return {};
        }
        const onLines = Math.floor(event.y / 2) % 2 === 1;
        return { alerts: [callout(onLines ? "jadeLines" : "jadeBoxes", { severity: "info" })] };
      },
    },
  ],
} satisfies EncounterDefinition<State>);
