import {
  type Direction8,
  type EncounterTrigger,
  type RuleContext,
  actionExecutionKey,
  bearingRadians,
  callout,
  defineEncounter,
  direction8,
  hasCoordinate,
  isYou,
  matchTable,
  onCast,
  responses,
  rotate8,
} from "$src/content/api";

type SunbirdTethers = {
  directions: Readonly<Record<string, Direction8>>;
  parents: Readonly<Record<string, string>>;
};
type State = {
  markerOffset: number | "closed" | null;
  sunbirds: SunbirdTethers | null;
  deathsToll: boolean;
  deathsTollCalled: boolean;
  plumeActions: readonly string[];
};

const source = "Phoinix";
const tetherIds = ["0039", "0001"] as const;
const firstBrightFire = 0x004f;
const normalFlightDirections = new Map<number, Direction8>([
  [0x006b, "E"],
  [0x006c, "W"],
  [0x006d, "S"],
  [0x006e, "N"],
]);
const deathsTollAssignments = matchTable("count", [
  ["01", "deathsTollCardinals"],
  ["02", "deathsTollIntercardinals"],
  ["04", "deathsTollMiddle"],
]);
const plumeEffects = matchTable("abilityId", [
  ["66BE", callout("global.getOut")],
  ["66C6", callout("global.getOut", { severity: "alarm" })],
  ["66CC", callout("stacksAfter", { severity: "info" })],
  ["66C8", callout("spreadAfter", { severity: "info" })],
  ["66C2", callout("global.stacks")],
  ["66C4", callout("global.spread")],
]);

function headMarker({ state, event, world }: RuleContext<"headMarker", State>) {
  if (state.markerOffset === "closed") {
    return {};
  }
  const raw = Number.parseInt(event.markerId, 16);
  const offset = state.markerOffset ?? raw - firstBrightFire;
  const next = state.markerOffset === null ? { ...state, markerOffset: offset } : state;
  if (!world.player.matches(event.targetId)) {
    return { state: next };
  }

  const marker = raw - offset;
  if (marker >= firstBrightFire && marker < firstBrightFire + 8) {
    return {
      state: next,
      alerts: [callout("brightFire", { values: { num: marker - firstBrightFire + 1 } })],
    };
  }
  const flightDirection = normalFlightDirections.get(marker);
  if (flightDirection !== undefined) {
    const direction = state.deathsToll ? rotate8(flightDirection, 4) : flightDirection;
    return { state: next, alerts: [callout(`global.direction.${direction}`)] };
  }
  if (marker === 0x007a) {
    return { state: next, alerts: [callout("sunsPinion")] };
  }
  return { state: next };
}

const sunbirdTriggers: readonly EncounterTrigger<State>[] = [
  {
    id: "record-sunbird",
    eventKind: "AddedCombatant",
    match: { npcBaseId: "13635" },
    updateState: ({ state, event, world }) => {
      const { sunbirds } = state;
      const { x, y } = event;
      const actorId = world.actor(event.id).id;
      if (sunbirds === null || actorId === undefined || !hasCoordinate(x) || !hasCoordinate(y)) {
        return state;
      }
      const bearing = bearingRadians({ x: 100, y: 100 }, { x, y });
      if (bearing === undefined) {
        return state;
      }
      return {
        ...state,
        sunbirds: {
          ...sunbirds,
          directions: { ...sunbirds.directions, [actorId]: direction8(bearing) },
        },
      };
    },
  },
  {
    id: "record-sunbird-parent",
    eventKind: "Tether",
    match: { id: tetherIds, source: "Sunbird" },
    updateState: ({ state, event, world }) => {
      const { sunbirds } = state;
      const sourceId = world.actor(event.sourceId).id;
      const targetId = world.actor(event.targetId).id;
      if (sunbirds === null || sourceId === undefined || targetId === undefined) {
        return state;
      }
      return {
        ...state,
        sunbirds: { ...sunbirds, parents: { ...sunbirds.parents, [targetId]: sourceId } },
      };
    },
  },
  {
    id: "personal-sunbird-tether",
    eventKind: "Tether",
    match: { id: tetherIds },
    condition: isYou,
    postRun: ({ state, event, world }) => {
      const { sunbirds } = state;
      const sourceId = world.actor(event.sourceId).id;
      if (sunbirds === null || sourceId === undefined) {
        return {};
      }
      const parent = sunbirds.parents[sourceId];
      const birdDirection = sunbirds.directions[parent ?? sourceId];
      if (birdDirection === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const direction = parent === undefined ? rotate8(birdDirection, 4) : birdDirection;
      const alert =
        parent === undefined
          ? callout("directSunbird", { values: { direction } })
          : callout("chainSunbird", { values: { direction, player: event.source } });
      // Consume the call only after evidence produces guidance. Stretches repeat the tether.
      return { state: { ...state, sunbirds: null }, alerts: [alert] };
    },
  },
];

function endAddPhase(state: State): State {
  // The first marker belongs to Bright Fire, before the add phase.
  return { ...state, sunbirds: null, markerOffset: state.markerOffset ?? "closed" };
}

const triggers: readonly EncounterTrigger<State>[] = [
  {
    id: "decode-overhead-marker",
    eventKind: "headMarker",
    postRun: headMarker,
  },
  onCast("scorched-exaltation", { abilityId: "6706", source }, responses.aoe()),
  onCast(
    "darkened-fire",
    { abilityId: "66B9", source },
    callout("firePositions", { severity: "info" }),
  ),
  onCast("heat-of-condemnation", { abilityId: "6700", source }, callout("global.tankTethers")),
  onCast(
    "rotating-plume",
    { abilityId: ["66C0", "66CA"], source },
    callout("rotatingPlume", { severity: "info" }),
  ),
  onCast(
    "outward-plume",
    { abilityId: ["66BE", "66C6"], source },
    callout("outwardPlume", { severity: "info" }),
  ),
  {
    id: "plume-effects",
    eventKind: "ActionEffect",
    match: { abilityId: plumeEffects.keys, source },
    postRun: ({ state, event }) => {
      const alert = plumeEffects.get(event.abilityId);
      const execution = actionExecutionKey(event);
      if (alert === undefined || state.plumeActions.includes(execution)) {
        return {};
      }
      return {
        state: { ...state, plumeActions: [...state.plumeActions, execution] },
        alerts: [alert],
      };
    },
  },
  onCast("right-cinderwing", { abilityId: "6702", source }, responses.goLeft()),
  onCast("left-cinderwing", { abilityId: "6703", source }, responses.goRight()),
  onCast("flare-of-condemnation", { abilityId: "66FB", source }, callout("sidesAndSpread")),
  onCast("spark-of-condemnation", { abilityId: "66FC", source }, callout("middlePairs")),
  ...sunbirdTriggers,
  {
    id: "end-add-phase-start",
    eventKind: "StartsUsing",
    match: { abilityId: "66E4", source },
    updateState: ({ state }) => endAddPhase(state),
  },
  {
    id: "end-add-phase-effect",
    eventKind: "ActionEffect",
    match: { abilityId: "66E4", source },
    updateState: ({ state }) => endAddPhase(state),
  },
  onCast("dead-rebirth", { abilityId: "66E4", source }, responses.bigAoe()),
  onCast("firestorms-of-asphodelos", { abilityId: "66F0", source }, responses.bigAoe()),
  {
    id: "observe-deaths-toll",
    eventKind: "GainsEffect",
    match: { effectId: "ACA" },
    updateState: ({ state }) => ({ ...state, deathsToll: true }),
  },
  {
    id: "personal-deaths-toll",
    eventKind: "GainsEffect",
    match: { effectId: "ACA" },
    condition: (context) => !context.state.deathsTollCalled && isYou(context),
    delayMs: 15500,
    task: { policy: "keepPending" },
    postRun: ({ state, event }) => {
      const assignment = deathsTollAssignments.get(event.count);
      if (assignment === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      return {
        state: { ...state, deathsTollCalled: true },
        alerts: [callout(assignment, { severity: "info" })],
      };
    },
  },
];

export const encounter = defineEncounter({
  id: "ew-raid-p3s",
  zoneId: "3EF",
  initialState: (): State => ({
    markerOffset: null,
    sunbirds: { directions: {}, parents: {} },
    deathsToll: false,
    deathsTollCalled: false,
    plumeActions: [],
  }),
  triggers,
});
