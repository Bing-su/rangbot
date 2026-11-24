import {
  type EncounterDefinition,
  beforeCastEnds,
  callout,
  defineEncounter,
  onCast,
  responses,
} from "$src/content/api";

const boss = "Forgiven Naivety";
const soldierstone = "Traverse Soldierstone";
const info = { severity: "info" } as const;

export const encounter = defineEncounter({
  id: "dt-deep-dungeon-pilgrims-traverse-31-40",
  zoneId: "504",
  triggers: [
    onCast("gallop", { abilityId: "AE9E", source: "Traverse Pegasus" }, responses.knockbackOn()),
    {
      id: "nicker",
      eventKind: "StartsUsing",
      match: { abilityId: "AE9F", source: "Traverse Pegasus" },
      alert: callout("global.getOut"),
    },
    {
      id: "deaths-door",
      eventKind: "StartsUsing",
      match: { abilityId: "AE96", source: "Traverse Inquisitor" },
      alert: callout("global.awayFromFront"),
    },
    onCast(
      "left-tentacle",
      { abilityId: "AE92", source: "Forgiven Petulance" },
      responses.goRight(),
    ),
    onCast(
      "right-tentacle",
      { abilityId: "AE93", source: "Forgiven Petulance" },
      responses.goLeft(),
    ),
    {
      id: "hand-of-judgment",
      eventKind: "StartsUsing",
      match: { abilityId: "9E6D", source: soldierstone },
      delayMs: beforeCastEnds(3000),
      alert: callout("global.outOfMelee", info),
    },
    {
      id: "moatmaker",
      eventKind: "StartsUsing",
      match: { abilityId: "9E6E", source: soldierstone },
      alert: callout("jumpThenOut"),
    },
    {
      id: "buster-knuckles",
      eventKind: "StartsUsing",
      match: { abilityId: "9E6F", source: soldierstone },
      alert: callout("global.getOut"),
    },
    {
      id: "poison-pollen-pair",
      eventKind: "StartsUsing",
      match: { abilityId: "A180", source: "Forgiven Plague" },
      alert: callout("global.sides"),
    },
    onCast(
      "petrifying-light",
      { abilityId: "AE8F", source: "Forgiven Prejudice" },
      responses.lookAwayFromSource(),
    ),
    {
      id: "blown-blessing",
      eventKind: "StartsUsing",
      match: { abilityId: ["A48B", "A48C"], source: boss },
      postRun: ({ event }) => ({
        alerts: [
          callout(event.abilityId === "A48B" ? "knockbacks" : "raidwides", {
            ...info,
            durationMs: 18000,
          }),
        ],
      }),
    },
    {
      id: "near-tide",
      eventKind: "StartsUsing",
      match: { abilityId: "B041", source: boss },
      alert: callout("global.getOut"),
    },
    {
      id: "far-tide",
      eventKind: "StartsUsing",
      match: { abilityId: "B042", source: boss },
      alert: callout("global.getIn"),
    },
  ],
} satisfies EncounterDefinition);
