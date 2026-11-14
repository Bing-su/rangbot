import {
  type Direction16,
  type EncounterTriggers,
  type Point2,
  type RuleContext,
  callout,
  directions16,
  positionEvidence,
} from "$src/content/api";
import { sortBy } from "es-toolkit/compat";

import type { BatRing, State } from "./state";

// Keep one collection through the outer warning's expiry (13.2 s + 3.4 s).
const batCycleMs = 16600;

function batRing(distance: number): BatRing | undefined {
  // Outer bats use a fixed middle warning, so their destination is unused.
  if (distance >= 16) {
    return undefined;
  }
  return distance < 8 ? "inner" : "middle";
}

export function batDestination(actor: Point2 & { heading: number }):
  | {
      ring: BatRing;
      direction: Direction16;
    }
  | undefined {
  const ring = batRing(Math.hypot(actor.x - 100, actor.y - 100));
  if (ring === undefined) {
    return undefined;
  }
  const angle = Math.atan2(actor.x - 100, actor.y - 100);
  let clockwiseHeading = angle - Math.PI / 2;
  if (clockwiseHeading < -Math.PI) {
    clockwiseHeading += Math.PI * 2;
  }
  let difference = Math.abs(clockwiseHeading - actor.heading);
  if (difference > Math.PI * 1.75) {
    difference = Math.abs(difference - Math.PI * 2);
  }
  const movement = { inner: 1.5128, middle: 1.5513 }[ring];
  let endAngle = angle + movement * (difference < Math.PI / 2 ? -1 : 1);
  if (endAngle < -Math.PI) {
    endAngle += Math.PI * 2;
  } else if (endAngle > Math.PI) {
    endAngle -= Math.PI * 2;
  }
  // Preserve cactbot's sixteen-sector rounding, including half-sector boundaries.
  const index = ((Math.round(8 - (8 * endAngle) / Math.PI) % 16) + 16) % 16;
  const direction = directions16[index];
  if (direction === undefined) {
    throw new RangeError("Bat destination requires finite coordinates and heading");
  }
  return { ring, direction };
}

function announceBats(
  { state }: RuleContext<"ActorControlExtra", State>,
  ring: "inner" | "middle",
) {
  const directions = state.bats[ring].flatMap(({ direction }) =>
    direction === null ? [] : [direction],
  );
  const durationMs = ring === "inner" ? 5500 : 3400;
  if (
    directions.length !== state.bats[ring].length ||
    directions.length !== (ring === "inner" ? 2 : 3)
  ) {
    return {
      diagnostic: "insufficientEvidence" as const,
      alerts: [callout("batsUncertain", { severity: "info", durationMs })],
    };
  }
  const sorted = sortBy(directions, [(direction) => directions16.indexOf(direction)]);
  return {
    alerts: [
      callout(ring === "inner" ? "batsInner" : "batsMiddle", {
        severity: "info",
        durationMs,
        values: {
          first: sorted[0] ?? "unknown",
          second: sorted[1] ?? "unknown",
          third: sorted[2] ?? "unknown",
        },
      }),
    ],
  };
}

export const batTriggers = [
  {
    id: "blast-beat-start",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: "11D1" },
    condition: ({ event }) => event.id.startsWith("4"),
    suppressMs: batCycleMs,
    updateState: ({ state }) => ({ ...state, bats: { inner: [], middle: [] } }),
  },
  {
    id: "bat-tracker",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: "11D1" },
    condition: ({ event }) => event.id.startsWith("4"),
    postRun: ({ event, state, world }) => {
      const actor = positionEvidence(world, event.id, { maxAgeMs: 30000, required: "heading" });
      const id = world.actor(event.id).id;
      if (id === undefined || actor === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const destination = batDestination(actor);
      const previousRing = state.bats.inner.some((bat) => bat.actorId === id) ? "inner" : "middle";
      const previous = state.bats[previousRing].find((bat) => bat.actorId === id);
      if (previous !== undefined) {
        if (destination?.ring === previousRing && previous.direction === destination.direction) {
          return {};
        }
        return {
          diagnostic: "insufficientEvidence",
          state: {
            ...state,
            bats: {
              ...state.bats,
              [previousRing]: state.bats[previousRing].map((bat) =>
                bat.actorId === id ? { ...bat, direction: null } : bat,
              ),
            },
          },
        };
      }
      if (destination === undefined) {
        return {};
      }
      const { ring, direction } = destination;
      return {
        state: {
          ...state,
          bats: { ...state.bats, [ring]: [...state.bats[ring], { actorId: id, direction }] },
        },
      };
    },
  },
  {
    id: "blast-beat-inner",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: "11D1" },
    condition: ({ event }) => event.id.startsWith("4"),
    delayMs: 4100,
    suppressMs: batCycleMs,
    postRun: (context) => announceBats(context, "inner"),
  },
  {
    id: "blast-beat-middle",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: "11D1" },
    condition: ({ event }) => event.id.startsWith("4"),
    delayMs: 9700,
    suppressMs: batCycleMs,
    postRun: (context) => announceBats(context, "middle"),
  },
  {
    id: "blast-beat-outer",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: "11D1" },
    condition: ({ event }) => event.id.startsWith("4"),
    delayMs: 13200,
    suppressMs: batCycleMs,
    alert: callout("goMiddle", { durationMs: 3400 }),
  },
] satisfies EncounterTriggers<State>;
