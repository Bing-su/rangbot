import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

const punutiy = "Prime Punutiy";
const drowsie = "Drowsie";
const ivy = "Ihuykatumu Ivy";
const apollyon = "Apollyon";

export const encounter = defineEncounter({
  id: "dt-dungeon-ihuykatumu",
  zoneId: "48F",
  triggers: [
    {
      id: "punutiy-press",
      eventKind: "StartsUsing",
      match: { abilityId: "8E8C", source: punutiy },
      response: responses.aoe(),
    },
    {
      id: "decay",
      eventKind: "StartsUsing",
      match: { abilityId: "8E99", source: "Ihuykatumu Flytrap" },
      alert: callout("underFlytrap"),
    },
    {
      id: "inhale",
      eventKind: "StartsUsing",
      match: { abilityId: "8E8E", source: punutiy },
      alert: callout("avoidInhale", { durationMs: 10000 }),
    },
    {
      id: "shore-shaker",
      eventKind: "StartsUsing",
      match: { abilityId: "8EA2", source: punutiy },
      alert: callout("outThenIn", { severity: "info", durationMs: 6000 }),
    },
    {
      id: "uppercut",
      eventKind: "StartsUsing",
      match: { abilityId: "98DC", source: drowsie },
      response: responses.tankBuster(),
    },
    {
      id: "wallop-small",
      eventKind: "StartsUsing",
      match: { abilityId: "8E7F", source: ivy },
      delayMs: 2000,
      suppressMs: 1000,
      alert: callout("avoidSmallIvy", { severity: "info" }),
    },
    {
      id: "wallop-large",
      eventKind: "StartsUsing",
      match: { abilityId: "8E82", source: ivy },
      delayMs: 2000,
      suppressMs: 1000,
      alert: callout("avoidLargeIvy", { severity: "info" }),
    },
    {
      id: "sneeze",
      eventKind: "StartsUsing",
      match: { abilityId: "8E7B", source: drowsie },
      alert: callout("avoidFront"),
    },
    {
      id: "flagrant-spread",
      eventKind: "headMarker",
      match: { markerId: "008B" },
      condition: isYou,
      alert: callout("moveAway", { severity: "info" }),
    },
    {
      id: "blade",
      eventKind: "StartsUsing",
      match: { abilityId: ["8DFB", "8E04"], source: apollyon },
      response: responses.tankBuster(),
    },
    {
      id: "high-wind",
      eventKind: "StartsUsing",
      match: { abilityId: "8DF5", source: apollyon },
      response: responses.aoe(),
    },
    {
      id: "swarming-locust-first",
      eventKind: "ActionEffect",
      match: { abilityId: "8DF7", source: apollyon },
      alert: callout("awayFromThirdJump"),
    },
    {
      id: "swarming-locust-second",
      eventKind: "ActionEffect",
      match: { abilityId: "8DF7", source: apollyon },
      delayMs: 7500,
      alert: callout("awayFromThirdJump"),
    },
    {
      id: "thunder-iii",
      eventKind: "headMarker",
      match: { markerId: "006C" },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "wind-sickle",
      eventKind: "ActionEffect",
      match: { abilityId: "8E05", source: apollyon },
      alert: callout("inThenFollowJump", { severity: "info", durationMs: 8000 }),
    },
    {
      id: "windwhistle-first",
      eventKind: "ActionEffect",
      match: { abilityId: "8E07", source: apollyon },
      delayMs: 7000,
      alert: callout("avoidWhirlwindLines", { severity: "info" }),
    },
    {
      id: "windwhistle-second",
      eventKind: "ActionEffect",
      match: { abilityId: "8E07", source: apollyon },
      delayMs: 15000,
      alert: callout("avoidWhirlwindLines", { severity: "info" }),
    },
    {
      id: "windwhistle-third",
      eventKind: "ActionEffect",
      match: { abilityId: "8E07", source: apollyon },
      delayMs: 23000,
      alert: callout("avoidWhirlwindLines", { severity: "info" }),
    },
  ],
} satisfies EncounterDefinition);
