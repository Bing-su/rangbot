import { describe, expect, it } from "vite-plus/test";

import content from "../engine/content";
import encounterRouter from "../engine/encounter-router";
import verifyContent from "../engine/verify-content";
import registry from "./registry";

describe("bundled encounter registration", () => {
  it("routes each registered territory to its encounter with complete catalogs", async () => {
    const entries = registry,
      sourceId = "registry-test",
      initial = encounterRouter.create(
        entries.map(({ encounter, id }) => ({ encounter, id })),
        sourceId,
      );
    await Promise.all(
      entries.map(async (entry) => {
        const { state } = encounterRouter.step(initial, {
          elapsedMs: 0,
          kind: "zoneSnapshot",
          sequence: 1,
          sourceId,
          zoneId: initial.entries.find(({ id }) => id === entry.id)?.zoneId,
        });
        expect(state.selectedId).toBe(entry.id);
        await expect(verifyContent.inspect(entry.encounter, entry.catalogs)).resolves.toEqual({
          en: [],
          ko: [],
        });
        expect(content.inspectParameters(entry.catalogs)).toEqual([]);
      }),
    );
    expect(entries.map((entry) => entry.id)).toEqual(expect.arrayContaining(["e3n", "summerford"]));
  });
});
