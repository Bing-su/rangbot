import { mount } from "svelte";

// Match the app entry's styles so this server preview also exercises real control/layout styling.
// oxlint-disable-next-line import/no-unassigned-import
import "../../src/lib/shadcn/styles.css";
import App from "../../src/app.svelte";
import english from "../../src/content/encounters/00-misc/synthetic-example/en.toml?raw";
import korean from "../../src/content/encounters/00-misc/synthetic-example/ko.toml?raw";
import content from "../../src/engine/content";
import createI18n from "../../src/i18n";
import ambiguous from "../fixtures/ambiguous-timeline.kdl?raw";
import fixture from "../fixtures/structured-encounter";

const target = document.getElementById("app");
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
if (target === null) {
  throw new Error("Test root not found");
}
mount(App, {
  props: {
    contentI18n: await content.createI18n("en", { en: english, ko: korean }),
    i18n: await createI18n("en"),
    liveEncounter,
    liveI18n: await content.createI18n("en", fixture.catalogs),
  },
  target,
});
