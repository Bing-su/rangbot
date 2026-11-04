import { hallowedDamageRule } from "$src/content/pilots/oopsy/hallowed-damage";
import type { EncounterRegistration } from "$src/content/registration";

import { blackHole } from "./black-hole";
import blackHoleTimeline from "./black-hole.kdl?raw";
import { compileMechanic } from "./compile-mechanic";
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
  ): EncounterRegistration =>
    compileMechanic(
      {
        id: "hello-world",
        collectBeforeStart: true,
        zoneId,
        cues: [
          {
            id: "hw-timeline-label",
            on: { kind: "timelineCue", eventId: "helloWorld" },
            alert: {
              messageKey: "helloWorld",
              speechKey: "helloWorld",
              severity: "info",
              outputId: "hello-world/timeline",
            },
          },
          ...(withDamageEvidence ? [hallowedDamageRule] : []),
        ],
        outputMessages: [
          "unknown",
          "defamation",
          "tower",
          "getRotUnknown",
          "passRot",
          "stackByTower",
          "betweenTowers",
          "outsideTowers",
          "breakTether",
          "spread",
        ],
      },
      helloWorld.create(options),
      timeline,
      catalogs,
    ),
  holes = (options: unknown, zoneId: string, timeline = blackHoleTimeline): EncounterRegistration =>
    compileMechanic(
      {
        id: "black-hole",
        collectBeforeStart: true,
        zoneId,
        cues: [
          {
            id: "bh-timeline-label",
            on: { kind: "timelineCue", eventId: "blackHole" },
            alert: {
              messageKey: "blackHole",
              speechKey: "blackHole",
              severity: "info",
              outputId: "black-hole/timeline",
            },
          },
        ],
        outputMessages: [
          "unknown",
          "roundInfo",
          "keepTether",
          "passTether",
          "getTether",
          "middleTether",
        ],
      },
      blackHole.create(options),
      timeline,
      catalogs,
    ),
  cross = (
    options: unknown,
    zoneId: string,
    timeline = grandCrossTimeline,
  ): EncounterRegistration =>
    compileMechanic(
      {
        id: "grand-cross",
        collectBeforeStart: true,
        zoneId,
        cues: [
          {
            id: "gc-timeline-label",
            on: { kind: "timelineCue", eventId: ["grandCross1", "grandCross2", "grandCross3"] },
            alert: {
              messageKey: "raidwide",
              speechKey: "raidwide",
              severity: "info",
              outputId: "grand-cross/timeline",
            },
          },
        ],
        outputMessages: ["unknown", "raidwide", "gaze", "personal", "laser", "wound", "bomb"],
      },
      grandCross.create(options),
      timeline,
      catalogs,
    ),
  registeredMechanics = { top, holes, cross };

export { registeredMechanics };
