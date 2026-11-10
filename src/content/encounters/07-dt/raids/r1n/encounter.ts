import type { EncounterDefinition } from "$src/content/authoring";
import { callout, isYou, responses } from "$src/content/global/responses";

type State = { positions: Record<string, { x: number; y: number }> };

// The source's two delayed Mouser handlers form one decision on the latest observed position.
export const encounter = {
  id: "dt-raid-r1n",
  zoneId: "4C9",
  initialState: (): State => ({ positions: {} }),
  triggers: [
    {
      id: "actor-positions",
      eventKind: "ActorSetPos",
      condition: ({ event }) => /^4[0-9A-F]{7}$/i.test(event.id),
      updateState: ({ event, state }) => ({
        positions: { ...state.positions, [event.id.toUpperCase()]: { x: event.x, y: event.y } },
      }),
    },
    {
      id: "mouser",
      eventKind: "StartsUsing",
      match: { abilityId: "996B" },
      delayMs: 200,

      postRun: ({ event, state }) => {
        const position = state.positions[event.sourceId.toUpperCase()];
        if (position === undefined || Math.abs(position.y - 105) >= 1) {
          return { diagnostic: "insufficientEvidence" };
        }
        if (Math.abs(position.x - 95) < 1) {
          return { alerts: [callout("mouserStay", { severity: "info", durationMs: 11000 })] };
        }
        if (Math.abs(position.x - 105) < 1) {
          return { alerts: [callout("mouserReturn", { severity: "info", durationMs: 11000 })] };
        }
        return { diagnostic: "insufficientEvidence" };
      },
    },
    {
      id: "paw-left-right",
      eventKind: "StartsUsing",
      match: { abilityId: "9309", source: "Black Cat" },
      response: responses.leftThenRight({ durationMs: 9500 }),
    },
    {
      id: "paw-right-left",
      eventKind: "StartsUsing",
      match: { abilityId: "930C", source: "Black Cat" },
      response: responses.rightThenLeft({ durationMs: 9500 }),
    },
    {
      id: "crossing",
      eventKind: "StartsUsingExtra",
      match: { id: "9311" },
      suppressMs: 5000,

      postRun: ({ event }) => ({
        alerts: [
          callout(
            Math.round(4 - (4 * event.heading) / Math.PI) % 2 === 0
              ? "intercardsCards"
              : "cardsIntercards",
            { severity: "info" },
          ),
        ],
      }),
    },
    {
      id: "elevate",
      eventKind: "StartsUsing",
      match: { abilityId: "9317", source: ["Black Cat", "Copy Cat"] },
      condition: isYou,
      alert: callout("uncrackedTile", { severity: "info" }),
    },
    {
      id: "bloody-scratch",
      eventKind: "StartsUsing",
      match: { abilityId: "9340", source: "Black Cat" },
      response: responses.aoe({ severity: "info" }),
    },
    {
      id: "biscuit-maker",
      eventKind: "StartsUsing",
      match: { abilityId: "934A", source: "Black Cat" },
      response: responses.tankBuster(),
    },
    {
      id: "stack",
      eventKind: "StartsUsing",
      match: { abilityId: ["933C", "9319"], source: "Black Cat" },
      response: responses.stack(),
    },
    {
      id: "leaping-west-west-east",
      eventKind: "StartsUsing",
      match: { abilityId: "931F", source: "Black Cat" },
      alert: callout("leapingWestWestEast", { severity: "info", durationMs: 10500 }),
    },
    {
      id: "leaping-west-east-west",
      eventKind: "StartsUsing",
      match: { abilityId: "9320", source: "Black Cat" },
      alert: callout("leapingWestEastWest", { severity: "info", durationMs: 10500 }),
    },
    {
      id: "leaping-east-west-east",
      eventKind: "StartsUsing",
      match: { abilityId: "9321", source: "Black Cat" },
      alert: callout("leapingEastWestEast", { severity: "info", durationMs: 10500 }),
    },
    {
      id: "leaping-east-east-west",
      eventKind: "StartsUsing",
      match: { abilityId: "9322", source: "Black Cat" },
      alert: callout("leapingEastEastWest", { severity: "info", durationMs: 10500 }),
    },
    {
      id: "shockwave",
      eventKind: "StartsUsing",
      match: { abilityId: "931D", source: "Black Cat" },
      response: responses.knockback(),
    },
  ],
} satisfies EncounterDefinition<State>;
