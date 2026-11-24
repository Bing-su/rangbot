import { type EncounterDefinition, defineEncounter, onCast } from "$src/content/api";
import { callout, responses } from "$src/content/global/responses";

export const encounter = defineEncounter({
  id: "dt-hunt-pkuucha",
  zoneId: "4A4",
  rootActor: (event) =>
    event.kind === "Ability" || event.kind === "NetworkAOEAbility" || event.kind === "StartsUsing"
      ? event.sourceId
      : undefined,
  triggers: [
    {
      id: "mesmerizing-march",
      eventKind: "StartsUsing",
      match: { abilityId: "9BB7", source: "Pkuucha" },
      alert: callout("outThenBehind", { severity: "info" }),
    },
    onCast("stirring-samba", { abilityId: "9BB8", source: "Pkuucha" }, responses.getBehind()),
    {
      id: "gliding-swoop",
      eventKind: "StartsUsing",
      match: { abilityId: "9B4D", source: "Pkuucha" },
      alert: callout("followJump", { severity: "info" }),
    },
    {
      id: "marching-samba",
      eventKind: "StartsUsing",
      match: { abilityId: "9B75", source: "Pkuucha" },
      alert: callout("outBehind", { durationMs: 6000 }),
    },
    {
      id: "march-followup",
      eventKind: "ActionEffect",
      match: { abilityId: "9B75", source: "Pkuucha" },
      delayMs: 1200,
      response: responses.getBehind(),
    },
    onCast(
      "pecking-flurry",
      { abilityId: "9B50", source: "Pkuucha" },
      responses.aoe({ durationMs: 10000 }),
    ),
  ],
} satisfies EncounterDefinition);
