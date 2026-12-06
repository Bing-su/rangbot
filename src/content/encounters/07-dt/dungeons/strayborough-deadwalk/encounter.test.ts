import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-dungeon-strayborough-deadwalk");
if (entry === undefined) {
  throw new Error("Missing Strayborough Deadwalk registration");
}
const registration = entry;
const player = { id: "10000001", name: "Player" };
const ally = { id: "10000002", name: "Ally" };

it.each([
  ["13F2", "leonogg", "falling-nightmare-cast-10182", 3200],
  ["13F3", "jack", "tea-awhirl-20221", 7100],
  ["13F4", "traumerei", "bitter-regret-sides-30221", 7100],
])("recovers %s on seal and stops on unseal", (seal, phase, row, remainingMs) => {
  const run = encounterDriver(registration, "strayborough-deadwalk");
  run.next(combatInput.zone(1, 0, "4B4"));
  const recovered = run.log(16000, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`);
  expect(recovered.structured?.frame.phaseId).toBe(phase + "/opening");
  expect(run.upcoming().find(({ id }) => id.endsWith("/" + row))?.remainingMs).toBe(remainingMs);
  run.log(17000, "SystemLogMessage 29:80000001:7DE:0:0:0");
  expect(run.upcoming()).toEqual([]);
});

it("keeps a narrow first entry and corrects later repeats up to thirty seconds away", () => {
  const run = encounterDriver(registration, "strayborough-deadwalk");
  run.next(combatInput.zone(1, 0, "4B4"));
  run.log(1000, "SystemLogMessage 29:80000001:7DC:0:13F2:F");
  const leonogg = {
    id: "40000001",
    name: "His Royal Headness Leonogg I",
  };
  const teamSpirit = () => combatInput.action("8EAF", leonogg);
  expect(run.log(95000, teamSpirit()).structured?.frame.phaseId).toBe("leonogg/opening");
  expect(run.log(103000, teamSpirit()).structured?.frame.phaseId).toBe("leonogg/rotation");
  const charge = () =>
    run.upcoming().find(({ id }) => id.endsWith("/spirited-charge-11085"))?.remainingMs;
  expect(charge()).toBe(5100);
  run.log(172300, teamSpirit());
  expect(charge()).toBe(5100);
  run.tick(251600);
  expect(charge()).toBe(5100);
  run.log(261600, teamSpirit());
  expect(charge()).toBe(5100);
});

it.each([
  ["en", "Träumerei", "Stay a ghost"],
  ["ko", "트로이메라이", "유령 상태 유지"],
])("uses only the player's ghost status for %s warnings", async (language, source, text) => {
  const run = encounterDriver(registration, "strayborough-deadwalk", language);
  run.next(combatInput.zone(1, 0, "4B4"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 19,
  });
  const boss = { id: "40000001", name: source };
  const flesh = combatInput.cast("911C", boss);
  const ghost = combatInput.cast("9119", boss);
  run.log(1000, combatInput.gain("F6D", boss, ally));
  expect(run.log(1100, flesh).alerts).toMatchObject([
    { messageKey: "becomeGhost", severity: "alert" },
  ]);
  run.log(2000, combatInput.gain("F6D", boss, player));
  expect(run.log(2100, flesh).alerts).toMatchObject([
    { messageKey: "stayGhost", severity: "info" },
  ]);
  expect(run.log(2200, ghost).alerts).toMatchObject([
    { messageKey: "clearGhost", severity: "alert" },
  ]);
  run.log(
    3000,
    `StatusRemove 1E:F6D:Ghostly Guise:0.00:${boss.id}:${boss.name}:${player.id}:${player.name}:00:50000:50000`,
  );
  expect(run.log(3100, ghost).alerts).toMatchObject([
    { messageKey: "avoidGhostTiles", severity: "info" },
  ]);
  const i18n = await content.createI18n(language, registration.catalogs);
  expect(content.translate(i18n, "stayGhost")).toMatchObject({ text });
});

const lines = (x: string) =>
  `StartsCasting 14:40000002:Stray Phantagenitrix:91DC:Action:E0000000::2.00:${x}:100:0:0`;

it("switches line patterns on observed hits and uses the casting add's side", () => {
  const run = encounterDriver(registration, "strayborough-deadwalk");
  run.next(combatInput.zone(1, 0, "4B4"));
  const boss = { id: "40000001", name: "Träumerei" };
  expect(run.log(1000, lines("154")).alerts).toMatchObject([
    { messageKey: "dodgeLines", dueMs: 1000 },
  ]);
  expect(run.log(2000, lines("154")).alerts).toEqual([]);
  run.log(3000, combatInput.action("910D", boss));
  expect(run.log(3100, lines("154")).alerts).toMatchObject([
    { messageKey: "global.goLeft", dueMs: 3100 },
  ]);
  expect(run.log(3200, lines("142")).alerts).toEqual([]);
  expect(run.log(4100, lines("142")).alerts).toMatchObject([
    { messageKey: "global.goRight", dueMs: 4100 },
  ]);
  run.log(11000, combatInput.action("911C", boss));
  expect(run.log(11100, lines("154")).alerts).toMatchObject([
    { messageKey: "dodgeLines", dueMs: 11100 },
  ]);
});

it("waits for a line cast with a coordinate before choosing a side", () => {
  const run = encounterDriver(registration, "strayborough-deadwalk");
  run.next(combatInput.zone(1, 0, "4B4"));
  run.log(1000, combatInput.action("910D", { id: "40000001", name: "Träumerei" }));
  const incomplete = run.log(1100, lines(""));
  expect(incomplete.alerts).toEqual([]);
  expect(run.log(1101, lines("154")).alerts).toMatchObject([{ messageKey: "global.goLeft" }]);
});
