import type { EncounterRegistration } from "$src/content/registration";

import { registeredMechanics } from "./complex/registered-mechanics";

// This synthetic territory checkpoint belongs to the explicit acceptance mode only.
const acceptance = {
  ...registeredMechanics.top({ language: "en" }, "123", undefined, true),
  descriptionKey: "app.liveTestDescription",
  id: "pilot-acceptance",
} satisfies EncounterRegistration;

export { acceptance };
