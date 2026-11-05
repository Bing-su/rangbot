import { compileEncounter } from "$src/content/compile-encounter";
import { hallowedDamageRule } from "$src/content/pilots/oopsy/hallowed-damage";
import type { EncounterRegistration } from "$src/content/registration";

import { blackHole } from "./black-hole";
import blackHoleTimeline from "./black-hole.kdl?raw";
import english from "./en.toml?raw";
import { grandCross } from "./grand-cross";
import grandCrossTimeline from "./grand-cross.kdl?raw";
import { helloWorld } from "./hello-world";
import helloWorldTimeline from "./hello-world.kdl?raw";
import korean from "./ko.toml?raw";

const catalogs = { en: english, ko: korean },
  top = (
    options: unknown,
    zoneId: string,
    timeline = helloWorldTimeline,
    withDamageEvidence = false,
  ): EncounterRegistration => {
    const definition = helloWorld.define(options, zoneId);
    return compileEncounter(
      {
        ...definition,
        triggers: [...definition.triggers, ...(withDamageEvidence ? [hallowedDamageRule] : [])],
      },
      timeline,
      catalogs,
    );
  },
  holes = (options: unknown, zoneId: string, timeline = blackHoleTimeline): EncounterRegistration =>
    compileEncounter(blackHole.define(options, zoneId), timeline, catalogs),
  cross = (
    options: unknown,
    zoneId: string,
    timeline = grandCrossTimeline,
  ): EncounterRegistration =>
    compileEncounter(grandCross.define(options, zoneId), timeline, catalogs),
  registeredMechanics = { top, holes, cross };

export { registeredMechanics };
