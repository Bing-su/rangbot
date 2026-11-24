import { mount } from "svelte";

// Apply Tailwind's generated styles before the application mounts.
// oxlint-disable-next-line import/no-unassigned-import
import "./lib/shadcn/styles.css";
// Load the ACT palette after the generated component defaults.
// oxlint-disable-next-line import/no-unassigned-import
import "./settings/act-theme.css";
import App from "./app.svelte";
import type { EncounterRegistration } from "./content/registration";
import { registry } from "./content/registry";
import { content } from "./engine/content";
import { createI18n } from "./i18n";
import { yieldToBrowser } from "./lib/yield-to-browser";

const localizeEncounter = async ({ catalogs, encounter, id, zoneIds }: EncounterRegistration) => ({
    encounter,
    i18n: await content.createI18n("en", catalogs),
    id,
    zoneIds,
  }),
  target = document.getElementById("app");

if (target === null) {
  throw new Error("Application root not found");
}

const liveContents = await Promise.all(registry.map(localizeEncounter)),
  i18n = await createI18n("en");

// Finish every content catalog first, then allow input/layout work before mounting the settings UI.
await yieldToBrowser();

mount(App, {
  props: { i18n, liveContents },
  target,
});
