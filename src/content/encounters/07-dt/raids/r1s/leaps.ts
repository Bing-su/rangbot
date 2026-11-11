import type { EncounterTriggers } from "$src/content/authoring";
import { callout } from "$src/content/global/responses";

type Side = "east" | "west";
type Half = "north" | "south";
type Leap = { side: Side; half: Half | null; resolved: boolean };

export type State = {
  pawprint: { id: string; name: string } | null;
  paw: (Leap & { outsideFirst: boolean }) | null;
  crossing: Leap | null;
};

function landingSide(side: Side, half: Half): Side {
  if (half === "south") {
    return side;
  }
  return side === "west" ? "east" : "west";
}

export const leaps = [
  {
    id: "leaping-one-two-paw",
    eventKind: "StartsUsing",
    match: { abilityId: ["944D", "944E", "944F", "9450"], source: "Black Cat" },
    postRun: ({ event, state }) => {
      const { abilityId } = event;
      const side = abilityId === "944D" || abilityId === "944E" ? "west" : "east";
      const outsideFirst = abilityId === "944D" || abilityId === "9450";
      return {
        state: {
          ...state,
          paw: {
            half: state.paw?.half ?? null,
            resolved: state.paw?.resolved ?? false,
            side,
            outsideFirst,
          },
        },
        alerts: [
          callout(outsideFirst ? "outsideInside" : "insideOutside", {
            severity: "info",
            values: { direction: side === "west" ? "W" : "E" },
          }),
        ],
      };
    },
  },
  {
    id: "leaping-quadruple-crossing",
    eventKind: "StartsUsing",
    match: { abilityId: ["9457", "982F"], source: "Black Cat" },
    condition: ({ state }) => state.paw !== null,
    updateState: ({ event, state }) => ({
      ...state,
      crossing: {
        half: state.crossing?.half ?? null,
        resolved: state.crossing?.resolved ?? false,
        side: event.abilityId === "9457" ? "west" : "east",
      },
    }),
    alert: callout("proximity", { severity: "info" }),
  },
  {
    id: "soulshade-leaps",
    eventKind: "Tether",
    match: { id: "0066" },
    postRun: ({ event, state, world }) => {
      // The first Soulshade can wait over a minute before its stored leap resolves.
      const sample = world.actorPosition(event.sourceId, { maxAgeMs: 90000 });
      if (sample.kind !== "available") {
        return { diagnostic: "insufficientEvidence" };
      }
      const half = sample.observation.event.y < 100 ? "north" : "south";
      const { paw, crossing } = state;
      if (paw !== null && paw.half === null) {
        return { state: { ...state, paw: { ...paw, half } } };
      }
      if (crossing !== null && crossing.half === null) {
        return { state: { ...state, crossing: { ...crossing, half } } };
      }
      if (paw === null || crossing === null || paw.half === null || crossing.half === null) {
        return {};
      }
      if (!paw.resolved && paw.half === half) {
        const side = landingSide(paw.side, half);
        return {
          state: { ...state, paw: { ...paw, resolved: true } },
          alerts: [
            callout(paw.outsideFirst ? "clonePawOutsideFirst" : "clonePawInsideFirst", {
              severity: "info",
              values: { direction: side === "west" ? "W" : "E" },
            }),
          ],
        };
      }
      if (!crossing.resolved && crossing.half === half) {
        const side = landingSide(crossing.side, half);
        return {
          state: { ...state, crossing: { ...crossing, resolved: true } },
          alerts: [
            callout("cloneCrossing", {
              severity: "info",
              values: { direction: side === "west" ? "W" : "E" },
            }),
          ],
        };
      }
      return {};
    },
  },
] satisfies EncounterTriggers<State>;
