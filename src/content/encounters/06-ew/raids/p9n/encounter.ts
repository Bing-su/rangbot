import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const source = "Kokytos";
const roundhouse = [
  { abilityId: "8148", message: "behindAndUnder" },
  { abilityId: "814A", message: "frontAndUnder" },
  { abilityId: "8149", message: "frontAndOut" },
];

export const encounter = defineEncounter({
  id: "ew-raid-p9n",
  zoneId: "47B",
  triggers: [
    onCast("gluttonys-augur", { abilityId: "8116", source }, responses.aoe()),
    {
      id: "global-spell",
      eventKind: "StartsUsing",
      match: { abilityId: "8141", source },
      alert: callout("global.bleedAoe", { severity: "info" }),
    },
    onCast("ascendant-fist", { abilityId: "8131", source }, responses.tankBuster()),
    {
      id: "pulverizing-pounce",
      eventKind: "headMarker",
      match: { markerId: "00A1" },
      response: responses.stack(),
    },
    {
      id: "fire-spread",
      eventKind: "headMarker",
      match: { markerId: "01C5" },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "charybdis",
      eventKind: "StartsUsing",
      match: { abilityId: "8133", source },
      condition: isYou,
      alert: callout("dropPuddlesOutside", { severity: "info" }),
    },
    onCast("knockback", { abilityId: ["8128", "8138"], source }, responses.knockback()),
    {
      id: "archaic-demolish",
      eventKind: "StartsUsing",
      match: { abilityId: "812F", source },
      alert: callout("global.healerGroups"),
    },
    onCast("behindAndOut", { abilityId: "8147", source }, callout("global.getBehindAndOut")),
    ...roundhouse.map(({ abilityId, message }) =>
      onCast(message, { abilityId, source }, callout(message)),
    ),
    {
      id: "ecliptic-meteor",
      eventKind: "StartsUsing",
      match: { abilityId: "813B", source },
      alert: callout("hideBehindMeteor", { severity: "info" }),
    },
    onCast("comet-burst", { abilityId: "8136", source: "Comet" }, responses.moveAway()),
    {
      id: "gluttonous-rampage",
      eventKind: "headMarker",
      match: { markerId: "013A" },
      postRun: ({ event, world }) => {
        const player = world.player;
        if (player.matches(event.targetId)) {
          return { alerts: [callout("stretchTether")] };
        }
        if (player.isRole("healer") || player.isJob("BLU")) {
          return { alerts: [callout("tankbusterOnPlayer", { values: { player: event.target } })] };
        }
        return {};
      },
    },
  ],
} satisfies EncounterDefinition);
