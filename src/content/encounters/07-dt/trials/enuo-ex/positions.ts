import {
  type EncounterTriggers,
  type RuleContext,
  bearingRadians,
  callout,
  direction16,
  direction8,
  directions8,
  headingBearingRadians,
  rotate16,
  rotate8,
} from "$src/content/api";
import { portalDirection } from "$src/content/encounters/07-dt/trials/enuo-geometry";

import type { Passage, Portal, State } from "./state";

const center = { x: 100, y: 100 };
const info = { severity: "info" } as const;

function portalWarning({ state }: RuleContext<"StartsUsingExtra", State>) {
  const next = { ...state, portals: [] };
  const [first, second] = state.portals;
  if (first === undefined || state.portals.length > 2) {
    return { state: next, diagnostic: "insufficientEvidence" as const };
  }
  const options = { ...info, durationMs: 6000 };
  const values = { direction: first.direction, stack: state.stack };
  if (second === undefined) {
    const key = first.shape === "donut" ? "portalUnder" : "portalAway";
    return { state: next, alerts: [callout(key, { ...options, values })] };
  }
  const middle = state.portals.find(({ direction }) => direction === "middle");
  const side = state.portals.find(({ direction }) => direction !== "middle");
  if (middle === undefined || side === undefined) {
    return { state: next, diagnostic: "insufficientEvidence" as const };
  }
  const key = middle.shape === "donut" ? "underBoss" : "underPortal";
  return {
    state: next,
    alerts: [callout(key, { ...options, values: { ...values, direction: side.direction } })],
  };
}

function samePassage(first: Passage, second: Passage) {
  return (
    first.sourceId === second.sourceId &&
    first.ability === second.ability &&
    first.x === second.x &&
    first.y === second.y &&
    first.heading === second.heading
  );
}

function passageAdvice(big: readonly Passage[]) {
  const [firstBig] = big;
  if (firstBig === undefined) {
    return callout("getMiddle", info);
  }
  if (big.length === 2) {
    const cone = direction8(headingBearingRadians(firstBig.heading));
    const key = directions8.indexOf(cone) % 2 === 0 ? "intercardinalSafe" : "global.cardinals";
    return callout(key, info);
  }
  const bearing = bearingRadians(center, firstBig);
  if (bearing === undefined) {
    return undefined;
  }
  const danger = direction8(bearing);
  const first = rotate8(danger, 2);
  const second = rotate8(danger, 6);
  const values =
    directions8.indexOf(first) < directions8.indexOf(second)
      ? { first, second }
      : { first: second, second: first };
  return callout("passageSafe", { ...info, values });
}

function passageWarning({ state, event, nowMs }: RuleContext<"StartsUsingExtra", State>) {
  const { sourceId, id: ability, x, y, heading } = event;
  const line = { sourceId, ability, x, y, heading, atMs: nowMs };
  // Each volley arrives together. The closest separate volleys in the source are 11.3s apart.
  const firstAt = state.passages[0]?.atMs ?? nowMs;
  const currentVolley = nowMs - firstAt < 5000 ? state.passages : [];
  if (currentVolley.some((previous) => samePassage(previous, line))) {
    return {};
  }
  const passages = [...currentVolley, line];
  const big = passages.filter((sample) => sample.ability === "C341");
  if (passages.length + big.length < 4) {
    return { state: { ...state, passages } };
  }
  const next = { ...state, passages: [] };
  const alert = passageAdvice(big);
  return alert === undefined
    ? { state: next, diagnostic: "insufficientEvidence" as const }
    : { state: next, alerts: [alert] };
}

const positionTriggers = [
  {
    id: "return-to-nothing",
    eventKind: "headMarker",
    match: { markerId: ["02BD", "02BE"] },
    updateState: ({ state, event }) => ({
      ...state,
      stack: event.markerId === "02BD" ? "healers" : "party",
    }),
  },
  {
    id: "naught-grows",
    eventKind: "StartsUsingExtra",
    match: { id: ["C339", "C33A", "C33B", "C33C"] },
    delayMs: 500,
    task: { key: () => "portals", policy: "once" },
    updateState: ({ state, event }) => {
      const portal: Portal = {
        sourceId: event.sourceId,
        direction: portalDirection(event),
        shape: event.id === "C339" || event.id === "C33B" ? "circle" : "donut",
      };
      const duplicate = state.portals.some(
        ({ sourceId, direction, shape }) =>
          sourceId === portal.sourceId && direction === portal.direction && shape === portal.shape,
      );
      return duplicate ? state : { ...state, portals: [...state.portals, portal] };
    },
    postRun: portalWarning,
  },
  {
    id: "silent-torrent",
    eventKind: "StartsUsingExtra",
    match: { id: "C34B" },
    postRun: ({ event }) => {
      const bearing = bearingRadians(center, event);
      if (bearing === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const direction = rotate16(direction16(bearing), 9);
      return { alerts: [callout("torrentSafe", { ...info, values: { direction } })] };
    },
  },
  {
    id: "passage-of-naught",
    eventKind: "StartsUsingExtra",
    match: { id: ["C341", "C342", "C343"] },
    postRun: passageWarning,
  },
] satisfies EncounterTriggers<State>;

export { positionTriggers };
