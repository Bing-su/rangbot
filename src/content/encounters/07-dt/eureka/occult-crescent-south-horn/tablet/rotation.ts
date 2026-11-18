import {
  type EncounterTrigger,
  type RuleContext,
  callout,
  headingBearingRadians,
} from "$src/content/api";
import { readSouthHornOptions } from "$src/content/encounters/07-dt/eureka/occult-crescent-south-horn/settings";
import type { State } from "$src/content/encounters/07-dt/eureka/occult-crescent-south-horn/state";

import { platform, tablet } from "./positions";
import type { Platform } from "./state";

const rotationEvidenceAgeMs = 750;

function facingPlatform(heading: number): Platform | null {
  const quarterTurn = Math.round(headingBearingRadians(heading) / (Math.PI / 2)) % 4;
  if (quarterTurn === 0) {
    return "N";
  }
  return quarterTurn === 2 ? "S" : null;
}

function presentRotation({ event, world }: RuleContext<"StartsUsing", State>) {
  const playerId = world.player.id;
  const player =
    playerId === undefined
      ? undefined
      : world.actorPosition(playerId, { maxAgeMs: rotationEvidenceAgeMs });
  const boss = world.actorPosition(event.sourceId, { maxAgeMs: rotationEvidenceAgeMs });
  const y = player?.kind === "available" ? player.observation.event.y : undefined;
  const observedHeading = boss.kind === "available" ? boss.observation.event.heading : undefined;
  const heading = typeof event.heading === "number" ? event.heading : observedHeading;
  return { playerId, y, heading };
}

const rotationCalls = {
  A301: {
    turn: "global.goLeft",
    early: "leftThenBehind",
    behind: "leftBehind",
    around: "rightAround",
  },
  A302: {
    turn: "global.goRight",
    early: "rightThenBehind",
    behind: "rightBehind",
    around: "leftAround",
  },
} as const;

function isFront(y: number | undefined, heading: number | undefined): boolean {
  if (y === undefined || heading === undefined) {
    return false;
  }
  const playerSide = platform(y);
  return playerSide !== null && playerSide === facingPlatform(heading);
}

export const tabletRotation = {
  id: "tablet-rotation",
  eventKind: "StartsUsing",
  match: { source: tablet, abilityId: ["A301", "A302"] },
  capture: ({ state }) => ({ rotation: state.tablet.rotation }),
  updateState: ({ state }) => ({
    ...state,
    tablet: {
      ...state.tablet,
      rotation: state.tablet.rotation === null ? null : state.tablet.rotation + 1,
    },
  }),
  task: { key: () => "rotation", policy: "replace" },
  request: (context) => {
    const { capture, event } = context;
    if (capture.rotation === null || capture.rotation % 2 === 0) {
      return undefined;
    }
    const { playerId, y, heading } = presentRotation(context);
    if (playerId === undefined || (y !== undefined && heading !== undefined)) {
      return undefined;
    }
    return {
      actorIds: heading === undefined ? [playerId, event.sourceId] : [playerId],
      maxAgeMs: rotationEvidenceAgeMs,
      timeoutMs: rotationEvidenceAgeMs,
    };
  },
  postRun: (context) => {
    const { capture, event, state, query, world } = context;
    const calls = event.abilityId === "A301" ? rotationCalls.A301 : rotationCalls.A302;
    if (capture.rotation === null) {
      return { alerts: [callout(calls.turn)] };
    }
    const optimized =
      readSouthHornOptions(context.context.options).demonTabletRotation === "optimization";
    if (capture.rotation % 2 === 0) {
      const key = state.tablet.frontAtRotation && optimized ? calls.around : calls.behind;
      return { alerts: [callout(key)] };
    }
    const observed = presentRotation(context);
    const positions = query?.kind === "positions" ? query.positions : [];
    const y = positions.find(({ actorId }) => world.player.matches(actorId))?.y ?? observed.y;
    const heading =
      observed.heading ??
      positions.find(({ actorId }) => world.actor(event.sourceId).matches(actorId))?.heading;
    const front = isFront(y, heading);
    return {
      state: { ...state, tablet: { ...state.tablet, frontAtRotation: front } },
      alerts: [callout(front && !optimized ? calls.early : calls.turn)],
    };
  },
} satisfies EncounterTrigger<State, { rotation: number | null }>;
