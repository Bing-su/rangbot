import {
  type EncounterDefinition,
  callout,
  castsFrom,
  defineEncounter,
  responses,
} from "$src/content/api";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";

const source = "Narrow-rift";
const cast = castsFrom(source, { condition: inCombat });

export const encounter = defineEncounter({
  id: "ew-hunt-narrow-rift",
  zoneId: "3C0",
  resetOn: [{ combatTransition: "entered" }],
  rootActor: (event) =>
    event.kind === "StartsUsing" || event.kind === "Ability" || event.kind === "NetworkAOEAbility"
      ? event.sourceId
      : undefined,
  triggers: [
    cast("empty-promise-donut", "6B60", callout("global.getIn")),
    cast("empty-promise-circle", "6B5F", callout("global.getOut")),
    cast(
      "refrain-out-first",
      "6AC3",
      callout("outThenIn", { severity: "info", speechKey: "global.outThenInSpeech" }),
    ),
    cast(
      "refrain-in-first",
      "6AC4",
      callout("inThenOut", { severity: "info", speechKey: "global.inThenOutSpeech" }),
    ),
    {
      id: "vanishing-ray",
      eventKind: "ActionEffect",
      match: { abilityId: "6AC5", source },
      condition: inCombat,
      response: responses.getBehind(),
    },
    {
      id: "refrain-in-second",
      eventKind: "ActionEffect",
      match: { abilityId: "6AC3", source },
      condition: inCombat,
      suppressMs: 1000,
      alert: callout("global.getIn", { severity: "info" }),
    },
    {
      id: "refrain-out-second",
      eventKind: "ActionEffect",
      match: { abilityId: "6AC4", source },
      condition: inCombat,
      suppressMs: 1000,
      alert: callout("global.getOut", { severity: "info" }),
    },
  ],
} satisfies EncounterDefinition);
