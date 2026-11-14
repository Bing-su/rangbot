import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const boss = (name: string) => ({ id: "40000001", name });
const marker = (id: string) => `TargetIcon 1B:10FF0001:Player:0000:0000:${id}:0000:0000:0000`;

// Source Responses.spread() is info; R6S Lightning Storm explicitly requests alert.
it.each([
  ["r1s", "4CA", marker("0178"), "info"],
  ["r2n", "4CB", combatInput.cast("917A", boss("Honey B. Lovely")), "info"],
  ["r4n", "4CF", marker("0159"), "info"],
  ["r5n", "4E8", combatInput.cast("A702", boss("Dancing Green")), "info"],
  ["r5n", "4E8", combatInput.cast("A703", boss("Dancing Green")), "info"],
  ["r6n", "4EA", combatInput.cast("A675", boss("Sugar Riot")), "info"],
  ["r6s", "4EB", marker("025A"), "alert"],
  ["r8n", "4EE", marker("0178"), "info"],
  ["r12s", "52F", combatInput.cast("B529", boss("Lindwurm")), "info"],
  ["jeuno-first-walk", "4E0", marker("00D7"), "info"],
  ["jeuno-first-walk", "4E0", marker("01F3"), "info"],
  ["jeuno-first-walk", "4E0", marker("0137"), "info"],
])("preserves %s spread presentation for %s: %s", (name, zoneId, line, severity) => {
  const id = name === "jeuno-first-walk" ? `dt-alliance-${name}` : `dt-raid-${name}`;
  const registration = registry.find((entry) => entry.id === id);
  if (registration === undefined) {
    throw new Error(`Missing ${id}`);
  }
  const run = encounterDriver(registration, "spread-presentation");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId });
  run.log(0, "ChangePrimaryPlayer 02:10FF0001:Player");
  expect(run.log(1000, line).alerts).toMatchObject([
    {
      messageKey: "global.spread",
      speechKey: "global.spread",
      severity,
      durationMs: 3000,
      dueMs: 1000,
    },
  ]);
  expect(run.failures).toEqual([]);
});
