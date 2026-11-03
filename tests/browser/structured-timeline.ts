import ambiguous from "$project/tests/fixtures/ambiguous-timeline.kdl?raw";

// Match the app entry's styles so this server preview also exercises real control/layout styling.
// oxlint-disable-next-line import/no-unassigned-import
import "$src/lib/shadcn/styles.css";
import statuses from "$project/tests/fixtures/status-timeline.kdl?raw";
import { fixture } from "$project/tests/fixtures/structured-encounter";
import App from "$src/app.svelte";
import { content } from "$src/engine/content";
import { pilotOutput } from "$src/engine/pilot/pilot-output";
import { createI18n } from "$src/i18n";
import { mount } from "svelte";

const target = document.getElementById("app"),
  parameters = new URLSearchParams(globalThis.location.search),
  pilotFixture = parameters.has("pilot"),
  alternate = parameters.get("alternate") === "true";
let liveEncounter = fixture.encounter;
if (new URLSearchParams(globalThis.location.search).has("ambiguous")) {
  liveEncounter = {
    ...fixture.encounter,
    timeline: ambiguous,
    timelineTriggers: fixture.encounter.timelineTriggers.filter(
      (trigger) => trigger.entryId === "opening",
    ),
  };
}
if (new URLSearchParams(globalThis.location.search).has("status")) {
  liveEncounter = {
    ...fixture.encounter,
    timeline: statuses,
    timelineTriggers: fixture.encounter.timelineTriggers.filter(
      (trigger) => trigger.entryId === "opening",
    ),
  };
}
if (target === null) {
  throw new Error("Test root not found");
}
const liveI18n = await content.createI18n("en", {
    en: `${fixture.catalogs.en}\npilotNotice = "Pilot scope active"`,
    ko: `${fixture.catalogs.ko}\npilotNotice = "파일럿 범위 활성"`,
  }),
  pilot = (sourceId: string) =>
    pilotOutput.connectGroup({
      raidboss: pilotOutput.bind(sourceId, {
        initial: {},
        rules: [
          {
            id: "pilot-notice",
            on: { eventId: "left", kind: "timelineCue" },
            resolve: () => ({ alerts: [{ id: "pilot-notice", messageKey: "pilotNotice" }] }),
          },
        ],
      }),
    });
mount(App, {
  props: {
    i18n: await createI18n("en"),
    liveEncounter: alternate ? { entries: [], zoneId: "124" } : liveEncounter,
    liveI18n,
    ...(pilotFixture && !alternate && { livePilot: pilot }),
    ...(alternate && {
      liveAlternatives: [
        {
          descriptionKey: "app.liveDescription",
          encounter: liveEncounter,
          i18n: liveI18n,
          id: "alternate",
          pilot,
        },
      ],
    }),
  },
  target,
});
