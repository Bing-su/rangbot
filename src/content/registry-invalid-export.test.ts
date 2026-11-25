import { expect, it } from "vite-plus/test";

import { registerEncounter } from "./registry";

it("rejects a discovered function that was not created by defineEncounter", () => {
  const path = "./encounters/00-misc/summerford-test/encounter.ts";
  expect(() => registerEncounter(path, () => ({ id: "summerford", zoneId: "86" }))).toThrow(
    `Expected an encounter exported with defineEncounter: ${path}`,
  );
}, 5000);
