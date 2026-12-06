import {
  type ActorReference,
  type EncounterTrigger,
  type Point2,
  callout,
  hasCoordinate,
  missingPositionRequest,
  positionEvidence,
} from "$src/content/api";

import { type Cardinal, type SigilCast, type ZodiarkState, zodiark } from "./state";

const greenBeam = "67E4";
const redBox = "67E5";
const blueCone = "67E6";
const sigilSpells = [greenBeam, redBox, blueCone] as const;
const portalPosition = { maxAgeMs: 1500 };
const portalQuery = { maxAgeMs: 750, timeoutMs: 750 };
const opposite = { N: "S", E: "W", S: "N", W: "E" } as const;

function portalSide({ x, y }: Point2): Cardinal | undefined {
  if (x < 100) {
    return "W";
  }
  if (x > 100) {
    return "E";
  }
  if (y < 100) {
    return "N";
  }
  if (y > 100) {
    return "S";
  }
  return undefined;
}

const portalTether = {
  id: "portal-tether",
  eventKind: "Tether",
  match: { id: ["00A4", "00AB"], source: zodiark },
  updateState: ({ state }) => ({
    ...state,
    lastSigilDir: null,
    portalRevision: state.portalRevision + 1,
  }),
  capture: ({ state, event, world }) => ({
    revision: state.portalRevision,
    actor: world.actor(event.targetId).reference,
  }),
  guard: ({ state, capture }) => state.portalRevision === capture.revision,
  request: ({ capture, world }) =>
    missingPositionRequest(world, [capture.actor], portalPosition, portalQuery),
  postRun: ({ state, capture, event, world, query }) => {
    const position = positionEvidence(world, capture.actor, portalPosition, query);
    const side = position === undefined ? undefined : portalSide(position);
    if (side === undefined) {
      return { diagnostic: "insufficientEvidence" };
    }
    if (event.id === "00A4") {
      return {
        state: { ...state, lastSigilDir: side },
        alerts: [callout("sigilCone", { values: { dir: side } })],
      };
    }
    return {
      state: { ...state, lastSigilDir: opposite[side] },
      alerts: [callout(`global.direction.${opposite[side]}`)],
    };
  },
} satisfies EncounterTrigger<ZodiarkState, { revision: number; actor: ActorReference | null }>;

function isCenterSigil({ x }: SigilCast) {
  return x > 90 && x < 110;
}

function singleSigil(sigil: SigilCast) {
  switch (sigil.abilityId) {
    case greenBeam:
      return isCenterSigil(sigil) ? "laserSides" : "unresolved";
    case redBox:
      return "global.direction.S";
    case blueCone:
      return "global.direction.N";
    default:
      return undefined;
  }
}

function threeSigils(abilityId: string | undefined) {
  switch (abilityId) {
    case greenBeam:
      return "frontSides";
    case redBox:
      return "backMiddle";
    case blueCone:
      return "frontMiddle";
    case undefined:
    default:
      return undefined;
  }
}

function sigilBatch(state: Readonly<ZodiarkState>) {
  const group = state.frontSigils;
  const first = group[0];
  // The next green ray can begin casting before the first ray resolves.
  if (first === undefined || (state.firstLaser !== null && first.abilityId === greenBeam)) {
    return undefined;
  }
  if (group.length === 1) {
    return singleSigil(first);
  }
  if (group.length === 2 && group.every(({ abilityId }) => abilityId === greenBeam)) {
    return "laserMiddle";
  }
  if (group.length === 3) {
    return threeSigils(group.find(isCenterSigil)?.abilityId);
  }
  return undefined;
}

const sigilCastRules = [
  {
    id: "front-sigil-collect",
    eventKind: "StartsUsing",
    match: { abilityId: sigilSpells, source: "Arcane Sigil" },
    updateState: ({ state, event, world }) => {
      const { x, y } = event;
      const actorId = world.actor(event.sourceId).id;
      if (
        actorId === undefined ||
        !hasCoordinate(x) ||
        !hasCoordinate(y) ||
        y >= 100 ||
        state.frontSigils.some((sigil) => sigil.actorId === actorId)
      ) {
        return state;
      }
      return {
        ...state,
        frontSigils: [...state.frontSigils, { actorId, x, abilityId: event.abilityId }],
      };
    },
  },
  {
    id: "front-sigil-resolve",
    eventKind: "StartsUsing",
    match: { abilityId: sigilSpells, source: "Arcane Sigil" },
    delayMs: 200,
    suppressMs: 500,
    postRun: ({ state }) => {
      const message = sigilBatch(state);
      let firstLaser = state.firstLaser;
      if (message === "laserSides" || message === "laserMiddle" || message === "unresolved") {
        firstLaser = message;
      }
      return {
        state: { ...state, frontSigils: [], firstLaser },
        alerts:
          message === undefined || message === "unresolved"
            ? []
            : [callout(message, { durationMs: 4000 })],
      };
    },
  },
  {
    id: "green-laser-second",
    eventKind: "ActionEffect",
    match: { abilityId: greenBeam, source: "Arcane Sigil" },
    condition: ({ state }) => state.firstLaser !== null,
    suppressMs: 1000,
    postRun: ({ state }) => ({
      state: { ...state, firstLaser: null },
      alerts:
        state.firstLaser === "laserSides" || state.firstLaser === "laserMiddle"
          ? [callout(state.firstLaser === "laserSides" ? "laserMiddle" : "laserSides")]
          : [],
    }),
  },
] satisfies readonly EncounterTrigger<ZodiarkState>[];

export const sigilTriggers = [portalTether, ...sigilCastRules] as const;
