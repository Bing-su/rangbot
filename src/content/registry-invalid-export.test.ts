import { expect, it } from "vite-plus/test";

import { defineEncounter } from "./compile-encounter";
import { settings } from "./encounters/07-dt/raids/r12s/settings";
import { registerEncounter } from "./registry";

it("rejects a discovered function that was not created by defineEncounter", () => {
  const path = "./encounters/00-misc/summerford-test/encounter.ts";
  expect(() => registerEncounter(path, () => ({ id: "summerford", zoneId: "86" }))).toThrow(
    `Expected an encounter exported with defineEncounter: ${path}`,
  );
}, 5000);

it("discovers encounter metadata before binding its rules", () => {
  const encounter = defineEncounter({
    id: "lazy-content",
    zoneId: "0086",
    triggers: [{ id: "", eventKind: "StartsUsing" }],
  });
  const entry = registerEncounter("./encounters/00-misc/summerford-test/encounter.ts", encounter);
  expect(entry.id).toBe("lazy-content");
  expect(entry.zoneIds).toEqual(["86"]);
  expect(() => entry.encounter).toThrow("Encounter trigger IDs must be nonempty and unique");
}, 5000);

it("reads settings translations without binding the encounter triggers", () => {
  const encounter = defineEncounter({
    id: "invalid-r12s",
    zoneId: "52F",
    settings,
    triggers: [{ id: "", eventKind: "StartsUsing" }],
  });
  const entry = registerEncounter("./encounters/07-dt/raids/r12s/encounter.ts", encounter);
  expect(entry.catalogs.en.settings.title).toBe("R12S · Lindwurm");
  expect(() => entry.encounter).toThrow("Encounter trigger IDs must be nonempty and unique");
}, 5000);
