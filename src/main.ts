import { mount } from "svelte";

// Apply Tailwind's generated styles before the application mounts.
// oxlint-disable-next-line import/no-unassigned-import
import "./lib/shadcn/styles.css";
import App from "./app.svelte";
import e3n from "./engine/candidates/e3n";
import e3nEnglish from "./engine/candidates/e3n.en.toml?raw";
import e3nKorean from "./engine/candidates/e3n.ko.toml?raw";
import testEncounter from "./engine/candidates/test";
import testEnglish from "./engine/candidates/test.en.toml?raw";
import testKorean from "./engine/candidates/test.ko.toml?raw";
import content from "./engine/content";
import english from "./engine/fixtures/example.en.toml?raw";
import korean from "./engine/fixtures/example.ko.toml?raw";
import createI18n from "./i18n";

const target = document.getElementById("app"),
  parameters = new URLSearchParams(globalThis.location.search),
  autoMode = parameters.has("auto"),
  testMode = parameters.has("test") || autoMode,
  liveCatalogs = { en: e3nEnglish, ko: e3nKorean };
let liveEncounter: unknown = undefined,
  liveDescriptionKey = "app.liveDescription",
  liveAlternatives: {
    id: string;
    encounter: unknown;
    i18n: Awaited<ReturnType<typeof content.createI18n>>;
    descriptionKey: string;
  }[] = [];
if (testMode) {
  liveEncounter = testEncounter;
  liveDescriptionKey = "app.liveTestDescription";
  liveCatalogs.en = testEnglish;
  liveCatalogs.ko = testKorean;
}
if (autoMode) {
  liveAlternatives = [
    {
      descriptionKey: "app.liveDescription",
      encounter: e3n,
      i18n: await content.createI18n("en", { en: e3nEnglish, ko: e3nKorean }),
      id: "e3n",
    },
  ];
}
if (target === null) {
  throw new Error("Application root not found");
}

mount(App, {
  props: {
    contentI18n: await content.createI18n("en", { en: english, ko: korean }),
    i18n: await createI18n("en"),
    liveAlternatives,
    liveDescriptionKey,
    liveEncounter,
    liveI18n: await content.createI18n("en", liveCatalogs),
  },
  target,
});
