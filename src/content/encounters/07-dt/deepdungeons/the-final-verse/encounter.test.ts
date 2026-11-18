import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { router } from "$src/engine/encounter-router";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-deep-dungeon-the-final-verse");
if (entry === undefined) {
  throw new Error("Missing the Final Verse");
}
const registration = entry;
const grief = { id: "40000001", name: "드높은 비애" };
const eater = { id: "40000002", name: "잠식된 죄식자" };
const player = { id: "10000001", name: "Player" };

function driver() {
  const run = encounterDriver(registration, "the-final-verse", "ko");
  run.next(combatInput.zone(1, 0, "50A"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 24,
  });
  return run;
}

it.each(["50A", "535"])("uses both bosses' triggers in territory %s", (zone) => {
  const { id, zoneIds, encounter } = registration;
  const sourceId = "the-final-verse";
  const initial = router.create([{ id, zoneIds, encounter }], sourceId, { logLanguage: "ko" });
  const entered = router.step(initial, { sourceId, ...combatInput.zone(1, 0, zone) }).state;
  const result = router.step(entered, {
    sourceId,
    imported: false,
    ...combatInput.log(2, 100, combatInput.gain("9F6", eater, grief)),
  }).state;
  expect(result.session.alerts).toMatchObject([
    { messageKey: "bossHpDifference", severity: "alarm" },
  ]);
});

it("uses the second telegraph to announce the whole pair and clears the pair on resolution", () => {
  const run = driver();
  expect(run.log(100, combatInput.cast("AC1D", grief)).alerts).toEqual([]);
  expect(run.log(200, combatInput.cast("AC27", eater)).alerts).toMatchObject([
    { messageKey: "combo", durationMs: 9000, values: { first: "ball", second: "sides" } },
  ]);
  run.log(10000, combatInput.action("AC29", eater));
  expect(run.log(10100, combatInput.cast("AC22", eater)).alerts).toEqual([]);
  expect(run.log(10200, combatInput.cast("AC26", grief)).alerts).toMatchObject([
    { messageKey: "combo", values: { first: "middle", second: "chains" } },
  ]);
});

it("replaces the Vengeance warning and retains the ten-second lead", () => {
  const run = driver();
  run.log(100, combatInput.gain("11CF", eater, player, "00", 14));
  run.log(2500, combatInput.gain("11D0", grief, player, "00", 20));
  expect(run.tick(4100).alerts).toEqual([]);
  expect(run.tick(12499).alerts).toEqual([]);
  expect(run.tick(12500).alerts).toMatchObject([{ messageKey: "refreshVengeance", dueMs: 12500 }]);
});

const exaflare = (x: number, y: number) =>
  "264 108:40000003:AC2E:00000664:1:" + x + ":" + y + ":0:0:1234ABCD";

it("reads four distinct exaflare origins before composing front/right advice", () => {
  const run = driver();
  run.log(100, combatInput.action("AC2A", grief));
  run.log(200, combatInput.action("AC2B", grief));
  const warmup = [
    exaflare(-618, -288),
    exaflare(-618, -288),
    exaflare(-612, -294),
    exaflare(-606, -300),
  ];
  expect(warmup.flatMap((line, index) => run.log(300 + index * 100, line).alerts)).toEqual([]);
  expect(run.log(700, exaflare(-599, -306)).alerts).toMatchObject([
    { messageKey: "abyssalPreview", values: { frontBack: "front", leftRight: "right" } },
  ]);
  expect(run.log(1000, combatInput.cast("AC2F", grief)).alerts).toMatchObject([
    {
      messageKey: "abyssalDodge",
      values: { frontBack: "front", leftRight: "right" },
      durationMs: 16000,
    },
  ]);
});

const wall = (x: number, y: number) => "263 107:40000004:AC33:" + x + ":" + y + ":0:0";

it.each([
  [-595, "NNW"],
  [-605, "NNE"],
])("reads the initial wall rotation from the second distinct bearing at %s", (secondX, safe) => {
  const run = driver();
  run.log(100, wall(-600, -310));
  expect(run.log(150, wall(-600, -310)).alerts).toEqual([]);
  expect(run.log(200, wall(secondX, -308.66)).alerts).toMatchObject([
    { messageKey: "dodgeWalls", values: { direction: safe } },
  ]);
  expect(run.log(300, wall(-590, -300)).alerts).toEqual([]);
  run.log(1000, combatInput.action("AC34", eater));
  expect(run.log(1100, wall(-600, -310)).alerts).toEqual([]);
  expect(run.log(1200, wall(secondX, -308.66)).alerts).toMatchObject([
    { messageKey: "dodgeWalls", values: { direction: safe } },
  ]);
});
