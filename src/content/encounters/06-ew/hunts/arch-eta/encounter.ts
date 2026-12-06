import {
  type EncounterDefinition,
  callout,
  castsFrom,
  defineEncounter,
  responses,
} from "$src/content/api";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";

const source = "Arch-Eta";
const cast = castsFrom(source, { condition: inCombat });

export const encounter = defineEncounter({
  id: "ew-hunt-arch-eta",
  zoneId: "3C0",
  rootActor: (event) =>
    event.kind === "StartsUsing" || event.kind === "Ability" || event.kind === "NetworkAOEAbility"
      ? event.sourceId
      : undefined,
  triggers: [
    cast("energy-wave", "6A85", callout("global.awayFromFront")),
    cast("sonic-howl", "6A88", responses.aoe()),
    cast("tail-swipe", "6A86", callout("getFront")),
    cast("steel-fang", "6A89", responses.tankBuster({ severity: "info" })),
    {
      id: "fanged-lunge",
      eventKind: "ActionEffect",
      match: { abilityId: "6A8A", source },
      condition: inCombat,
      alert: callout("awayFromJump", { severity: "alarm" }),
    },
  ],
} satisfies EncounterDefinition);
