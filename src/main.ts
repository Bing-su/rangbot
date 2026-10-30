import { mount } from "svelte";

// Apply Tailwind's generated styles before the application mounts.
// oxlint-disable-next-line import/no-unassigned-import
import "./lib/shadcn/styles.css";
import App from "./app.svelte";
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
  testMode = new URLSearchParams(globalThis.location.search).has("test"),
  liveCatalogs = { en: e3nEnglish, ko: e3nKorean };
let liveEncounter: unknown = undefined,
  liveDescriptionKey = "app.liveDescription";
if (testMode) {
  liveEncounter = testEncounter;
  liveDescriptionKey = "app.liveTestDescription";
  liveCatalogs.en = testEnglish;
  liveCatalogs.ko = testKorean;
}
if (target === null) {
  throw new Error("Application root not found");
}

mount(App, {
  props: {
    contentI18n: await content.createI18n("en", { en: english, ko: korean }),
    i18n: await createI18n("en"),
    liveDescriptionKey,
    liveEncounter,
    liveI18n: await content.createI18n("en", liveCatalogs),
  },
  target,
});
