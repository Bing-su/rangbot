// Partial historical candidate; no live support is claimed before ACT verification.
const leviathan = (event: { source: string }) => ["Leviathan", "리바이어선"].includes(event.source),
  e3n = {
    entries: [],
    headMarkers: [
      { delayMs: 0, markerId: "00A9", messageKey: "spread", target: "self" },
      { delayMs: 0, markerId: "0082", messageKey: "spread", target: "self" },
      { delayMs: 0, markerId: "0099", messageKey: "donutOnYou", target: "self" },
    ],
    syncAbilityId: "3FD2",
    syncOffsetMs: 0,
    triggers: [
      { abilityId: "3FD2", condition: leviathan, delayMs: 3000, messageKey: "lookForWave" },
      { abilityId: "3FD0", condition: leviathan, delayMs: 0, messageKey: "getMiddle" },
    ],
    zoneId: "353",
  } as const;

export default e3n;
