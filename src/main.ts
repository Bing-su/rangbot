import { mount } from "svelte";

// Apply Tailwind's generated styles before the application mounts.
// oxlint-disable-next-line import/no-unassigned-import
import "./lib/shadcn/styles.css";
import App from "./app.svelte";
import summerford from "./content/encounters/00-misc/summerford-test";
import english from "./content/encounters/00-misc/synthetic-example/en.toml?raw";
import korean from "./content/encounters/00-misc/synthetic-example/ko.toml?raw";
import e3n from "./content/encounters/05-shadowbringers/raids/e3n";
import timelineEnglish from "./content/encounters/06-endwalker/trials/hydaelyn-ex/en.toml?raw";
import timelineKorean from "./content/encounters/06-endwalker/trials/hydaelyn-ex/ko.toml?raw";
import registry from "./content/registry";
import content from "./engine/content";
import createI18n from "./i18n";

const target = document.getElementById("app"),
  parameters = new URLSearchParams(globalThis.location.search),
  autoMode = parameters.has("auto"),
  testMode = parameters.has("test") || autoMode,
  liveAlternatives: {
    id: string;
    encounter: unknown;
    i18n: Awaited<ReturnType<typeof content.createI18n>>;
    descriptionKey: string;
  }[] = [];
let selected: (typeof registry)[number] = e3n;
if (testMode) {
  selected = summerford;
}
if (autoMode) {
  liveAlternatives.push(
    ...(await Promise.all(
      registry
        .filter((entry) => entry.id !== selected.id)
        .map(async (entry) => ({
          descriptionKey: entry.descriptionKey,
          encounter: entry.encounter,
          i18n: await content.createI18n("en", entry.catalogs),
          id: entry.id,
        })),
    )),
  );
}
if (target === null) {
  throw new Error("Application root not found");
}

mount(App, {
  props: {
    contentI18n: await content.createI18n("en", { en: english, ko: korean }),
    i18n: await createI18n("en"),
    liveAlternatives,
    liveDescriptionKey: selected.descriptionKey,
    liveEncounter: selected.encounter,
    liveI18n: await content.createI18n("en", selected.catalogs),
    timelineCatalog: await content.createI18n("en", { en: timelineEnglish, ko: timelineKorean }),
  },
  target,
});
