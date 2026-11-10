import ambiguous from "$project/tests/fixtures/ambiguous-timeline.kdl?raw";

// Match the app entry's styles so this server preview also exercises real control/layout styling.
// oxlint-disable-next-line import/no-unassigned-import
import "$src/lib/shadcn/styles.css";
import statuses from "$project/tests/fixtures/status-timeline.kdl?raw";
import { fixture } from "$project/tests/fixtures/structured-encounter";
import App from "$src/app.svelte";
import { content } from "$src/engine/content";
import type { sessionSchemas } from "$src/engine/session/session-schema";
import { createI18n } from "$src/i18n";
import { mount } from "svelte";
import type { z } from "zod";

const target = document.getElementById("app"),
  parameters = new URLSearchParams(globalThis.location.search),
  branchFixture = parameters.has("branch"),
  alternate = parameters.get("alternate") === "true";
let liveEncounter: Omit<typeof fixture.encounter, "timelineTriggers"> & {
  timelineTriggers: NonNullable<z.input<typeof sessionSchemas.encounterSchema>["timelineTriggers"]>;
} = fixture.encounter;
if (new URLSearchParams(globalThis.location.search).has("ambiguous")) {
  liveEncounter = {
    ...fixture.encounter,
    timeline: ambiguous,
    timelineTriggers: fixture.encounter.timelineTriggers.filter(
      (trigger) => trigger.entryId === "opening/main/opening",
    ),
  };
}
if (new URLSearchParams(globalThis.location.search).has("status")) {
  liveEncounter = {
    ...fixture.encounter,
    timeline: statuses,
    timelineTriggers: fixture.encounter.timelineTriggers
      .filter((trigger) => trigger.entryId === "opening/main/opening")
      .map((trigger) => Object.assign({}, trigger, { entryId: "opening" })),
  };
}
if (target === null) {
  throw new Error("Test root not found");
}
if (branchFixture || alternate) {
  liveEncounter = {
    ...liveEncounter,
    timelineTriggers: [
      ...liveEncounter.timelineTriggers,
      {
        entryId: "opening/main/order/left/left",
        beforeMs: 0,
        outputId: "branch-notice",
        messageKey: "branchNotice",
        speechKey: "branchNotice",
      },
    ],
  };
}
const englishCatalog = content.readCatalog(fixture.catalogs.en),
  koreanCatalog = content.readCatalog(fixture.catalogs.ko),
  liveI18n = await content.createI18n("en", {
    en: content.writeCatalog(englishCatalog, {
      messages: { ...englishCatalog.messages, branchNotice: "Branch scope active" },
    }),
    ko: content.writeCatalog(koreanCatalog, {
      messages: { ...koreanCatalog.messages, branchNotice: "분기 범위 활성" },
    }),
  });
const previewEncounter = alternate ? { zoneId: "124" } : liveEncounter;
mount(App, {
  props: {
    i18n: await createI18n("en"),
    liveEncounter: previewEncounter,
    liveI18n,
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
