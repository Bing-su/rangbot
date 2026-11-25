import { type EncounterDefinition, defineEncounter } from "$src/content/api";
import { bearingRadians, direction8, directions8 } from "$src/content/geometry";
import { callout } from "$src/content/global/responses";
import { memoryNpcId, memoryPosition, readMemoryField } from "$src/content/memory";
import type { LogEvent } from "$src/engine/log/log-event";

import { reactions } from "./reactions";

type Direction = "NW" | "N" | "NE" | "SE" | "S" | "SW";
type Card = { id: string; number: number };
type State = {
  cards: Partial<Record<Direction, Card>>;
  conflicting: boolean;
  drawn: string[];
  safe: Direction[];
  pattern: "two" | "three" | "unknown";
  index: number;
};

const directions: readonly Direction[] = ["NW", "N", "NE", "SE", "S", "SW"],
  cardNumbers = new Map<string, number>([
    ["43EE", 1],
    ["43EF", 2],
    ["43F0", 3],
    ["43F1", 4],
    ["43F2", 5],
    ["43F3", 6],
  ]),
  firstDraw = new Map<string, number>([
    ["970A", 1],
    ["970B", 2],
    ["970C", 3],
    ["970D", 4],
    ["970E", 5],
    ["970F", 6],
  ]),
  laterDraw = new Map<string, number>([
    ["9710", 1],
    ["9711", 2],
    ["9712", 3],
    ["9713", 4],
    ["9714", 5],
    ["9715", 6],
  ]),
  threeCard = new Map<string, readonly Direction[]>([
    ["970A", ["SE", "SW", "N"]],
    ["970B", ["N", "SE", "SW"]],
    ["970C", ["NW", "NE", "S"]],
    ["970D", ["NE", "S", "NW"]],
    ["970E", ["SW", "N", "SE"]],
    ["970F", ["S", "NW", "NE"]],
  ]),
  readCard = (event: Extract<LogEvent, { kind: "CombatantMemory" }>) => {
    const npc = readMemoryField(event, "BNpcID");
    if (npc.kind === "duplicate") {
      return "unavailable";
    }
    const number = cardNumbers.get(memoryNpcId(event) ?? "");
    if (number === undefined) {
      return undefined;
    }
    const position = memoryPosition(event);
    if (position === undefined) {
      return "unavailable";
    }
    // The arena center and six-slot projection are source-derived Mica geometry.
    const bearing = bearingRadians({ x: 791, y: 593 }, position);
    if (bearing === undefined) {
      return "unavailable";
    }
    const octant = (directions8.indexOf(direction8(bearing)) + 2) % 8;
    const direction = directions[octant >= 4 ? octant - 2 : octant - 1];
    return direction === undefined
      ? "unavailable"
      : { direction, number, id: event.id.toUpperCase() };
  };

function withoutCard(cards: State["cards"], actorId: string): State["cards"] {
  return Object.fromEntries(
    Object.entries(cards).filter(([, card]) => card.id !== actorId.toUpperCase()),
  );
}

// Cards are evidence for this FATE, not separate encounters or primary actors.
export const encounter = defineEncounter({
  id: "dt-fate-mica",
  zoneId: "4A8",
  initialState: (): State => ({
    cards: {},
    conflicting: false,
    drawn: [],
    safe: [],
    pattern: "unknown",
    index: 0,
  }),
  rootActor: (event) =>
    event.kind === "StartsUsing" || event.kind === "Ability" || event.kind === "NetworkAOEAbility"
      ? event.sourceId
      : undefined,
  triggers: [
    ...reactions,
    {
      id: "deal",
      eventKind: "StartsUsing",
      match: { abilityId: "9709", source: "Mica the Magical Mu" },
      // Each Deal begins a new board; previous cards cannot justify the next call.
      updateState: () => ({
        cards: {},
        conflicting: false,
        drawn: [],
        safe: [],
        pattern: "unknown",
        index: 0,
      }),
    },
    {
      id: "cards",
      eventKind: "CombatantMemory",
      match: { change: ["Add", "Change", "Remove"] },
      postRun: ({ event, state }) => {
        if (event.change === "Remove") {
          return {
            state: {
              ...state,
              cards: withoutCard(state.cards, event.id),
            },
          };
        }
        const card = readCard(event);
        if (card === undefined) {
          return undefined;
        }
        if (card === "unavailable") {
          return { diagnostic: "insufficientEvidence" };
        }
        const previous = state.cards[card.direction];
        if (previous !== undefined && previous.id !== card.id) {
          return { state: { ...state, conflicting: true }, diagnostic: "insufficientEvidence" };
        }
        return {
          state: {
            ...state,
            cards: {
              ...withoutCard(state.cards, card.id),
              [card.direction]: { id: card.id, number: card.number },
            },
          },
        };
      },
    },
    {
      id: "first-draw",
      eventKind: "StartsUsing",
      match: {
        abilityId: ["970A", "970B", "970C", "970D", "970E", "970F"],
        source: "Mica the Magical Mu",
      },
      condition: ({ state }) => state.drawn.length === 0,
      postRun: ({ state, event }) => {
        const complete =
          !state.conflicting &&
          directions.every((direction) => state.cards[direction] !== undefined) &&
          new Set(Object.values(state.cards).map((card) => card.number)).size === 6;
        if (!complete) {
          return {
            state: { ...state, drawn: [event.abilityId] },
            diagnostic: "insufficientEvidence",
          };
        }
        const pattern =
            state.cards.NW?.number === 1 &&
            state.cards.N?.number === 2 &&
            state.cards.NE?.number === 3
              ? "two"
              : "three",
          number = firstDraw.get(event.abilityId),
          first = directions.find((direction) => state.cards[direction]?.number === number),
          single = first === undefined ? [] : [first],
          safe = pattern === "two" ? single : [...(threeCard.get(event.abilityId) ?? [])],
          start = safe[0];
        return {
          state: { ...state, pattern, drawn: [event.abilityId], safe },
          alerts:
            start === undefined
              ? []
              : [
                  callout(`start_${start}`, { durationMs: 21_000 }),
                  ...(pattern === "three"
                    ? [
                        {
                          messageKey: `three${event.abilityId}`,
                          severity: "info" as const,
                          durationMs: 21_000,
                        },
                      ]
                    : []),
                ],
        };
      },
    },
    {
      id: "later-draw",
      eventKind: "StartsUsing",
      match: {
        abilityId: ["9710", "9711", "9712", "9713", "9714", "9715"],
        source: "Mica the Magical Mu",
      },
      condition: ({ state }) => state.drawn.length > 0,
      postRun: ({ state, event }) => {
        const direction = directions.find(
            (candidate) => state.cards[candidate]?.number === laterDraw.get(event.abilityId),
          ),
          safe =
            state.pattern === "two" && direction !== undefined
              ? [...state.safe, direction]
              : state.safe;
        return {
          state: { ...state, drawn: [...state.drawn, event.abilityId], safe },
          alerts:
            state.pattern === "two" && safe.length === 2
              ? [
                  callout(`two_${safe.join("_")}`, {
                    severity: "info" as const,
                    durationMs: 12_000,
                  }),
                ]
              : [],
        };
      },
    },
    {
      id: "card-trick",
      eventKind: "ActionEffect",
      match: { abilityId: "9716", source: "Mica the Magical Mu" },
      postRun: ({ state }) => {
        const index = state.index + 1,
          direction = state.safe[index];
        return {
          state: { ...state, index },
          alerts: direction === undefined ? [] : [callout(direction, { durationMs: 7000 })],
        };
      },
    },
  ],
} satisfies EncounterDefinition<State>);
