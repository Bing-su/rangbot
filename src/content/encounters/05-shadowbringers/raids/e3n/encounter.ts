import { parse } from "smol-toml";

import content from "../../../../../engine/content";
import timelineKdl from "../../../../../engine/timeline-kdl";
import english from "./en.toml?raw";
import korean from "./ko.toml?raw";
import synchronization from "./synchronization.toml?raw";
import timeline from "./timeline.kdl?raw";

// Keep source-name aliases in catalogs so translators do not need to edit trigger code.
const catalogs = { en: content.readCatalog(english), ko: content.readCatalog(korean) },
  leviathan = (event: { source: string }, context: { logLanguage: string }) =>
    content.matchesName(catalogs, "Leviathan", {
      candidate: event.source,
      logLanguage: context.logLanguage,
    }),
  e3n = {
    abilityCondition: leviathan,
    abilityResyncs: parse(synchronization).anchors,
    entries: timelineKdl.read(timeline),
    headMarkers: [
      { delayMs: 0, markerId: "00A9", messageKey: "spread", severity: "alert", target: "self" },
      { delayMs: 0, markerId: "0082", messageKey: "spread", severity: "alert", target: "self" },
      { delayMs: 0, markerId: "0099", messageKey: "donutOnYou", severity: "info", target: "self" },
      {
        delayMs: 0,
        markerId: "0017",
        messageKey: "tankBuster",
        selfMessageKey: "tankBusterOnYou",
        selfSeverity: "alert",
        severity: "info",
        target: "any",
      },
      {
        delayMs: 0,
        markerId: "003E",
        messageKey: "stack",
        selfMessageKey: "stackOnYou",
        severity: "alert",
        target: "any",
      },
      {
        delayMs: 0,
        markerId: "00AD",
        messageKey: "knockbackOn",
        selfMessageKey: "knockbackOnYou",
        severity: "info",
        target: "any",
      },
    ],
    syncAbilityExecutionId: "3FC4",
    syncOffsetMs: 12_500,
    triggers: [
      {
        abilityId: "3FD2",
        condition: leviathan,
        delayMs: 3000,
        messageKey: "lookForWave",
        severity: "info",
      },
      {
        abilityId: "3FD0",
        condition: leviathan,
        delayMs: 0,
        messageKey: "getMiddle",
        severity: "alert",
      },
      { abilityId: "3FC4", condition: leviathan, delayMs: 0, messageKey: "aoe", severity: "alert" },
      { abilityId: "3FD4", condition: leviathan, delayMs: 0, messageKey: "aoe", severity: "alert" },
      {
        abilityId: "3FD2",
        condition: leviathan,
        delayMs: 8000,
        messageKey: "knockback",
        severity: "alert",
      },
      {
        abilityId: "3FCF",
        condition: leviathan,
        delayMs: 0,
        messageKey: "getSides",
        severity: "alarm",
      },
      {
        abilityId: "3FD8",
        condition: leviathan,
        delayMs: 8000,
        messageKey: "avoidPuddles",
        severity: "info",
      },
    ],
    zoneId: "353",
  } as const;

export default e3n;
