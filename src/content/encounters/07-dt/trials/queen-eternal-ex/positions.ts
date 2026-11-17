import {
  type ActorReference,
  type EncounterTrigger,
  type RuleContext,
  bearingRadians,
  callout,
  isYou,
  missingPositionRequest,
  positionEvidence,
} from "$src/content/api";

import { type Coronation, type Laser, type LaserLink, type State, emptyCoronation } from "./state";

type World = RuleContext["world"];
type IceCapture = { actor: ActorReference | null };

const center = { x: 100, y: 100 };
const sides = ["north", "east", "south", "west"] as const;
const laserAge = { maxAgeMs: 15000 };
const iceEvidence = { maxAgeMs: 2500 };
const iceQueryTiming = { maxAgeMs: 1000, timeoutMs: 750 };

function laserPosition(coronation: Coronation, link: LaserLink, world: World) {
  const { id, generation } = link.target;
  const actor = world.actor(id);
  if (!actor.matchesReference(link.target)) {
    return undefined;
  }
  return (
    positionEvidence(world, id, { ...laserAge, generation }) ??
    coronation.samples.find(
      (sample) => sample.actor.id === id && actor.matchesReference(sample.actor),
    )
  );
}

function laserAssignments(coronation: Coronation, world: World) {
  return coronation.links.flatMap((link) => {
    const point = laserPosition(coronation, link, world);
    const bearing = point === undefined ? undefined : bearingRadians(center, point);
    if (bearing === undefined) {
      return [];
    }
    const index = (Math.round((bearing * 2) / Math.PI) + 4) % 4;
    const laser = sides[index];
    const side = sides[(index + link.offset + 4) % 4];
    return laser === undefined || side === undefined
      ? []
      : [{ sourceId: link.sourceId, name: link.name, laser, side }];
  });
}

function coronationDecision(state: State, world: World) {
  const { coronation } = state;
  if (coronation.announced || coronation.links.length !== 8) {
    return { state };
  }
  const assignments = laserAssignments(coronation, world);
  const personal = assignments.find(({ sourceId }) => world.player.matches(sourceId));
  const partner = assignments.find(
    (assignment) => assignment !== personal && assignment.laser === personal?.laser,
  );
  if (
    (assignments.length < 8 || personal === undefined || partner === undefined) &&
    coronation.scanning
  ) {
    return { state };
  }
  const next = { ...state, coronation: { ...coronation, announced: true } };
  if (
    assignments.length < 8 ||
    personal === undefined ||
    partner === undefined ||
    partner.name === ""
  ) {
    return { state: next, alerts: [callout("laserUnknown", { severity: "info" })] };
  }
  return {
    state: next,
    alerts: [
      callout("laserAssignment", {
        severity: "info",
        values: { laser: personal.laser, side: personal.side, partner: partner.name },
      }),
    ],
  };
}

const coronationScan = {
  id: "coronation-scan",
  eventKind: "StartsUsing",
  match: { abilityId: "A013", source: "Queen Eternal" },
  updateState: ({ state }) => ({ ...state, coronation: emptyCoronation(true) }),
  task: { key: () => "coronation", policy: "replace" },
  request: () => ({ bnpcId: 18043, maxAgeMs: 1500, timeoutMs: 1200 }),
  postRun: ({ world, state, query }) => {
    const samples: Laser[] = [];
    if (query?.kind === "positions" && query.positions.length === 4) {
      for (const sample of query.positions) {
        const actor = world.actor(sample.actorId).reference;
        if (actor !== null) {
          samples.push({ actor, x: sample.x, y: sample.y });
        }
      }
    }
    return coronationDecision(
      {
        ...state,
        coronation: { ...state.coronation, scanning: false, samples },
      },
      world,
    );
  },
} satisfies EncounterTrigger<State>;

const coronationTether = {
  id: "coronation-tether",
  eventKind: "Tether",
  match: { id: ["010E", "010F"] },
  postRun: ({ world, state, event }) => {
    const { coronation } = state;
    const sourceId = world.actor(event.sourceId).id;
    const target = world.actor(event.targetId).reference;
    if (
      sourceId === undefined ||
      target === null ||
      coronation.links.some((link) => link.sourceId === sourceId)
    ) {
      return {};
    }
    const link: LaserLink = {
      sourceId,
      target,
      name: event.source,
      offset: event.id === "010E" ? -1 : 1,
    };
    return coronationDecision(
      {
        ...state,
        coronation: { ...coronation, links: [...coronation.links, link] },
      },
      world,
    );
  },
} satisfies EncounterTrigger<State>;

const iceTether = {
  id: "ice-pillar-tether",
  eventKind: "Tether",
  match: { id: "0039" },
  condition: isYou,
  capture: ({ world, event }) => ({ actor: world.actor(event.sourceId).reference }),
  guard: ({ world, capture }) =>
    capture.actor === null || world.actor(capture.actor.id).matchesReference(capture.actor),
  request: ({ world, capture }) =>
    capture.actor === null
      ? undefined
      : missingPositionRequest(world, [capture.actor], iceEvidence, iceQueryTiming),
  postRun: ({ capture, world, query }) => {
    const actor = capture.actor;
    const point =
      actor === null
        ? undefined
        : positionEvidence(
            world,
            actor.id,
            { ...iceEvidence, generation: actor.generation },
            query,
          );
    if (point === undefined) {
      return { alerts: [callout("iceTetherUnknown", { severity: "info" })] };
    }
    return {
      alerts: [callout(point.x < 100 ? "iceTetherEast" : "iceTetherWest", { severity: "info" })],
    };
  },
} satisfies EncounterTrigger<State, IceCapture>;

export { coronationScan, coronationTether, iceTether };
