import type { sessionSchemas } from "$src/engine/session/session-schema";
import type { z } from "zod";

import source from "./structured-timeline.kdl?raw";

// Fixed bilingual fixture strings keep assertions independent from production encounter catalogs.
const fixture = {
  catalogs: {
    en: `[messages]
openingWarning = "Opening soon"
leftWarning = "Left soon"
rootWarning = "Checkpoint soon"
pulseWarning = "Pulse soon"
[timeline]
'^Fight checkpoint$' = 'Fight checkpoint'
'^Opening attack$' = 'Opening attack'
'^Left attack$' = 'Left attack'
'^Right attack$' = 'Right attack'
'^Convergence$' = 'Convergence'
'^Pulse$' = 'Pulse'`,
    ko: `[messages]
openingWarning = "곧 첫 공격"
leftWarning = "곧 왼쪽 공격"
rootWarning = "곧 기준점"
pulseWarning = "곧 파동"
[timeline]
'^Fight checkpoint$' = '전투 기준점'
'^Opening attack$' = '첫 공격'
'^Left attack$' = '왼쪽 공격'
'^Right attack$' = '오른쪽 공격'
'^Convergence$' = '합류'
'^Pulse$' = '파동'`,
  },
  encounter: {
    timeline: source,
    timelineTriggers: [
      {
        beforeMs: 1000,
        delayMs: 500,
        entryId: "opening/main/opening",
        messageKey: "openingWarning",
        severity: "alert",
      },
      {
        beforeMs: 0,
        delayMs: 3000,
        entryId: "opening/main/order/left/left",
        messageKey: "leftWarning",
      },
      { beforeMs: 1000, entryId: "root", messageKey: "rootWarning" },
      {
        beforeMs: 500,
        delayMs: 200,
        entryId: "cycle/main/loop/repeat/pulse",
        messageKey: "pulseWarning",
      },
    ],
    zoneId: "123",
  } satisfies z.input<typeof sessionSchemas.encounterSchema>,
};

export { fixture };
