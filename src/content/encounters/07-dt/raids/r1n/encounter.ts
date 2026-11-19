import { type EncounterDefinition, type SharedState, defineEncounter } from "$src/content/api";
import { callout, isYou, responses } from "$src/content/global/responses";

function mouserTile(x: number, y: number) {
  if (Math.abs(y - 105) >= 1) {
    return undefined;
  }
  if (Math.abs(x - 95) < 1) {
    return "SW";
  }
  return Math.abs(x - 105) < 1 ? "SE" : undefined;
}

const clearMouser = {
  instance: (event: { id: string }) => event.id.toUpperCase(),
  postRun: () => ({ localState: {}, cancelTasks: true as const }),
};

// Mouser remembers the teleport tile; ordinary movement must not overwrite that mechanic fact.
export const encounter = defineEncounter({
  id: "dt-raid-r1n",
  zoneId: "4C9",
  triggers: [
    {
      id: "mouser",
      eventGroup: "mouser",
      events: {
        ActorSetPos: {
          condition: ({ event }) => /^4[0-9A-F]{7}$/i.test(event.id),
          instance: clearMouser.instance,
          preRun: ({ event }) => ({ tile: mouserTile(event.x, event.y) ?? "" }),
        },
        StartsUsing: {
          match: { abilityId: "996B" },
          instance: (event) => event.sourceId.toUpperCase(),
          delayMs: 200,
          postRun: ({ localState }) => {
            const tile = localState.tile;
            if (tile !== "SW" && tile !== "SE") {
              return { diagnostic: "insufficientEvidence" };
            }
            return {
              alerts: [
                callout(tile === "SW" ? "mouserStay" : "mouserReturn", {
                  severity: "info",
                  durationMs: 11000,
                }),
              ],
            };
          },
        },
        AddedCombatant: clearMouser,
        RemovedCombatant: clearMouser,
        CombatantMemory: {
          ...clearMouser,
          condition: ({ event }) => event.change === "Add" || event.change === "Remove",
        },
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
} satisfies EncounterDefinition<
  SharedState,
  {
    mouser:
      | "ActorSetPos"
      | "StartsUsing"
      | "AddedCombatant"
      | "RemovedCombatant"
      | "CombatantMemory";
  }
>);
