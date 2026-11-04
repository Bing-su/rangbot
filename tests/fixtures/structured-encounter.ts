import type { sessionSchemas } from "$src/engine/session/session-schema";
import type { z } from "zod";

import source from "./structured-timeline.kdl?raw";

// Fixed bilingual fixture strings keep assertions independent from production encounter catalogs.
const fixture = {
  catalogs: {
    en: `[messages]
root = "Fight checkpoint"
opening = "Opening attack"
left = "Left attack"
right = "Right attack"
merged = "Convergence"
pulse = "Pulse"
openingWarning = "Opening soon"
leftWarning = "Left soon"
rootWarning = "Checkpoint soon"
pulseWarning = "Pulse soon"`,
    ko: `[messages]
root = "전투 기준점"
opening = "첫 공격"
left = "왼쪽 공격"
right = "오른쪽 공격"
merged = "합류"
pulse = "파동"
openingWarning = "곧 첫 공격"
leftWarning = "곧 왼쪽 공격"
rootWarning = "곧 기준점"
pulseWarning = "곧 파동"`,
  },
  encounter: {
    timeline: source,
    timelineTriggers: [
      {
        beforeMs: 1000,
        delayMs: 500,
        entryId: "opening",
        messageKey: "openingWarning",
        severity: "alert",
      },
      { beforeMs: 0, delayMs: 3000, entryId: "left", messageKey: "leftWarning" },
      { beforeMs: 1000, entryId: "root", messageKey: "rootWarning" },
      { beforeMs: 500, delayMs: 200, entryId: "pulse", messageKey: "pulseWarning" },
    ],
    zoneId: "123",
  } satisfies z.input<typeof sessionSchemas.encounterSchema>,
};

export { fixture };
