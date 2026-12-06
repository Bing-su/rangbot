import {
  type ActorReference,
  type EncounterTrigger,
  type EncounterTriggers,
  type RuleContext,
  actionExecutionKey,
  bearingRadians,
  callout,
  direction8,
  isYou,
  missingPositionRequest,
  onCast,
  positionEvidence,
  responses,
  shouldWarnForPhysicalTankBuster,
} from "$src/content/api";
import { sortBy } from "es-toolkit/compat";

import { type Act, type State, source } from "./state";

const acts = new Map<string, Act>([
  ["6A0C", "one"],
  ["6EB4", "two"],
  ["6EB5", "three"],
  ["6EB6", "four"],
  ["6EB7", "finale"],
  ["6A36", "curtain"],
]);
const partnerColors = new Map([
  [0x012d, "purplePartner"],
  [0x012e, "greenPartner"],
  [0x012f, "orangePartner"],
]);
const actSpells = ["6A0C", "6EB4", "6EB5", "6EB6", "6EB7", "6A36"] as const;
const thornPosition = { maxAgeMs: 1500 };
const thornQuery = { maxAgeMs: 750, timeoutMs: 750 };
function thornOrder({ event, state, world }: RuleContext<"Tether", State>) {
  const actor = world.actor(event.sourceId).id;
  const { act } = state;
  if (actor === undefined || act === null || state.safeSpotAct === act) {
    return {};
  }
  const index = state.thornIds.indexOf(actor);
  if (
    index < 0 ||
    (act === "one" && index < 4) ||
    (act !== "one" && act !== "two" && act !== "three")
  ) {
    return {};
  }
  const next = { ...state, safeSpotAct: act };
  if (act === "three") {
    const jumpSide: "E" | "W" = index < 4 ? "E" : "W";
    return {
      state: { ...next, jumpSide },
      alerts: [callout(`global.direction.${jumpSide}`, { severity: "info" })],
    };
  }
  const northSouth = act === "one" ? index < 6 : index < 4;
  return {
    state: next,
    alerts: [
      callout("firstSpots", {
        severity: "info",
        values: { dir1: northSouth ? "N" : "E", dir2: northSouth ? "S" : "W" },
      }),
    ],
  };
}

function markerFor(state: Readonly<State>, id: string | undefined) {
  return id === undefined ? undefined : state.markers[id];
}

const actFour = {
  id: "act-four-color-tether",
  eventKind: "Tether",
  match: { id: ["00AC", "00AD"], source },
  condition: ({ event, state, world }) =>
    state.act === "four" && !state.actFourCalled && world.player.matches(event.targetId),
  capture: ({ event, state, world }) => ({
    color: markerFor(state, world.actor(event.targetId).id) ?? null,
    thorn: world.actor(event.sourceId).reference,
  }),
  request: ({ capture, world }) =>
    capture.color === 0x012c || capture.color === 0x012d
      ? missingPositionRequest(world, [capture.thorn], thornPosition, thornQuery)
      : undefined,
  guard: ({ state }) => state.act === "four" && !state.actFourCalled,
  task: { policy: "keepPending", cancelOn: { triggerId: "aktanthai" } },
  postRun: ({ capture, state, world, query }) => {
    const { color, thorn } = capture;
    if (color !== 0x012c && color !== 0x012d) {
      return { diagnostic: "insufficientEvidence" };
    }
    const purple = color === 0x012d;
    const pos = positionEvidence(world, thorn, thornPosition, query);
    const bearing = pos === undefined ? undefined : bearingRadians({ x: 100, y: 100 }, pos);
    const dir = bearing === undefined ? undefined : direction8(bearing);
    const key = purple ? "purpleTether" : "blueTether";
    const options = {
      durationMs: purple ? 12000 : 9000,
      severity: purple ? ("alert" as const) : ("info" as const),
    };
    return {
      state: { ...state, actFourCalled: true },
      alerts: [
        dir === undefined
          ? callout(key, options)
          : callout(`${key}Dir`, { ...options, values: { dir } }),
      ],
    };
  },
} satisfies EncounterTrigger<State, { color: number | null; thorn: ActorReference | null }>;

const curtainReminder = {
  id: "curtain-reminder",
  eventKind: "GainsEffect",
  match: { effectId: "B7D" },
  condition: ({ state }) => state.act === "curtain",
  suppressMs: 1000,
  updateState: ({ state }) => ({ ...state, curtainBreaks: state.curtainBreaks + 1 }),
  capture: ({ state }) => ({ group: state.curtainGroup, breaks: state.curtainBreaks }),
  delayMs: ({ event }) => event.durationMs,
  guard: ({ state }) => state.act === "curtain",
  task: { cancelOn: { triggerId: "aktanthai" } },
  postRun: ({ capture, state }) => {
    const { group, breaks } = capture;
    const remind = group >= 2 && group <= 4 && breaks === 2 * (group - 1);
    return {
      state: breaks === 8 ? { ...state, curtainGroup: 0, curtainBreaks: 0 } : state,
      alerts: remind ? [callout("curtainGroup", { severity: "info", values: { num: group } })] : [],
    };
  },
} satisfies EncounterTrigger<State, { group: number; breaks: number }>;

export const actTriggers = [
  onCast("searing-stream", { abilityId: "6A2D", source }, responses.aoe()),
  {
    id: "aktanthai",
    eventKind: "StartsUsing",
    match: { abilityId: actSpells, source },
    updateState: ({ state, event, world }) => {
      const act = acts.get(event.abilityId) ?? null;
      // The pinned source sorts matching Hesperos actors by ID and takes the final eight.
      const active = state.hesperosIds.filter((id) => world.actor(id).generation !== undefined);
      return {
        ...state,
        act,
        markers: {},
        safeSpotAct: null,
        actFourCalled: false,
        thornIds:
          act === "one" && active.length >= 8
            ? sortBy(active, [(id: string) => Number.parseInt(id, 16)]).slice(-8)
            : state.thornIds,
        curtainGroup: 0,
        curtainBreaks: 0,
      };
    },
  },
  {
    id: "record-thorn-actors",
    eventKind: "AddedCombatant",
    match: { name: source },
    updateState: ({ state, event, world }) => {
      const id = world.actor(event.id).id;
      return id === undefined || state.hesperosIds.includes(id)
        ? state
        : { ...state, hesperosIds: [...state.hesperosIds, id] };
    },
  },
  {
    id: "act-headmarkers",
    eventKind: "headMarker",
    updateState: ({ state, event, world }) => {
      const id = world.actor(event.targetId).id;
      if (id === undefined) {
        return state;
      }
      if (
        state.markerOffset === null &&
        state.act !== null &&
        state.act !== "one" &&
        state.act !== "two"
      ) {
        return state;
      }
      const parsed = Number.parseInt(event.markerId, 16);
      const offset = state.markerOffset ?? parsed - (state.act === null ? 0x00da : 0x012f);
      const markers =
        state.act === null ? state.markers : { ...state.markers, [id]: parsed - offset };
      return { ...state, markerOffset: offset, markers };
    },
  },
  { id: "thorn-order", eventKind: "Tether", match: { id: "00AD", source }, postRun: thornOrder },
  {
    id: "nearsight-farsight",
    eventKind: "StartsUsing",
    match: { abilityId: ["6A26", "6A27"], source },
    postRun: ({ event, world }) => {
      const tank = world.player.isRole("tank");
      const near = event.abilityId === "6A26";
      const nearKey = tank ? "tanksInPartyOut" : "partyOutTanksIn";
      const farKey = tank ? "tanksOutPartyIn" : "partyInTanksOut";
      const key = near ? nearKey : farKey;
      return { alerts: [callout(key)] };
    },
  },
  onCast("demigod-double", { abilityId: "6E78", source }, responses.sharedTankBuster(), {
    condition: shouldWarnForPhysicalTankBuster,
  }),
  {
    id: "act-two-color-tether",
    eventKind: "Tether",
    match: { id: "00AC" },
    condition: ({ state, event, world }) =>
      state.act === "two" &&
      (world.player.matches(event.sourceId) || world.player.matches(event.targetId)),
    postRun: ({ event, state, world }) => {
      const color =
        markerFor(state, world.actor(event.sourceId).id) ??
        markerFor(state, world.actor(event.targetId).id);
      const key = color === undefined ? undefined : partnerColors.get(color);
      if (key === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const player = world.player.matches(event.sourceId) ? event.target : event.source;
      return { alerts: [callout(key, { values: { player: player || "???" } })] };
    },
  },
  actFour,
  onCast("ultimate-impulse", { abilityId: "6A2C", source }, responses.bigAoe()),
  onCast("heart-stake", { abilityId: "6A2B", source }, responses.tankBuster(), {
    condition: shouldWarnForPhysicalTankBuster,
  }),
  onCast(
    "thorn-spread",
    { abilityId: "6A34", source },
    callout("thornSpread", { severity: "info" }),
  ),
  {
    id: "fleeting-impulse",
    eventKind: "ActionEffect",
    match: { abilityId: "6A1C", source },
    postRun: ({ event, state, world }) => {
      const action = actionExecutionKey(event);
      const impulse =
        action === state.impulse.action
          ? state.impulse
          : { action, ordinal: state.impulse.ordinal + 1, called: false };
      const isHit = world.player.matches(event.targetId) && !impulse.called;
      return {
        state: { ...state, impulse: { ...impulse, called: impulse.called || isHit } },
        alerts: isHit
          ? [callout("impulse", { durationMs: 22000, values: { num: impulse.ordinal } })]
          : [],
      };
    },
  },
  {
    id: "curtain-debuff",
    eventKind: "GainsEffect",
    match: { effectId: "AF4" },
    condition: ({ state, event, world }) => state.act === "curtain" && isYou({ event, world }),
    postRun: ({ event, state }) => {
      const num = Math.ceil((event.durationMs - 2000) / 10000);
      return {
        state: { ...state, curtainGroup: num },
        alerts: [
          callout("curtainGroup", { severity: num === 1 ? "alarm" : "info", values: { num } }),
        ],
      };
    },
  },
  curtainReminder,
  onCast("hells-sting", { abilityId: "6A1E", source }, callout("protean", { severity: "info" })),
] satisfies EncounterTriggers<State>;
