import { mount } from "svelte";

// Apply Tailwind's generated styles before the application mounts.
// oxlint-disable-next-line import/no-unassigned-import
import "./lib/shadcn/styles.css";
// Load the ACT palette after the generated component defaults.
// oxlint-disable-next-line import/no-unassigned-import
import "./settings/act-theme.css";
import App from "./app.svelte";
import { registry } from "./content/registry";
import { content } from "./engine/content";
import { createI18n } from "./i18n";
import { yieldToBrowser } from "./lib/yield-to-browser";
import { languagePreferences } from "./settings/language-preferences";

const target = document.getElementById("app");

if (target === null) {
  throw new Error("Application root not found");
}

const systemLanguage = languagePreferences.fromBrowser(navigator.languages);
const liveContents = registry.map((entry) => ({
  get encounter() {
    return entry.encounter;
  },
  getI18n: content.lazyI18n(systemLanguage, () => entry.catalogs),
  id: entry.id,
  zoneIds: entry.zoneIds,
}));
const i18n = await createI18n(systemLanguage);

// Allow pending layout/input before mounting the settings UI.
await yieldToBrowser();

mount(App, {
  props: { i18n, liveContents },
  target,
});
