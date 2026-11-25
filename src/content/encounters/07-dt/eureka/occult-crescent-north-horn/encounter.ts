import { type EncounterDefinition, defineEncounter, isYou } from "$src/content/api";
import {
  type PhantomJob,
  phantomJobEffects,
  readPhantomJob,
} from "$src/content/encounters/07-dt/eureka/phantom-job";

const eventNames = new Map<number, string>([
  [0x39b, "manyMouthsToFeed"],
  [0x398, "doubledTrouble"],
  [0x397, "quarriedAway"],
  [0x39a, "forbiddenFolios"],
  [0x3b9, "cursedResurgence"],
  [0x3bf, "imbalancedDiet"],
  [0x3ca, "webOfTerror"],
  [0x3c0, "aBeastUnleashed"],
  [0x3a8, "darkArtistry"],
  [0x390, "familiarTactics"],
  [0x3ba, "appallingBehavior"],
  [0x3cc, "tinyTerror"],
  [0x3a9, "lostOnTheWind"],
  [0x3bc, "aheadOfTheCompetition"],
  [0x3cb, "acceptNoImitators"],
  // The two Forked Tower Magic difficulties report the same IDs.
  [0x389, "twoHeadedAevis"],
  [0x38d, "lowerVestibule"],
  [0x38a, "swordDancer"],
  [0x38e, "centralMezzanine"],
  [0x38b, "necrophobia"],
  [0x38f, "upperVeil"],
  [0x38c, "theIndex"],
]);

type State = {
  criticalEncounter: string | null;
  phantomJob: PhantomJob | null;
};

export const encounter = defineEncounter({
  id: "dt-eureka-occult-crescent-north-horn",
  zoneId: "542",
  initialState: (): State => ({ criticalEncounter: null, phantomJob: null }),
  triggers: [
    {
      id: "critical-encounter",
      eventKind: "ActorControl",
      match: { command: "80000014" },
      updateState: ({ event, state }) => ({
        ...state,
        criticalEncounter: eventNames.get(Number.parseInt(event.data0, 16)) ?? null,
      }),
    },
    {
      id: "phantom-job",
      eventKind: "GainsEffect",
      match: { effectId: phantomJobEffects },
      condition: isYou,
      updateState: ({ event, state }) => ({
        ...state,
        phantomJob: readPhantomJob(event),
      }),
    },
  ],
} satisfies EncounterDefinition<State>);
