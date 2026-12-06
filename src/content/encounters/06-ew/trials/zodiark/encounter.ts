import { callout, defineEncounter, onCast, responses } from "$src/content/api";

const source = "Zodiark";

export const encounter = defineEncounter({
  id: "ew-trial-zodiark",
  zoneId: "3E0",
  triggers: [
    onCast("ania", { abilityId: "6B62", source }, responses.tankBuster()),
    onCast("algedon-ne", { abilityId: "67D1", source }, callout("algedonNe")),
    onCast("algedon-nw", { abilityId: "67D2", source }, callout("algedonNw")),
  ],
});
