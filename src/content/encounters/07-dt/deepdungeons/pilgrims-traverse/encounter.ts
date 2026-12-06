import { type EncounterDefinition, callout, defineEncounter } from "$src/content/api";

const info = { severity: "info" } as const;

const pomanders = new Map<number, string>([
  [1, "safety"],
  [2, "sight"],
  [3, "strength"],
  [4, "steel"],
  [5, "affluence"],
  [6, "flight"],
  [7, "alteration"],
  [8, "purity"],
  [9, "fortune"],
  [10, "witching"],
  [11, "serenity"],
  [14, "intuition"],
  [15, "raising"],
  [36, "haste"],
  [37, "purification"],
  [38, "devotion"],
]);

const incense = new Map<string, Partial<Record<number, string>>>([
  ["23F8", { 5: "poisonfruit" }],
  ["282F", { 4: "mazeroot", 5: "barkbalm" }],
]);

export const encounter = defineEncounter({
  id: "dt-deep-dungeon-pilgrims-traverse",
  zoneId: ["501", "502", "503", "504", "505", "506", "507", "508", "509", "50A"],
  triggers: [
    {
      id: "mimic-spawn",
      eventKind: "AddedCombatant",
      match: { npcNameId: ["14264", "14265", "14266"] },
      suppressMs: 1000,
      alert: callout("mimicSpawned", info),
    },
    {
      id: "mimic-malice",
      eventKind: "StartsUsing",
      match: { abilityId: "AF34", source: "Mimic" },
      condition: ({ world }) => world.player.hasCapability("silence"),
      alert: callout("interruptMimic"),
    },
    {
      id: "duplicate-pomander",
      eventKind: "SystemLogMessage",
      match: { id: "1C36" },
      postRun: ({ event }) => {
        const item = pomanders.get(Number.parseInt(event.param1, 16)) ?? "unknown";
        return { alerts: [callout("duplicateItem", { ...info, values: { item } })] };
      },
    },
    {
      id: "duplicate-incense",
      eventKind: "SystemLogMessage",
      match: { id: ["23F8", "282F"] },
      postRun: ({ event }) => {
        const item = incense.get(event.id)?.[Number.parseInt(event.param1, 16)] ?? "unknown";
        return { alerts: [callout("duplicateItem", { ...info, values: { item } })] };
      },
    },
    {
      id: "pylon-of-passage",
      eventKind: "SystemLogMessage",
      match: { id: "1C4D" },
      alert: callout("pylonActive", info),
    },
  ],
} satisfies EncounterDefinition);
