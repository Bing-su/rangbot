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

const localizeEncounter = async ({
    catalogs,
    descriptionKey,
    encounter,
    id,
    pilot,
  }: EncounterRegistration) => ({
    descriptionKey,
    encounter,
    i18n: await content.createI18n("en", catalogs),
    id,
    pilot,
  }),
  target = document.getElementById("app"),
  parameters = new URLSearchParams(globalThis.location.search);

if (target === null) {
  throw new Error("Application root not found");
}

// The acceptance pilot is an explicit opt-in and stays outside automatic game routing.
const registrations = parameters.has("pilot-test")
    ? [(await import("./content/pilots/acceptance")).acceptance]
    : registry,
  [selected, ...liveAlternatives] = await Promise.all(registrations.map(localizeEncounter)),
  i18n = await createI18n("en");

mount(App, {
  props: {
    i18n,
    liveAlternatives,
    liveDescriptionKey: selected?.descriptionKey,
    liveEncounter: selected?.encounter,
    liveI18n: selected?.i18n ?? i18n,
    livePilot: selected?.pilot,
  },
  target,
});
