import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  onCast,
  responses,
} from "$src/content/api";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";

const source = "Storsie";

export const encounter = defineEncounter({
  id: "ew-hunt-storsie",
  zoneId: "3BC",
  triggers: [
    onCast("fangs-end", { abilityId: "6AE1", source }, responses.tankBuster({ severity: "info" }), {
      condition: inCombat,
    }),
    {
      id: "earth-aspect",
      eventKind: "ActionEffect",
      match: { abilityId: "6ADA", source },
      condition: inCombat,
      response: responses.getBehind(),
    },
    {
      id: "wind-aspect",
      eventKind: "ActionEffect",
      match: { abilityId: "6ADB", source },
      condition: inCombat,
      alert: callout("global.getIn"),
    },
    {
      id: "lightning-aspect",
      eventKind: "ActionEffect",
      match: { abilityId: "6ADC", source },
      condition: inCombat,
      alert: callout("global.getOut"),
    },
  ],
} satisfies EncounterDefinition);
