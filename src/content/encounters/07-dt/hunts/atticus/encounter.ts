import { type EncounterDefinition, callout, defineEncounter, responses } from "$src/content/api";

const boss = "Atticus the Primogenitor";
const breathWarningDelayMs = 200;
type Side = "front" | "right" | "left";
type State = { yells: string[]; collectFromMs: number };

const castDirections: Readonly<Record<string, Side>> = {
  "985B": "front",
  "985C": "right",
  "985D": "left",
};
const breathMatch = { abilityId: ["985B", "985C", "985D"], source: boss } as const;
// Each trio uses distinct dialogue IDs. Only the opening line is shared by two orders.
const breathOrders = [
  {
    sides: ["front", "right", "left"],
    opening: ["41EA", "41EB", "41EC"],
    followup: ["41F9", "41FA", "41FB"],
  },
  {
    sides: ["front", "left", "right"],
    opening: ["41EA", "41ED", "41EE"],
    followup: ["41F9", "41FC", "41FD"],
  },
  {
    sides: ["right", "left", "front"],
    opening: ["41EF", "41F0", "41F1"],
    followup: ["41FE", "41FF", "4200"],
  },
  {
    sides: ["right", "front", "left"],
    opening: ["41EF", "41F2", "41F3"],
    followup: ["41FE", "4201", "4202"],
  },
  {
    sides: ["left", "front", "right"],
    opening: ["41F4", "41F5", "41F6"],
    followup: ["4203", "4204", "4205"],
  },
  {
    sides: ["left", "right", "front"],
    opening: ["41F4", "41F7", "41F8"],
    followup: ["4203", "4206", "4207"],
  },
] satisfies readonly {
  sides: readonly [Side, Side, Side];
  opening: readonly string[];
  followup: readonly string[];
}[];

const openingYells = new Set(breathOrders.flatMap(({ opening }) => opening));
const followupYells = new Set(breathOrders.flatMap(({ followup }) => followup));

// The second trio's order is relative to the first trio, whichever way it starts.
const routes: Readonly<Record<string, string>> = {
  "123": "rotate",
  "132": "holdSecondThenFirst",
  "213": "holdFirstForTwo",
  "231": "holdFirstThenSecond",
  "312": "holdSecondThenThird",
  "321": "holdFirstThenThird",
};

function breathWarning(yells: readonly string[], firstCast: Side | undefined) {
  const opening = yells.filter((id) => openingYells.has(id));
  const openings = breathOrders.filter(
    (order) => order.sides[0] === firstCast && opening.every((id) => order.opening.includes(id)),
  );
  const [firstOrder] = openings;
  if (openings.length !== 1 || firstOrder === undefined) {
    return { diagnostic: "insufficientEvidence" } as const;
  }

  const [first, second, third] = firstOrder.sides;
  const values = { first, second, third };
  const followup = yells.filter((id) => followupYells.has(id));
  if (followup.length === 0) {
    return { alerts: [callout("triple", { durationMs: 9800, values })] };
  }
  const followups = breathOrders.filter((order) =>
    followup.every((id) => order.followup.includes(id)),
  );
  const [nextOrder] = followups;
  const order = nextOrder?.sides.map((side) => firstOrder.sides.indexOf(side) + 1).join("");
  const route = order === undefined ? undefined : routes[order];
  if (followups.length !== 1 || route === undefined) {
    return {
      diagnostic: "insufficientEvidence",
      alerts: [callout("openingOnly", { durationMs: 9800, values })],
    } as const;
  }
  return { alerts: [callout(route, { durationMs: 16800, values })] };
}

export const encounter = defineEncounter({
  id: "dt-hunt-atticus",
  zoneId: "4A7",
  initialState: (): State => ({ yells: [], collectFromMs: 0 }),
  rootActor: (event) => {
    if (event.kind === "NpcYell") {
      return openingYells.has(event.npcYellId) || followupYells.has(event.npcYellId)
        ? event.npcId
        : undefined;
    }
    return event.kind === "StartsUsing" ||
      event.kind === "Ability" ||
      event.kind === "NetworkAOEAbility"
      ? event.sourceId
      : undefined;
  },
  triggers: [
    {
      id: "intimidation",
      eventKind: "StartsUsing",
      match: { abilityId: "9866", source: boss },
      response: responses.aoe(),
    },
    {
      id: "pyric-blast",
      eventKind: "StartsUsing",
      match: { abilityId: "9865", source: boss },
      response: responses.stack(),
    },
    {
      id: "collect-breaths",
      eventKind: "NpcYell",
      match: { npcNameId: "3364" },
      updateState: ({ state, event, nowMs }) => {
        const id = event.npcYellId;
        if (
          nowMs < state.collectFromMs ||
          state.yells.includes(id) ||
          (!openingYells.has(id) && !followupYells.has(id))
        ) {
          return state;
        }
        return { ...state, yells: [...state.yells, id] };
      },
    },
    {
      id: "breath-route",
      eventKind: "StartsUsing",
      match: breathMatch,
      delayMs: breathWarningDelayMs,
      postRun: ({ state, event, nowMs }) => ({
        ...breathWarning(state.yells, castDirections[event.abilityId]),
        // Late dialogue still belongs to this cast, even if its impact goes unobserved.
        state: {
          yells: [],
          collectFromMs: nowMs + Math.max(0, event.castTimeMs - breathWarningDelayMs),
        },
      }),
    },
    {
      id: "clear-breaths",
      eventKind: "ActionEffect",
      match: breathMatch,
      updateState: () => ({ yells: [], collectFromMs: 0 }),
    },
  ],
} satisfies EncounterDefinition<State>);
