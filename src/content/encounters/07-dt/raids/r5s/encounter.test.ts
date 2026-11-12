import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-raid-r5s");
if (entry === undefined) {
  throw new Error("Missing R5S");
}
const registration = entry;
const boss = { id: "40000001", name: "Dancing Green" };
const frog = { id: "40000002", name: "Frogtourage" };
const player = { id: "10FF0001", name: "Player" };
const other = { id: "10FF0002", name: "Other" };

function driver() {
  const run = encounterDriver(registration, "r5s");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4E9" });
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 24,
  });
  return run;
}
const cast = (id: string) => combatInput.cast(id, boss);

it("consumes the stored side on the next Twist and renders its localized instruction", async () => {
  const run = driver();
  expect(run.log(100, cast("A781")).alerts).toMatchObject([{ messageKey: "stored.lightParty" }]);
  const [alert] = run.log(200, cast("A735")).alerts;
  expect(alert).toMatchObject({
    messageKey: "twist.lightParty",
    durationMs: 10000,
    dueMs: 200,
    values: { direction: "E", hits: 3 },
  });
  if (alert === undefined) {
    throw new Error("Missing Twist call");
  }
  const locale = await content.createI18n("ko", registration.catalogs);
  expect(content.translate(locale, alert.messageKey, { values: alert.values })).toMatchObject({
    text: "동 시작 (3번 공격) => 힐러 그룹",
  });
  expect(run.log(300, cast("A4DF")).alerts).toMatchObject([{ messageKey: "twist.unknown" }]);
});

it("uses the original cleanse and bait warning times in both Disco sections", () => {
  const run = driver();
  run.log(100, cast("A756"));
  expect(run.log(200, combatInput.gain("116D", boss, player, "00", 23.5)).alerts).toMatchObject([
    { messageKey: "shortBurn", durationMs: 7000 },
  ]);
  expect(run.tick(18699).alerts).toEqual([]);
  expect(run.tick(18700).alerts).toMatchObject([{ messageKey: "cleanse", countdownMs: 5000 }]);
  run.log(30000, cast("A756"));
  expect(run.log(30100, combatInput.gain("116D", boss, player, "00", 9)).alerts).toMatchObject([
    { messageKey: "cleanse", durationMs: 9000 },
  ]);
  expect(run.tick(41099).alerts).toEqual([]);
  expect(run.tick(41100).alerts).toMatchObject([{ messageKey: "bait", durationMs: 8000 }]);
});

it("counts both Wavelength groups independently and reminds five seconds before expiry", () => {
  const run = driver();
  run.log(100, combatInput.gain("116E", boss, other, "00", 40.5));
  run.log(200, combatInput.gain("116F", boss, other, "00", 45.5));
  expect(run.log(300, combatInput.gain("116E", boss, player, "00", 25.5)).alerts).toMatchObject([
    { messageKey: "mergeOrder.first", durationMs: 25500 },
  ]);
  expect(run.log(400, combatInput.gain("116F", boss, player, "00", 30.5)).alerts).toMatchObject([
    { messageKey: "mergeOrder.second", durationMs: 30500 },
  ]);
  expect(run.tick(20799).alerts).toEqual([]);
  expect(run.tick(20800).alerts).toMatchObject([{ messageKey: "merge", dueMs: 20800 }]);
});

it("preserves the eight directions in cast order and consumes them before the next dance", () => {
  const run = driver();
  const ids = ["A70C", "A70A", "A70D", "A70B", "A70B", "A70D", "A70A", "A70C"];
  for (const [index, id] of ids.entries()) {
    run.log(100 + index, combatInput.cast(id, frog));
  }
  expect(run.log(200, cast("A390")).alerts).toMatchObject([
    {
      messageKey: "dance",
      durationMs: 18000,
      values: {
        d1: "W",
        d2: "N",
        d3: "E",
        d4: "S",
        d5: "S",
        d6: "E",
        d7: "N",
        d8: "W",
      },
    },
  ]);
  expect(run.log(300, cast("A76A")).alerts).toMatchObject([
    { messageKey: "unknown", durationMs: 23000 },
  ]);
});

it("resolves the two clone waves, the boss cleave and the combined final direction", () => {
  const run = driver();
  const right = combatInput.cast("A775", frog).slice(0, -1) + Math.PI / 2;
  const left = combatInput.cast("A776", frog).slice(0, -1) + -Math.PI / 2;
  const waves = [[right, left], [right, left], [cast("A724")], [right, cast("A725"), left]];
  const alerts = waves.map((wave, index) =>
    wave.flatMap((line, castIndex) => run.log((index + 1) * 100 + castIndex, line).alerts),
  );
  expect(alerts.map((wave) => wave.map(({ values }) => values?.dir))).toEqual([
    ["N"],
    ["N"],
    ["W"],
    ["NNE"],
  ]);
});
