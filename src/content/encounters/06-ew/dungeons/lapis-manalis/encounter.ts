import {
  type EncounterDefinition,
  beforeCastEnds,
  beforeEffectExpires,
  callout,
  defineEncounter,
  isYou,
  matchTable,
  onCast,
  responses,
} from "$src/content/api";

const albion = "Albion";
const galatea = "Galatea Magna";
const cagnazzo = "Cagnazzo";
const stampedeLanes = matchTable("location", [
  ["21", { side: "west", row: "north" }],
  ["22", { side: "west", row: "middleNorth" }],
  ["23", { side: "west", row: "middleSouth" }],
  ["24", { side: "west", row: "south" }],
  ["25", { side: "east", row: "north" }],
  ["26", { side: "east", row: "middleNorth" }],
  ["27", { side: "east", row: "middleSouth" }],
  ["28", { side: "east", row: "south" }],
]);

const cancelOnSeal = { cancelOn: { triggerId: "arena-seal" } };

export const encounter = defineEncounter({
  id: "ew-dungeon-lapis-manalis",
  zoneId: "449",
  triggers: [
    {
      id: "arena-seal",
      eventKind: "SystemLogMessage",
      match: { id: "7DC", param1: ["10B2", "10B3", "10B4"] },
    },
    onCast("winds-of-winter", { abilityId: "8011", source: "Albus Griffin" }, responses.aoe()),
    {
      id: "stampede",
      eventKind: "MapEffect",
      match: { flags: "00020001", location: stampedeLanes.keys },
      postRun: ({ event }) => {
        const lane = stampedeLanes.get(event.location);
        return lane === undefined
          ? {}
          : { alerts: [callout("stampede", { severity: "info", durationMs: 8000, values: lane })] };
      },
    },
    onCast("albions-embrace", { abilityId: "7A85", source: albion }, responses.tankBuster()),
    onCast("right-slam", { abilityId: "802D", source: albion }, responses.goLeft()),
    onCast("left-slam", { abilityId: "802E", source: albion }, responses.goRight()),
    onCast(
      "icebreaker",
      { abilityId: "7A81", source: albion },
      callout("awayFromTetheredRock", { severity: "info" }),
    ),
    {
      id: "icy-throes",
      eventKind: "StartsUsing",
      match: { abilityId: "7A83", source: albion },
      condition: isYou,
      response: responses.spread(),
    },
    onCast("roar-of-albion", { abilityId: "7A84", source: albion }, callout("hideBehindBoulder")),
    onCast(
      "waxing-cycle",
      { abilityId: "7A91", source: galatea },
      callout("outThenIn", { severity: "info" }),
    ),
    onCast(
      "waning-cycle",
      { abilityId: "7F6E", source: galatea },
      callout("inThenOut", { severity: "info" }),
    ),
    onCast("soul-nebula", { abilityId: "7A9E", source: galatea }, responses.aoe()),
    onCast("soul-scythe", { abilityId: "7A9A", source: galatea }, responses.getBehind()),
    {
      id: "doom",
      eventKind: "GainsEffect",
      match: { effectId: "D24", source: galatea },
      condition: ({ world }) => world.player.hasCapability("cleanse"),
      alert: callout("global.esunaPlayer"),
      resolve: ({ event }) => ({ player: event.target }),
    },
    {
      id: "glassy-eyed",
      eventKind: "GainsEffect",
      match: { effectId: "DB7", source: galatea },
      delayMs: beforeEffectExpires(3000),
      suppressMs: 1000,
      task: cancelOnSeal,
      alert: callout("global.lookAway", { severity: "info" }),
    },
    {
      id: "tenebrism",
      eventKind: "ActionEffect",
      match: { abilityId: "7A96", source: galatea },
      suppressMs: 1000,
      alert: callout("getTowers"),
    },
    onCast("dark-harvest", { abilityId: "7A9F", source: galatea }, responses.tankBuster()),
    onCast("stygian-deluge", { abilityId: "79A3", source: cagnazzo }, responses.aoe()),
    {
      id: "body-slam-knockback",
      eventKind: "StartsUsing",
      match: { abilityId: "7992", source: cagnazzo },
      delayMs: beforeCastEnds(5000),
      task: cancelOnSeal,
      response: responses.knockback(),
    },
    onCast("hydrofall", { abilityId: "7A90", source: cagnazzo }, responses.stack()),
    {
      id: "neap-tide",
      eventKind: "GainsEffect",
      match: { effectId: "D01" },
      condition: isYou,
      delayMs: beforeEffectExpires(5000),
      task: cancelOnSeal,
      response: responses.spread(),
    },
    {
      id: "spring-tide",
      eventKind: "GainsEffect",
      match: { effectId: "D00" },
      delayMs: beforeEffectExpires(5000),
      task: cancelOnSeal,
      response: responses.stack(),
    },
    {
      id: "tsunami",
      on: { kind: "timelineCue", eventId: "cagnazzo/surge/tsunami-25130", beforeMs: 5000 },
      alert: callout("global.bigAoe", { severity: "info" }),
    },
    onCast("voidcleaver", { abilityId: "7986", source: cagnazzo }, responses.aoe()),
    onCast("void-torrent", { abilityId: "798E", source: cagnazzo }, responses.tankCleave()),
  ],
} satisfies EncounterDefinition);
