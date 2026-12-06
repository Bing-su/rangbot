import {
  type ActorReference,
  type EncounterTrigger,
  callout,
  direction16,
  direction8,
  directions8,
  headingBearingRadians,
  missingPositionRequest,
  positionEvidence,
  rotate8,
} from "$src/content/api";

type Mark = { name: string; onYou: boolean };
type BrandRole = "dps" | "support" | null;
type BrandMark = { effect: "flare" | "stack"; role: BrandRole };
export type State = {
  markerOffset: number | null;
  ordeal: number;
  ordealImpactDeadlineMs: number | null;
  innerRing: string | null;
  middleRing: string | null;
  rotations: Readonly<Record<string, string>>;
  stackTarget: Mark | null;
  hasFlare: boolean;
  brandMarks: Readonly<Record<string, BrandMark>>;
  firstSafe: "cardinal" | "intercardinal" | null;
  dualfireOnYou: boolean;
  clawNumber: number | null;
  clawCount: number;
};
type RingCapture = { ring: ActorReference | null; round: number };
export const boss = "Rubicante";
const ordealMatch = { abilityId: "80E9", source: boss } as const;
// Match the timeline's default sync allowance around the predicted end of the cast.
const impactAllowanceMs = 2500;
const clockwise = "00020001";
const heading = { maxAgeMs: 1000, required: "heading" } as const;
const queryTiming = { maxAgeMs: 750, timeoutMs: 750 };
const sixthRoundDirections = {
  N: { clockwise: "S", counterclockwise: "W" },
  S: { clockwise: "E", counterclockwise: "N" },
} as const;

const ringIds = {
  id: "ring-identity",
  eventKind: "GainsEffect",
  match: { effectId: "808", count: ["21E", "21F", "220", "221"] },
  postRun: ({ state, event, world }) => {
    const id = world.actor(event.targetId).id;
    if (id === undefined) {
      return {};
    }
    return {
      state: event.count === "221" ? { ...state, middleRing: id } : { ...state, innerRing: id },
    };
  },
} satisfies EncounterTrigger<State>;

const rotation = {
  id: "ring-rotation",
  eventKind: "MapEffect",
  match: { flags: ["00020001", "00200010"], location: ["01", "02", "03"] },
  updateState: ({ state, event }) => ({
    ...state,
    rotations: { ...state.rotations, [event.location]: event.flags },
  }),
} satisfies EncounterTrigger<State>;

const ordealImpact = {
  id: "ordeal-impact",
  eventKind: "ActionExecution",
  match: ordealMatch,
  updateState: ({ nowMs, state }) => {
    const deadline = state.ordealImpactDeadlineMs;
    // An unmatched impact counts the missed cast without replaying its warning.
    const observedCast = deadline !== null && nowMs < deadline;
    return {
      ...state,
      ordeal: observedCast ? state.ordeal : state.ordeal + 1,
      ordealImpactDeadlineMs: null,
      rotations: {},
    };
  },
} satisfies EncounterTrigger<State>;

function firstOrdeal(rotations: State["rotations"]) {
  const inner = rotations["01"];
  if (Object.keys(rotations).length !== 2 || inner === undefined) {
    return undefined;
  }
  return callout("maxMelee", {
    durationMs: 8000,
    values: { dir: inner === clockwise ? "N" : "S" },
  });
}

function ordealAlert(
  round: number,
  rotations: State["rotations"],
  ringHeading: number | undefined,
) {
  const count = Object.keys(rotations).length;
  const middle = rotations["02"];
  if (round === 1) {
    return firstOrdeal(rotations);
  }
  if (ringHeading === undefined) {
    return undefined;
  }
  const bearing = headingBearingRadians(ringHeading);
  const snapped = direction8(bearing);
  const snappedBearing = directions8.indexOf(snapped) * (Math.PI / 4);
  switch (round) {
    case 2:
      return callout(`global.dir${rotate8(snapped, 5)}`, { durationMs: 8000 });
    case 3:
    case 7:
      return callout("maxMeleeShort", {
        durationMs: 8000,
        values: { dir: direction16(snappedBearing + Math.PI / 8) },
      });
    case 4:
    case 8:
      if (count !== 1 || middle === undefined) {
        return undefined;
      }
      return callout(
        `global.dir${direction16(snappedBearing + (Math.PI * (middle === clockwise ? 11 : 5)) / 8)}`,
        {
          durationMs: 8000,
        },
      );
    case 5:
      return callout(`global.dir${rotate8(snapped, 3)}`, { durationMs: 8000 });
    case 6: {
      if (count !== 1 || middle === undefined || (snapped !== "N" && snapped !== "S")) {
        return undefined;
      }
      const turn = middle === clockwise ? "clockwise" : "counterclockwise";
      const direction = sixthRoundDirections[snapped][turn];
      return callout(`global.direction.${direction}`);
    }
    default:
      return undefined;
  }
}

const ordeal = {
  id: "ordeal-of-purgation",
  eventKind: "StartsUsing",
  match: ordealMatch,
  updateState: ({ nowMs, event, state }) => ({
    ...state,
    ordeal: state.ordeal + 1,
    ordealImpactDeadlineMs: nowMs + event.castTimeMs + impactAllowanceMs,
  }),
  capture: ({ state, world }) => {
    const round = state.ordeal;
    const id = round === 4 || round === 8 ? state.middleRing : state.innerRing;
    return { ring: round === 1 ? null : world.actor(id ?? undefined).reference, round };
  },
  guard: ({ state, capture }) => state.ordeal === capture.round,
  request: ({ capture, world }) =>
    missingPositionRequest(world, [capture.ring], heading, queryTiming),
  postRun: ({ state, capture, world, query }) => {
    const position = positionEvidence(world, capture.ring, heading, query);
    const warning = ordealAlert(capture.round, state.rotations, position?.heading);
    return warning === undefined ? { diagnostic: "insufficientEvidence" } : { alerts: [warning] };
  },
} satisfies EncounterTrigger<State, RingCapture>;

export const ordealTriggers = [ringIds, rotation, ordealImpact, ordeal] as const;
