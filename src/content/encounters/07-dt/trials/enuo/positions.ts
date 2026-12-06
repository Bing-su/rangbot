import { type EncounterTriggers, callout, directions8, rotate16, rotate8 } from "$src/content/api";
import {
  type PortalDirection,
  gazePath,
  portalDirection,
} from "$src/content/encounters/07-dt/trials/enuo-geometry";

import type { State } from "./state";

const portalWarning = { severity: "info", durationMs: 6000 } as const;

function portalAdvice(first: PortalDirection, second?: PortalDirection) {
  if (second === undefined) {
    return first === "middle"
      ? callout("awayFromMiddle", portalWarning)
      : callout("awayFromPortal", { ...portalWarning, values: { direction: first } });
  }
  if (first === "middle" && second === "middle") {
    return callout("awayFromMiddleAndOut", portalWarning);
  }
  if (first === "middle" || second === "middle") {
    const direction = first === "middle" ? second : first;
    return callout("awayFromPortalAndOut", { ...portalWarning, values: { direction } });
  }
  if (directions8.indexOf(first) % 4 === directions8.indexOf(second) % 4) {
    const values = { first: rotate8(first, 2), second: rotate8(second, 2) };
    return callout("maxMeleeBetween", { ...portalWarning, values });
  }
  const edge = rotate8(first, 3) === second ? second : first;
  const direction = rotate16(edge, 5);
  return callout("maxMeleeAt", { ...portalWarning, values: { direction } });
}

const positionTriggers = [
  {
    id: "naught-grows",
    eventKind: "StartsUsingExtra",
    match: { id: ["C30D", "C30E"] },
    delayMs: 500,
    task: { key: () => "portals", policy: "keepPending" },
    updateState: ({ state, event }) => {
      const direction = portalDirection(event);
      if (
        state.portals.some(
          (portal) => portal.sourceId === event.sourceId && portal.direction === direction,
        )
      ) {
        return state;
      }
      return { ...state, portals: [...state.portals, { sourceId: event.sourceId, direction }] };
    },
    postRun: ({ state }) => {
      const [first, second] = state.portals;
      const next = { ...state, portals: [] };
      if (first === undefined || state.portals.length > 2) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      return { state: next, alerts: [portalAdvice(first.direction, second?.direction)] };
    },
  },
  {
    id: "gaze-rotation",
    eventKind: "StartsUsing",
    match: { abilityId: ["C31F", "C320"], source: "Enuo" },
    updateState: ({ state, event }) => ({
      ...state,
      rotation: event.abilityId === "C31F" ? "clockwise" : "counterclockwise",
    }),
  },
  {
    id: "gaze-path",
    eventKind: "StartsUsingExtra",
    match: { id: "C321" },
    suppressMs: 30000,
    delayMs: 200,
    postRun: ({ state, event }) => {
      const { first, last } = gazePath(event.heading, state.rotation);
      return {
        alerts: [
          callout("gazePath", {
            severity: "info",
            durationMs: 11300,
            values: { first, last, rotation: state.rotation },
          }),
        ],
      };
    },
  },
] satisfies EncounterTriggers<State>;

export { positionTriggers };
