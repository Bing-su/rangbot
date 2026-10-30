import { mount } from "svelte";

import App from "../../src/app.svelte";
import e3nEnglish from "../../src/engine/candidates/e3n.en.toml?raw";
import e3nKorean from "../../src/engine/candidates/e3n.ko.toml?raw";
import content from "../../src/engine/content";
import english from "../../src/engine/fixtures/example.en.toml?raw";
import korean from "../../src/engine/fixtures/example.ko.toml?raw";
import createI18n from "../../src/i18n";

// Match the application styles when inspecting translated content.
// oxlint-disable-next-line import/no-unassigned-import
import "../../src/lib/shadcn/styles.css";

const target = document.getElementById("app"),
  missing = new URLSearchParams(globalThis.location.search).has("missing"),
  fallback = new URLSearchParams(globalThis.location.search).has("fallback"),
  catalogs = { en: english, ko: korean };
if (target === null) {
  throw new Error("Test root not found");
}
if (missing) {
  catalogs.en = "[messages]";
  catalogs.ko = "[messages]";
}
if (fallback) {
  catalogs.ko = "[messages]";
}
mount(App, {
  props: {
    contentI18n: await content.createI18n("ko", catalogs),
    i18n: await createI18n("ko"),
    liveI18n: await content.createI18n("ko", { en: e3nEnglish, ko: e3nKorean }),
  },
  target,
});
