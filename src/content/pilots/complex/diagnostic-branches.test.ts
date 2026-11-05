import { compileEncounter } from "$src/content/compile-encounter";
import { replay } from "$src/engine/replay";
import { expect, it, vi } from "vite-plus/test";

import english from "./en.toml?raw";
import { grandCross } from "./grand-cross";
import grandCrossTimeline from "./grand-cross.kdl?raw";
import { helloWorld } from "./hello-world";
import helloWorldTimeline from "./hello-world.kdl?raw";
import korean from "./ko.toml?raw";

vi.setConfig({ testTimeout: 5000 });

const catalogs = { en: english, ko: korean },
  zone = { kind: "zoneSnapshot", zoneId: "123", elapsedMs: 0, sequence: 1 },
  gain = (effect: string, seconds: number) => ({
    kind: "log",
    elapsedMs: 1,
    sequence: 2,
    line: `[12:00:00.000] StatusAdd 1A:${effect}:Effect:${seconds}.00:40000001:Boss:10FF0001:Player:00:50000:50000`,
  });

it("does not call a known non-break regression insufficient evidence", () => {
  const definition = helloWorld.define({ language: "en", playerId: "10FF0001" }, "123"),
    { encounter } = compileEncounter(
      {
        ...definition,
        initialState: () => ({
          ...definition.initialState(),
          patchCount: 2,
          regression: { "10FF0001": "local" as const },
        }),
      },
      helloWorldTimeline,
      catalogs,
    ),
    { current } = replay.run(encounter, [zone, gain("DC9", 6)]);
  expect(current.contentFailures).toEqual([]);
  expect(current.alertChanges).toEqual([]);
  expect(current.ruleTrace.filter(({ ruleId }) => ruleId === "hw-break")).toMatchObject([
    { reason: "committed" },
  ]);
});

it("keeps the raidwide without an evidence warning when no short personal call applies", () => {
  const definition = grandCross.define({ language: "en", playerId: "10FF0001" }, "123"),
    { encounter } = compileEncounter(
      {
        ...definition,
        initialState: () => ({
          ...definition.initialState(),
          firstShort: true,
          truths: [true, true, true, true],
        }),
      },
      grandCrossTimeline,
      catalogs,
    ),
    { current } = replay.run(encounter, [
      zone,
      gain("15A7", 70),
      { kind: "tick", elapsedMs: 101, sequence: 3 },
    ]);
  expect(current.contentFailures).toEqual([]);
  expect(current.alertChanges).toMatchObject([
    { kind: "upsert", alert: { messageKey: "raidwide" } },
  ]);
  expect(current.ruleTrace.filter(({ ruleId }) => ruleId === "gc-early")).toMatchObject([
    { reason: "committed" },
  ]);
});
