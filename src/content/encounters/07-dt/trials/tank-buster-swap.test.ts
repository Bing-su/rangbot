import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const player = { id: "10000001", name: "Player" };

it.each([
  ["dt-trial-zoraal-ja-ex", "4B1", "993E", "Zoraal Ja"],
  ["dt-trial-queen-eternal-ex", "4DB", "A00A", "Queen Eternal"],
  ["dt-trial-shinryu-un", "55C", "C478", "Shinryu"],
] as const)("retains the %s tank swap without a recipient", async (id, zone, abilityId, name) => {
  const registration = registry.find((entry) => entry.id === id);
  if (registration === undefined) {
    throw new Error(`Missing ${id}`);
  }
  const run = encounterDriver(registration, id);
  run.next(combatInput.zone(1, 0, zone));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: jobIds.PLD,
  });
  const boss = { id: "40000001", name };
  expect(run.log(100, combatInput.cast(abilityId, boss)).alerts).toMatchObject([
    { messageKey: "global.tankSwap", speechKey: "global.tankSwap", severity: "alarm", dueMs: 100 },
  ]);
  expect(run.log(200, combatInput.cast(abilityId, boss, boss)).alerts).toMatchObject([
    { messageKey: "global.tankSwap", severity: "alarm", dueMs: 200 },
  ]);
  expect(run.log(300, combatInput.cast(abilityId, boss, player)).alerts).toMatchObject([
    { messageKey: "global.tankBusterOnYou", severity: "alert", dueMs: 300 },
  ]);
  const translator = await content.createI18n("en", registration.catalogs);
  expect(content.translate(translator, "global.tankSwap", { language: "en" }).text).toBe(
    "Tank Swap!",
  );
  expect(content.translate(translator, "global.tankSwap", { language: "ko" }).text).toBe("탱 교대");
});
