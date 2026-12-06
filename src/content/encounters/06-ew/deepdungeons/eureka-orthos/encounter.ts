import { type EncounterDefinition, callout, defineEncounter } from "$src/content/api";

const info = { severity: "info" } as const;
const protomanders = new Map<number, string>([
  [20, "lethargy"],
  [21, "storms"],
  [22, "dread"],
  [23, "safety"],
  [24, "sight"],
  [25, "strength"],
  [26, "steel"],
  [27, "affluence"],
  [28, "flight"],
  [29, "alteration"],
  [30, "purity"],
  [31, "fortune"],
  [32, "witching"],
  [33, "serenity"],
  [34, "intuition"],
  [35, "raising"],
]);
const demiclones = new Map<number, string>([
  [1, "unei"],
  [2, "doga"],
  [3, "onion"],
]);

export const encounter = defineEncounter({
  id: "ew-deep-dungeon-eureka-orthos",
  zoneId: ["44B", "44C", "44D", "44E", "44F", "450", "451", "452", "453", "454"],
  triggers: [
    {
      id: "mimic-spawn",
      eventKind: "AddedCombatant",
      match: { npcNameId: "2566" },
      suppressMs: 1000,
      alert: callout("mimicSpawned", info),
    },
    {
      id: "mimic-infatuation",
      eventKind: "StartsUsing",
      match: { abilityId: "801E", source: "Mimic" },
      condition: ({ world }) => world.player.hasCapability("silence"),
      alert: callout("interruptMimic"),
    },
    {
      id: "duplicate-protomander",
      eventKind: "SystemLogMessage",
      match: { id: "1C36" },
      postRun: ({ event }) => {
        const item = protomanders.get(Number.parseInt(event.param1, 16)) ?? "unknown";
        return { alerts: [callout("duplicateItem", { ...info, values: { item } })] };
      },
    },
    {
      id: "duplicate-demiclone",
      eventKind: "SystemLogMessage",
      match: { id: "282F" },
      postRun: ({ event }) => {
        const item = demiclones.get(Number.parseInt(event.param1, 16)) ?? "unknown";
        return { alerts: [callout("duplicateItem", { ...info, values: { item } })] };
      },
    },
    {
      id: "pylon-of-passage",
      eventKind: "SystemLogMessage",
      match: { id: "1C4D" },
      alert: callout("pylonActive", info),
    },
    {
      id: "petrifaction",
      eventKind: "StartsUsing",
      match: { abilityId: "7FD1", source: "Lamia Queen" },
      alert: callout("global.lookAway"),
    },
    {
      id: "meracydian-berserk",
      eventKind: "StartsUsing",
      match: { abilityId: "7FCB", source: "Meracydian Clone" },
      condition: ({ world }) => world.player.hasCapability("silence"),
      alert: callout("interruptClone"),
    },
    {
      id: "allagan-meteor",
      eventKind: "StartsUsing",
      match: { abilityId: "7FCE", source: "Meracydian Clone" },
      alert: callout("global.getOut"),
    },
  ],
} satisfies EncounterDefinition);
