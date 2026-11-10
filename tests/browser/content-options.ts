import { compileEncounter } from "$src/content/compile-encounter";
import { content } from "$src/engine/content";
import { createI18n } from "$src/i18n";
import ContentOptions from "$src/lib/settings/content-options.svelte";
import { settingsController } from "$src/lib/settings/settings-controller.svelte";
import { mount } from "svelte";

// Exercise the common renderer in the application's visual system with unrelated content.
// oxlint-disable-next-line import/no-unassigned-import
import "$src/lib/shadcn/styles.css";

const target = document.getElementById("app");
if (target === null) {
  throw new Error("Test root not found");
}
const registrations = ["first", "second"].map((id) => {
  const catalog = `[settings]\ntitle="${id}"\nstrategy="Strategy"\nlong="Choose the direction used by your group. This deliberately long description tests wrapping without changing the renderer or controller."\nnorth="North"\nsouth="South"\nwest="West"\nunavailable="Not available in this content."\nenabled="Enable reminder"`;
  return compileEncounter(
    {
      id,
      zoneId: "123",
      settings: {
        titleKey: "title",
        groups: [{ id: "ungrouped", labelKey: "title" }],
        options: [
          {
            id: "strategy",
            kind: "select",
            groupId: "ungrouped",
            labelKey: "strategy",
            descriptionKey: "long",
            defaultValue: "south",
            choices: [
              { value: "north", labelKey: "north" },
              { value: "south", labelKey: "south" },
              { value: "west", labelKey: "west", unavailableReasonKey: "unavailable" },
            ],
          },
          { id: "enabled", kind: "boolean", labelKey: "enabled", defaultValue: true },
        ],
      },
    },
    undefined,
    { en: catalog, ko: catalog },
  );
});
const i18n = await createI18n("en");
for (const entry of registrations) {
  i18n.addResourceBundle(
    "en",
    `content:${entry.id}`,
    content.readCatalog(entry.catalogs.en).settings,
  );
}
const preferences = settingsController.create({
  diagnostic: () => undefined,
  languages: () => ({ uiLanguage: "en", contentLanguage: "ko" }),
  hasHost: () => false,
  hasInput: () => false,
  setContext: () => undefined,
});
preferences.load();
mount(ContentOptions, {
  target,
  props: { preferences, uiTranslate: i18n.getFixedT("en"), registrations },
});
