import { type EncounterTriggers, callout } from "$src/content/api";

type Flank = "left" | "right";
type WingOrder = { first: Flank | null; second: Flank | null; third: Flank | null };
export type State = {
  openingOriginMs: number | null;
  finalSuperchainCount: number | null;
  pendingSuperchainImpactMs: number | null;
  wings: WingOrder;
};

export const emptyWings = (): WingOrder => ({ first: null, second: null, third: null });

const markerPlan = [
  { markerId: "01A5", order: "first", safe: "right" },
  { markerId: "01A6", order: "first", safe: "left" },
  { markerId: "01A7", order: "second", safe: "right" },
  { markerId: "01A8", order: "second", safe: "left" },
  { markerId: "01B1", order: "third", safe: "right" },
  { markerId: "01B2", order: "third", safe: "left" },
] as const;
const [firstMarker, ...otherMarkers] = markerPlan;

function flankCallout(safe: Flank, durationMs = 3000) {
  return callout(safe === "left" ? "leftFlank" : "rightFlank", { durationMs });
}

export const wingTriggers = [
  {
    id: "clear-wings",
    eventKind: "StartsUsing",
    match: { abilityId: ["82C1", "82C2"], source: "Athena" },
    updateState: ({ state }) => ({ ...state, wings: emptyWings() }),
  },
  {
    id: "collect-wings",
    eventKind: "headMarker",
    match: { markerId: [firstMarker.markerId, ...otherMarkers.map(({ markerId }) => markerId)] },
    postRun: ({ event, state }) => {
      const marker = markerPlan.find(({ markerId }) => markerId === event.markerId);
      if (marker === undefined || state.wings[marker.order] !== null) {
        return {};
      }
      const wings = { ...state.wings, [marker.order]: marker.safe };
      const { first, second, third } = wings;
      const alerts = [];
      if (first !== null && second !== null && third !== null) {
        alerts.push(
          callout("threeWings", {
            severity: "info",
            durationMs: 5500,
            values: { first, second, third },
          }),
        );
      }
      if (marker.order === "first") {
        alerts.push(flankCallout(marker.safe, 7000));
      }
      return { state: { ...state, wings }, alerts };
    },
  },
  {
    id: "second-wing",
    eventKind: "ActionEffect",
    match: { abilityId: ["82C1", "82C2"], source: "Athena" },
    suppressMs: 5000,
    postRun: ({ state }) => {
      const safe = state.wings.second;
      return safe === null ? {} : { alerts: [flankCallout(safe)] };
    },
  },
  {
    id: "third-wing",
    eventKind: "ActionEffect",
    match: { abilityId: ["82C3", "82C4"], source: "Athena" },
    suppressMs: 5000,
    postRun: ({ state }) => {
      const safe = state.wings.third;
      return safe === null ? {} : { alerts: [flankCallout(safe)] };
    },
  },
  {
    id: "complete-wings",
    eventKind: "ActionEffect",
    match: { abilityId: ["82C5", "82C6"], source: "Athena" },
    updateState: ({ state }) => ({ ...state, wings: emptyWings() }),
  },
] satisfies EncounterTriggers<State>;
