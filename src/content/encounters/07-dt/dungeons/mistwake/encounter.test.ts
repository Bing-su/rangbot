import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-dungeon-mistwake");
if (entry === undefined) {
  throw new Error("Missing Mistwake registration");
}
const registration = entry;
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };

it("uses the observed first Catoblepas repeat before its nominal opening", () => {
  const run = encounterDriver(registration, "mistwake");
  run.next(combatInput.zone(1, 0, "522"));
  run.log(1000, "SystemLogMessage 29:80000001:7DC:0:14EA:F");
  const boss = { id: "40000001", name: "Treno Catoblepas" };
  run.log(124000, combatInput.action("A93F", boss));
  expect(run.upcoming().find(({ id }) => id.endsWith("/thunder-iii-11351"))).toMatchObject({
    remainingMs: 11100,
  });
});

it.each([
  ["14EA", "catoblepas", "thunder-ii-10223", 7300],
  ["14EB", "amdusias", "thunderclap-concerto-20253", 10300],
  ["14EC", "griffin", "high-volts-30229", 7900],
])("recovers arena %s at its seal and closes on unseal", (seal, boss, event, remainingMs) => {
  const run = encounterDriver(registration, "mistwake");
  run.next(combatInput.zone(1, 0, "522"));
  const entered = run.log(16000, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`);
  expect(entered.structured?.frame.phaseId).toBe(boss + "/arena");
  expect(run.upcoming().find(({ id }) => id.endsWith("/" + event))).toMatchObject({ remainingMs });
  run.log(17000, "SystemLogMessage 29:80000001:7DE:0:0:0");
  expect(run.upcoming()).toEqual([]);
});

it.each([
  ["en", "Treno Catoblepas", "Point laser away from rocks"],
  ["ko", "트레노 카토블레파스", "레이저가 바위를 향하지 않게 하기"],
])("warns the Ray of Lightning target and the party in %s", async (language, name, text) => {
  const run = encounterDriver(registration, "mistwake", language);
  const boss = { id: "40000001", name };
  run.next(combatInput.zone(1, 0, "522"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 19,
  });
  expect(run.log(100, combatInput.cast("AF19", boss, player)).alerts).toMatchObject([
    { dueMs: 100, messageKey: "pointLaserAwayFromRocks", severity: "alert" },
  ]);
  expect(run.log(200, combatInput.cast("AF19", boss, other)).alerts).toMatchObject([
    {
      dueMs: 200,
      messageKey: "global.stackOnPlayer",
      values: { player: other.name },
      severity: "alert",
    },
  ]);
  const i18n = await content.createI18n(language, registration.catalogs);
  expect(content.translate(i18n, "pointLaserAwayFromRocks")).toMatchObject({ text });
});
