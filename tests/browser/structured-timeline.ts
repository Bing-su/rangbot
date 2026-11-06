import ambiguous from "$project/tests/fixtures/ambiguous-timeline.kdl?raw";

// Match the app entry's styles so this server preview also exercises real control/layout styling.
// oxlint-disable-next-line import/no-unassigned-import
import "$src/lib/shadcn/styles.css";
import statuses from "$project/tests/fixtures/status-timeline.kdl?raw";
import { fixture } from "$project/tests/fixtures/structured-encounter";
import App from "$src/app.svelte";
import { acceptance } from "$src/content/pilots/acceptance";
import { content } from "$src/engine/content";
import type { sessionSchemas } from "$src/engine/session/session-schema";
import { createI18n } from "$src/i18n";
import { mount } from "svelte";
import type { z } from "zod";

const target = document.getElementById("app"),
  parameters = new URLSearchParams(globalThis.location.search),
  pilotFixture = parameters.has("pilot"),
  alternate = parameters.get("alternate") === "true";
let liveEncounter: Omit<typeof fixture.encounter, "timelineTriggers"> & {
  timelineTriggers: NonNullable<z.input<typeof sessionSchemas.encounterSchema>["timelineTriggers"]>;
} = fixture.encounter;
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
if (pilotFixture || alternate) {
  liveEncounter = {
    ...liveEncounter,
    timelineTriggers: [
      ...liveEncounter.timelineTriggers,
      {
        entryId: "left",
        beforeMs: 0,
        outputId: "pilot-notice",
        messageKey: "pilotNotice",
        speechKey: "pilotNotice",
      },
    ],
  };
}
const englishCatalog = content.readCatalog(fixture.catalogs.en),
  koreanCatalog = content.readCatalog(fixture.catalogs.ko),
  liveI18n = await content.createI18n("en", {
    en: content.writeCatalog(englishCatalog, {
      messages: { ...englishCatalog.messages, pilotNotice: "Pilot scope active" },
    }),
    ko: content.writeCatalog(koreanCatalog, {
      messages: { ...koreanCatalog.messages, pilotNotice: "파일럿 범위 활성" },
    }),
  });
// Keep the synthetic raidboss/oopsy registration on the browser fixture route.
const acceptanceFixture = parameters.has("acceptance"),
  previewEncounter = alternate ? { zoneId: "124" } : liveEncounter;
mount(App, {
  props: {
    i18n: await createI18n("en"),
    liveEncounter: acceptanceFixture ? acceptance.encounter : previewEncounter,
    liveDescriptionKey: acceptanceFixture ? acceptance.descriptionKey : undefined,
    liveI18n: acceptanceFixture ? await content.createI18n("en", acceptance.catalogs) : liveI18n,
    ...(alternate && {
      liveAlternatives: [
        {
          descriptionKey: "app.liveDescription",
          encounter: liveEncounter,
          i18n: liveI18n,
          id: "alternate",
        },
      ],
    }),
  },
  target,
});
