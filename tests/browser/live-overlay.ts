// The synthetic encounter has one trigger.
import { mount } from "svelte";

import App from "../../src/app.svelte";
import dynamic from "../../src/content/encounters/00-misc/dynamic-instructions/encounter";
import english from "../../src/content/encounters/00-misc/synthetic-example/en.toml?raw";
import example from "../../src/content/encounters/00-misc/synthetic-example/encounter";
import korean from "../../src/content/encounters/00-misc/synthetic-example/ko.toml?raw";
import scene from "../../src/content/encounters/00-misc/synthetic-example/scene";
import content from "../../src/engine/content";
import createI18n from "../../src/i18n";

const target = document.getElementById("app"),
  catalogs = { en: english, ko: korean },
  liveCatalogs = {
    en: `${english}\nsceneDescription = "Center circle; triangle left, image right"\ndirectionUnknown = "Direction unknown"\nmoveLeft = "Move left"\nmoveRight = "Move right"`,
    ko: `${korean}\nsceneDescription = "중앙 원, 왼쪽 삼각형, 오른쪽 이미지"\ndirectionUnknown = "방향 알 수 없음"\nmoveLeft = "왼쪽으로"\nmoveRight = "오른쪽으로"`,
  },
  sceneEncounter = {
    ...example,
    triggers: [{ ...example.triggers[0], instruction: scene, messageKey: "sceneDescription" }],
  };
let liveEncounter: unknown = sceneEncounter;
if (new URLSearchParams(globalThis.location.search).has("dynamic")) {
  liveEncounter = dynamic;
}
if (new URLSearchParams(globalThis.location.search).has("crowded")) {
  liveEncounter = {
    ...sceneEncounter,
    entries: Array.from({ length: 6 }, (_item, index) => ({
      id: "incoming",
      offsetMs: 10_000 + index * 1000,
    })),
  };
}
if (target === null) {
  throw new Error("Test root not found");
}
mount(App, {
  props: {
    contentI18n: await content.createI18n("en", catalogs),
    i18n: await createI18n("en"),
    liveEncounter,
    liveI18n: await content.createI18n("en", liveCatalogs),
  },
  target,
});
