import {
  type EncounterDefinition,
  callout,
  castsFrom,
  defineEncounter,
  hasCoordinate,
  responses,
} from "$src/content/api";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";

const source = "Chi";
const cast = castsFrom(source, { condition: inCombat });

function explosiveEdge(x: number | "" | undefined) {
  if (!hasCoordinate(x)) {
    return undefined;
  }
  // The two blasts are centred at x=650, or at x=650 ± 15.
  if (Math.abs(x - 650) < 0.1) {
    return "eastWestEdge";
  }
  if (Math.abs(x - 635) < 0.1 || Math.abs(x - 665) < 0.1) {
    return "northSouthEdge";
  }
  return undefined;
}

export const encounter = defineEncounter({
  id: "ew-hunt-chi",
  zoneId: "3C0",
  resetOn: [{ combatTransition: "entered" }],
  rootActor: (event) => (event.kind === "StartsUsing" ? event.sourceId : undefined),
  triggers: [
    cast("carapace-donut", ["6561", "6254"], callout("global.getUnder", { severity: "info" })),
    cast("carapace-line", ["6562", "6255"], callout("global.sides")),
    cast("rear-guns", "656A", callout("global.goFront")),
    cast("fore-arms", "6567", responses.getBehind()),
    cast(
      "rear-then-fore",
      "656B",
      callout("frontThenBack", { severity: "info", speechKey: "frontThenBackSpeech" }),
    ),
    cast(
      "fore-then-rear",
      "6568",
      callout("backThenFront", { severity: "info", speechKey: "backThenFrontSpeech" }),
    ),
    cast(
      "donut-then-fore",
      "6563",
      callout("underBack", { severity: "info", speechKey: "underBackSpeech" }),
    ),
    cast(
      "line-then-fore",
      "6565",
      callout("sidesBack", { severity: "info", speechKey: "sidesBackSpeech" }),
    ),
    cast(
      "donut-then-rear",
      "6564",
      callout("underFront", { severity: "info", speechKey: "underFrontSpeech" }),
    ),
    cast(
      "line-then-rear",
      "6566",
      callout("sidesFront", { severity: "info", speechKey: "sidesFrontSpeech" }),
    ),
    cast("missile-shower", "6571", responses.aoe()),
    cast("hellburner", "6574", responses.tankCleave({ severity: "alert" })),
    {
      id: "thermobaric-explosive",
      eventKind: "StartsUsing",
      match: { abilityId: "656E", source },
      condition: inCombat,
      // A malformed first observation must not suppress the other blast's valid position.
      suppressMs: ({ event }) => (explosiveEdge(event.x) === undefined ? 0 : 1000),
      postRun: ({ event }) => {
        const edge = explosiveEdge(event.x);
        return edge === undefined
          ? { diagnostic: "insufficientEvidence" }
          : { alerts: [callout(edge, { severity: "info" })] };
      },
    },
  ],
} satisfies EncounterDefinition);
