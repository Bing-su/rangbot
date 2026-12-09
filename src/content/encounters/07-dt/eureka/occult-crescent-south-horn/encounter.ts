import { defineEncounter } from "$src/content/api";

import { bridgeTriggers } from "./bridges";
import { deadStarsTriggers } from "./dead-stars";
import { directFieldTriggers } from "./field-direct";
import { fieldMechanicTriggers } from "./field-mechanics";
import { guardianTriggers } from "./guardians";
import { runeTriggers } from "./magitaur/runes";
import { initialLancelight, magitaurTriggers } from "./magitaur/triggers";
import { initialMarble } from "./marble/state";
import { marbleTriggers } from "./marble/triggers";
import { type Definition, settings } from "./settings";
import { initialOoze } from "./stars/ooze";
import { initialStarsTargets } from "./stars/targets";
import type { State } from "./state";
import { initialTabletState } from "./tablet/state";
import { tabletTriggers } from "./tablet/triggers";

export const encounter = defineEncounter({
  id: "dt-eureka-occult-crescent-south-horn",
  zoneId: "4E4",
  settings,
  initialState: (): State => ({
    sisyphusWedge: "unknown",
    tablet: initialTabletState(),
    vengeful: null,
    ooze: initialOoze(),
    marble: initialMarble(),
    rune: null,
    lancelight: initialLancelight(),
    starTargets: initialStarsTargets(),
    starsSnowballs: [],
    bridgeIdols: { north: [], south: [] },
  }),
  triggers: [
    {
      id: "critical-encounter",
      eventKind: "ActorControl",
      match: { command: "80000014" },
      updateState: ({ state }) => ({
        ...state,
        sisyphusWedge: "unknown",
      }),
    },
    {
      id: "arena-unsealed",
      eventKind: "SystemLogMessage",
      match: { id: "7DE" },
      updateState: ({ state }) => ({
        ...state,
        sisyphusWedge: "unknown",
        lancelight: initialLancelight(),
      }),
    },
    ...directFieldTriggers,
    ...fieldMechanicTriggers,
    ...tabletTriggers,
    ...deadStarsTriggers,
    ...marbleTriggers,
    ...bridgeTriggers,
    ...guardianTriggers,
    ...runeTriggers,
    ...magitaurTriggers,
    {
      id: "rune-axe-square",
      on: { kind: "timelineCue", eventId: "magitaur/staff-end/rune-axe-606050", beforeMs: 7000 },
      alert: { messageKey: "runeAxeSquare" },
    },
    {
      id: "holy-lance-square",
      on: { kind: "timelineCue", eventId: "magitaur/staff-end/holy-lance-607318", beforeMs: 7000 },
      alert: { messageKey: "holyLanceSquare" },
    },
  ],
} satisfies Definition);
