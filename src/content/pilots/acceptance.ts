import type { EncounterRegistration } from "$src/content/registration";
import { pilotOutput } from "$src/engine/pilot/pilot-output";

import english from "./complex/en.toml?raw";
import { helloWorld } from "./complex/hello-world";
import timeline from "./complex/hello-world.kdl?raw";
import korean from "./complex/ko.toml?raw";
import { hallowedDamage } from "./oopsy/hallowed-damage";

// This synthetic territory checkpoint belongs to the explicit acceptance mode only.
const acceptance = {
  catalogs: { en: english, ko: korean },
  descriptionKey: "app.liveTestDescription",
  encounter: { timeline, zoneId: "123" },
  id: "pilot-acceptance",
  pilot: (sourceId: string) =>
    pilotOutput.connectGroup({
      oopsy: pilotOutput.bind(sourceId, hallowedDamage.create()),
      raidboss: pilotOutput.bind(sourceId, helloWorld.create({ language: "en" })),
    }),
} satisfies EncounterRegistration;

export { acceptance };
