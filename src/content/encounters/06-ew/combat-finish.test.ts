import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it } from "vite-plus/test";

it.each([
  ["ew-alliance-aglaia", "104D", "104E", "emissary/main"],
  ["ew-alliance-euphrosyne", "10A9", "10AB", "althyk-and-nymeia/main"],
  ["ew-alliance-thaleia", "1169", "116A", "llymlaen/opening"],
  ["ew-dungeon-the-tower-of-zot", "E95", "E96", "sanduruva/opening"],
] as const)(
  "finishes %s on game-combat exit and starts the next arena",
  (id, first, next, phase) => {
    const entry = registry.find((candidate) => candidate.id === id);
    if (entry === undefined) {
      throw new Error(`Missing encounter ${id}`);
    }
    const run = encounterDriver(entry, id);
    run.next({ kind: "zoneSnapshot", zoneId: entry.zoneIds[0], elapsedMs: 0 });
    run.log(1000, `SystemLogMessage 29:80000001:7DC:0:${first}:F`);
    run.log(1100, "260 104:0:0:1:1");
    expect(run.upcoming().length).toBeGreaterThan(0);
    run.log(1200, "260 104:1:1:1:1");
    run.log(1300, "260 104:0:1:1:0");
    expect(run.upcoming().length).toBeGreaterThan(0);
    run.log(1500, "260 104:0:0:0:1");
    expect(run.session.structured?.frame.running).toBe(false);
    expect(run.upcoming()).toEqual([]);
    expect(run.tick(40000).alerts).toEqual([]);
    run.log(41000, `SystemLogMessage 29:80000001:7DC:0:${next}:F`);
    expect(run.session.structured?.frame.phaseId).toBe(phase);
  },
  5000,
);
