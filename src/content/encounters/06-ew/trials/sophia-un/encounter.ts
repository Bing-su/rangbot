import {
  type EncounterDefinition,
  callout,
  classifyTarget,
  defineEncounter,
  onCast,
  responses,
} from "$src/content/api";

import { type SophiaState, cloneTriggers, quasarTriggers } from "./mechanics";

const sophia = "Sophia";

export const encounter = defineEncounter({
  id: "ew-trial-sophia-un",
  zoneId: "461",
  initialState: (): SophiaState => ({ clones: null, scaleBase: null, quasar: null }),
  triggers: [
    {
      id: "gnosis",
      on: {
        kind: "timelineCue",
        eventId: ["fight/main/gnosis-224", "fight/main/gnosis-5397"],
        beforeMs: 5000,
      },
      alert: callout("global.knockback"),
    },
    {
      id: "onrush",
      on: {
        kind: "timelineCue",
        eventId: ["fight/main/onrush-3412", "fight/main/onrush-4947"],
        beforeMs: 5000,
      },
      alert: callout("avoidDash", { severity: "info" }),
    },
    {
      id: "cintamani",
      on: {
        kind: "timelineCue",
        eventId: [
          "fight/main/cintamani-x2-3107",
          "fight/main/cintamani-x2-3615",
          "fight/main/cintamani-x3-3820",
          "fight/main/cintamani-x3-4293",
          "fight/main/cintamani-x3-5071",
          "fight/main/cintamani-x3-5815",
          "fight/main/cintamani-x3-6509",
        ],
        beforeMs: 4000,
      },
      alert: callout("global.aoe", { severity: "info" }),
    },
    {
      id: "dischordant-cleansing",
      on: {
        kind: "timelineCue",
        eventId: [
          "fight/main/dischordant-cleansing-3615",
          "fight/main/dischordant-cleansing-5359",
          "fight/main/dischordant-cleansing-5683",
          "fight/main/dischordant-cleansing-6366",
        ],
        beforeMs: 6000,
      },
      alert: callout("cleansingPartners"),
    },
    {
      id: "quasar-meteor-bait",
      on: {
        kind: "timelineCue",
        eventId: ["fight/main/quasar-snapshot-2808", "fight/main/quasar-snapshot-6119"],
        beforeMs: 6000,
      },
      alert: callout("baitMeteors", { severity: "info" }),
    },
    onCast("arms-of-wisdom", { abilityId: "7DBE", source: sophia }, responses.tankBusterSwap()),
    onCast("thunder-ii", { abilityId: "7DAA", source: sophia }, callout("global.awayFromFront")),
    onCast(
      "thunder-iii",
      { abilityId: "7DA6", source: sophia },
      callout("global.getUnder", { severity: "info" }),
    ),
    onCast("aero-iii", { abilityId: "7DA8", source: sophia }, callout("global.getOut")),
    onCast(
      "divine-spark",
      { abilityId: "7DB0", source: "The Second Demiurge" },
      responses.lookAwayFromSource(),
    ),
    onCast(
      "gnostic-rant",
      { abilityId: "7DB2", source: "The Third Demiurge" },
      callout("behindLancer", { severity: "info" }),
    ),
    {
      id: "infusion",
      eventKind: "StartsUsing",
      match: { abilityId: "7D9F", source: "The First Demiurge" },
      postRun: (context) => {
        const { relation, name } = classifyTarget(context);
        if (relation === "self") {
          return { alerts: [callout("infusionOnYou", { severity: "info" })] };
        }
        return {
          alerts: [
            name === undefined
              ? callout("infusion", { severity: "info" })
              : callout("infusionOn", { severity: "info", values: { player: name } }),
          ],
        };
      },
    },
    ...cloneTriggers,
    ...quasarTriggers,
  ],
} satisfies EncounterDefinition<SophiaState>);
