// This synthetic encounter exercises the authoring contract; it is not game content.
const example = {
  entries: [
    { id: "incoming", offsetMs: 10_000 },
    { id: "movement", offsetMs: 18_000 },
    { id: "followup", offsetMs: 26_000 },
  ],
  syncAbilityId: "ABCD",
  syncOffsetMs: 0,
  triggers: [
    {
      abilityId: "ABCD",
      delayMs: 1000,
      instruction: { column: 2, kind: "arenaGrid3x3", north: "top", row: 0 },
      messageKey: "move",
    },
  ],
  zoneId: "123",
} as const;

export default example;
