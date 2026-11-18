import {
  type EncounterTrigger,
  type EncounterTriggers,
  type RuleContext,
  bearingRadians,
  beforeCastEnds,
  callout,
  direction8,
  responses,
  rotate8,
} from "$src/content/api";
import type { State } from "$src/content/encounters/07-dt/eureka/occult-crescent-south-horn/state";
import type { PositionOutcome } from "$src/engine/input/position-query";

import { starsCenter } from "./ooze";

const tetherEvidenceAgeMs = 750;
type SnowballTether = RuleContext<"Tether", State>;
type TetherSnapshot = { complete: boolean; personal: boolean };

function ownerPosition({ world, event }: SnowballTether, query?: PositionOutcome) {
  const sampled =
    query?.kind === "positions"
      ? query.positions.find(({ actorId }) => world.actor(event.sourceId).matches(actorId))
      : undefined;
  if (sampled !== undefined) {
    return sampled;
  }
  const observed = world.actorPosition(event.sourceId, { maxAgeMs: tetherEvidenceAgeMs });
  return observed.kind === "available" ? observed.observation.event : undefined;
}

const avalaunchTether = {
  id: "dead-stars-avalaunch-tethers",
  eventKind: "Tether",
  match: { id: "00F6" },
  condition: ({ state, event }) =>
    state.starsSnowballs.length < 2 &&
    !state.starsSnowballs.some(({ source }) => source === event.sourceId),
  updateState: ({ state, event }) => ({
    ...state,
    starsSnowballs: [...state.starsSnowballs, { source: event.sourceId, target: event.targetId }],
  }),
  capture: ({ state, world, event }) => ({
    complete: state.starsSnowballs.length === 2,
    personal: world.player.matches(event.targetId),
  }),
  request: (context) => {
    if (!context.capture.personal || ownerPosition(context) !== undefined) {
      return undefined;
    }
    return {
      actorIds: [context.event.sourceId],
      maxAgeMs: tetherEvidenceAgeMs,
      timeoutMs: tetherEvidenceAgeMs,
    };
  },
  postRun: (context) => {
    const { capture, query, world, state } = context;
    if (capture.personal) {
      const position = ownerPosition(context, query);
      const bearing = position === undefined ? undefined : bearingRadians(starsCenter, position);
      const alert =
        bearing === undefined
          ? callout("snowballKnockback")
          : callout("snowballPersonalKnockback", {
              severity: "alarm",
              values: { direction: rotate8(direction8(bearing), 4) },
            });
      return { alerts: [alert] };
    }
    if (
      !capture.complete ||
      state.starsSnowballs.some(({ target }) => world.player.matches(target))
    ) {
      return undefined;
    }
    return { alerts: [callout("snowballKnockback")] };
  },
} satisfies EncounterTrigger<State, TetherSnapshot>;

export const starsSnowballTriggers = [
  {
    id: "dead-stars-icebound-start",
    eventKind: "StartsUsing",
    match: { source: "Nereid", abilityId: "A636" },
    updateState: ({ state }) => ({ ...state, starsSnowballs: [] }),
  },
  {
    id: "dead-stars-snowball-flight-positions",
    eventKind: "StartsUsing",
    match: { source: "Nereid", abilityId: "A5CE" },
    alert: callout("snowballWildCharge", { severity: "info" }),
  },
  {
    id: "dead-stars-snowball-flight-knockback",
    eventKind: "StartsUsing",
    match: { source: "Nereid", abilityId: "A5CE" },
    delayMs: beforeCastEnds(700),
    response: responses.knockback(),
  },
  avalaunchTether,
] satisfies EncounterTriggers<State>;
