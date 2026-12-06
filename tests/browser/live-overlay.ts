import { dynamic } from "$project/tests/fixtures/dynamic-instructions/encounter";
import english from "$project/tests/fixtures/synthetic-example/en.toml?raw";
import { example } from "$project/tests/fixtures/synthetic-example/encounter";
import korean from "$project/tests/fixtures/synthetic-example/ko.toml?raw";
import { scene } from "$project/tests/fixtures/synthetic-example/scene";
import App from "$src/app.svelte";
import { content } from "$src/engine/content";
import { readCatalogs } from "$src/engine/content-catalog";
import type { sessionSchemas } from "$src/engine/session/session-schema";
import { createI18n } from "$src/i18n";
import type { Immutable } from "immer";
// The synthetic encounter has one trigger.
import { mount } from "svelte";
import type { z } from "zod";

const target = document.getElementById("app"),
  // Distinct IDs let the density fixture show six simultaneous rows.
  crowdedIds = Array.from({ length: 6 }, (_item, index) => `incoming${index + 1}`),
  crowdedRows = crowdedIds
    .map((id, index) => `event "${id}" ${10 + index} name="Incoming attack"`)
    .join("\n"),
  englishCatalog = content.readCatalog(english),
  koreanCatalog = content.readCatalog(korean),
  liveCatalogs = {
    en: {
      ...englishCatalog,
      messages: {
        ...englishCatalog.messages,
        sceneDescription: "Center circle; triangle left, image right",
        directionUnknown: "Direction unknown",
        moveLeft: "Move left",
        moveRight: "Move right",
      },
    },
    ko: {
      ...koreanCatalog,
      messages: {
        ...koreanCatalog.messages,
        sceneDescription: "중앙 원, 왼쪽 삼각형, 오른쪽 이미지",
        directionUnknown: "방향 알 수 없음",
        moveLeft: "왼쪽으로",
        moveRight: "오른쪽으로",
      },
    },
  },
  sceneEncounter = {
    ...example,
    encounterLogRules: [
      {
        ...example.encounterLogRules[0],
        alert: { instruction: scene, messageKey: "sceneDescription" },
      },
    ] as const,
  };
let liveEncounter: Immutable<z.input<typeof sessionSchemas.encounterSchema>> | typeof dynamic =
  sceneEncounter;
if (new URLSearchParams(globalThis.location.search).has("countdown")) {
  liveEncounter = {
    ...sceneEncounter,
    encounterLogRules: [
      {
        ...sceneEncounter.encounterLogRules[0],
        alert: { messageKey: "moveLeft", durationMs: 8000, countdownMs: 5100 },
      },
    ],
  };
}
if (new URLSearchParams(globalThis.location.search).has("dynamic")) {
  liveEncounter = dynamic;
}
if (new URLSearchParams(globalThis.location.search).has("transient")) {
  // Keep one alert visible while a short-lived icon is still decoding during a resize.
  liveEncounter = {
    ...sceneEncounter,
    encounterLogRules: [
      {
        ...sceneEncounter.encounterLogRules[0],
        alert: { instruction: scene, messageKey: "sceneDescription", durationMs: 10000 },
      },
      {
        id: "temporary",
        scope: "encounter",
        on: { eventKind: "StartsUsing", match: { abilityId: "ABCE" } },
        alert: { messageKey: "moveLeft", icon: "mechanic.move", durationMs: 500 },
      },
    ],
  };
}
if (new URLSearchParams(globalThis.location.search).has("crowded")) {
  liveEncounter = {
    ...sceneEncounter,
    timeline: `timeline 2 "Crowded example" {
      start "StartsUsing" id="ABCD"
      ${crowdedRows}
}`,
  };
}
if (target === null) {
  throw new Error("Test root not found");
}
mount(App, {
  props: {
    i18n: await createI18n("en"),
    liveContents: [
      {
        id: "primary",
        get encounter() {
          if (new URLSearchParams(globalThis.location.search).has("invalid-content")) {
            throw new Error("Encounter trigger IDs must be nonempty and unique");
          }
          return liveEncounter;
        },
        getI18n: content.lazyI18n("en", () => liveCatalogs),
      },
      ...(new URLSearchParams(globalThis.location.search).has("multiple")
        ? [
            {
              id: "field-watcher",
              encounter: {
                zoneId: "123",
                resetOn: [
                  { eventKind: "gameLog", match: { code: "0038", text: "clearSecondary" } },
                ],
                encounterLogRules: [
                  {
                    id: "field-alert",
                    scope: "encounter",
                    on: { eventKind: "StartsUsing", match: { abilityId: "ABCD" } },
                    alert: { messageKey: "sceneDescription" },
                  },
                ],
              },
              getI18n: content.lazyI18n("en", () =>
                readCatalogs({
                  en: '[messages]\nsceneDescription="Field watcher: stay clear"',
                  ko: '[messages]\nsceneDescription="필드 관측: 떨어지기"',
                }),
              ),
            },
          ]
        : []),
    ],
  },
  target,
});
