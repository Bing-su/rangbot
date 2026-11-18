import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-trial-doomtrain");
if (registration === undefined) {
  throw new Error("Missing Hell on Rails");
}
const entry = registration;
const boss = { id: "40000001", name: "Doomtrain" };
const player = { id: "10000001", name: "Player" };
const hail = "40000020";
const train = "40000030";
const wipe = "Director 21:80000000:4000000F:00:00:00:00";
const koBoss = { ...boss, name: "글라시아 라볼라스" };

function driver(language = "en") {
  const run = encounterDriver(entry, "doomtrain", language);
  run.next(combatInput.zone(1, 0, "51B"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: jobIds.PLD,
  });
  return run;
}

function pull(run: ReturnType<typeof driver>) {
  run.log(100, "260 104:0:0:1:0");
  run.log(200, "260 104:0:1:0:1");
}

function move(id: string, x: number, y: number, moveType = "0000") {
  return `270 10E:${id}:0:00:${moveType}:${x}:${y}:0`;
}

it("enters the successful add exit before the timed failure route", () => {
  const run = driver();
  pull(run);
  expect(run.log(248000, combatInput.action("B24C", boss)).structured?.frame.phaseId).toBe(
    "train/car-four",
  );
  expect(run.upcoming().find(({ id }) => id.endsWith("/runaway-train-5151"))?.remainingMs).toBe(
    15100,
  );
  expect(run.tick(261200).structured?.frame.phaseId).toBe("train/car-four");
});

it.each([
  { language: "en", nameplateAt: undefined, enrageAt: 261200, source: boss },
  { language: "ko", nameplateAt: 252200, enrageAt: 252200, source: koBoss },
])(
  "branches to add enrage on the first available route in $language",
  ({ language, nameplateAt, enrageAt, source }) => {
    const run = driver(language);
    pull(run);
    expect(run.tick(enrageAt - 1).structured?.frame.phaseId).toBe("train/opening");
    const frame =
      nameplateAt === undefined
        ? run.tick(enrageAt)
        : run.log(
            nameplateAt,
            combatInput.nameToggle({ id: "40000010", name: "에테르 구체" }, "00"),
          );
    expect(frame.structured?.frame.phaseId).toBe("train/add-enrage");
    expect(
      run.upcoming().find(({ id }) => id.endsWith("/runaway-train-enrage-20193"))?.remainingMs,
    ).toBe(19300);
    expect(
      run.log(enrageAt + 4200, combatInput.action("B24C", source)).structured?.frame.phaseId,
    ).toBe("train/add-enrage");
  },
);

it.each([-800, 0, 800])("recovers and repeats car five with cast drift %sms", (drift) => {
  const run = driver();
  expect(run.log(1000, combatInput.action("B24F", boss)).structured?.frame.phaseId).toBe(
    "train/car-four",
  );
  expect(run.upcoming().find(({ id }) => id.endsWith("/arcane-revelation-5405"))?.remainingMs).toBe(
    7300,
  );
  run.log(2000, wipe);
  expect(run.log(3000, combatInput.action("B24C", boss)).structured?.frame.phaseId).toBeUndefined();
  expect(run.log(4000, combatInput.action("B257", boss)).structured?.frame.phaseId).toBe(
    "train/car-five-entry",
  );
  expect(run.tick(10700).structured?.frame.phaseId).toBe("train/car-five");
  const nextCycle = 116600 + drift;
  const repeat =
    drift === 0 ? run.tick(nextCycle) : run.log(nextCycle, combatInput.cast("B9A7", boss));
  expect(repeat.structured?.frame.phaseId).toBe("train/car-five");
  expect(run.upcoming().find(({ id }) => id.endsWith("/arcane-revelation-6049"))?.remainingMs).toBe(
    1400,
  );
});

it("predicts the add cleave from a personal data0 marker and current train pose", async () => {
  const run = driver();
  run.log(100, move(train, -400, -425, "0096"));
  const prefix = `TargetIcon 1B:${boss.id}:${boss.name}:0000:0000:0282:`;
  expect(run.log(200, prefix + "10000002:0000:0000").alerts).toEqual([]);
  const [alert] = run.log(220, prefix + player.id + ":0000:0000").alerts;
  expect(alert).toMatchObject({
    messageKey: "addTrainCleave",
    countdownMs: 7600,
    dueMs: 220,
    values: { direction: "ESE" },
  });
  const [en, ko] = await Promise.all([
    content.createI18n("en", entry.catalogs),
    content.createI18n("ko", entry.catalogs),
  ]);
  expect(content.translate(en, "addTrainCleave", { values: alert?.values })).toMatchObject({
    text: "Tank cleave on YOU from ESE",
  });
  expect(content.translate(ko, "addTrainCleave", { values: alert?.values })).toMatchObject({
    text: "광역 탱버 대상자 동남동 방향",
  });
});

function hailSetup() {
  const run = driver();
  run.log(100, combatInput.action("B24C", boss));
  run.log(200, combatInput.cast("B9A7", boss));
  run.log(210, `261 105:Add:${hail}:BNpcID:4A36`);
  return run;
}

it.each([
  ["B258", 7500, "hail.N"],
  ["B259", 10500, "hail.E"],
  ["B25A", 13500, "hail.S"],
])("reacts to the first observed Hail movement for %s", (ability, duration, key) => {
  const run = hailSetup();
  run.log(300, combatInput.action(ability, boss).replace(/^21\|/, "22|"));
  expect(run.log(500, move("40000021", 110, 250)).alerts).toEqual([]);
  expect(run.log(600, move(hail, 110, 250)).alerts).toMatchObject([
    { messageKey: key, dueMs: 600, durationMs: duration, countdownMs: duration },
  ]);
  expect(run.log(700, move(hail, 110, 250)).alerts).toEqual([]);
});

it("rearms Hail a second after the cast and preserves the previous landing side", () => {
  const run = hailSetup();
  run.log(300, combatInput.action("B259", boss));
  run.log(600, move(hail, 110, 250));
  run.log(12000, combatInput.cast("B25B", boss));
  expect(run.log(12999, move(hail, 100, 260)).alerts).toEqual([]);
  run.tick(13000);
  expect(run.log(13001, move(hail, 100, 260)).alerts).toMatchObject([
    { messageKey: "hail.S", dueMs: 13001, countdownMs: 10500 },
  ]);
});

it("delays Unlimited Express and Shockwave from their own packets", () => {
  const run = driver();
  expect(run.log(100, combatInput.cast("B237", boss)).alerts).toEqual([]);
  expect(run.tick(2799).alerts).toEqual([]);
  expect(run.tick(2800).alerts).toMatchObject([{ messageKey: "global.aoe", dueMs: 2800 }]);
  expect(run.log(3000, combatInput.action("B24E", boss)).alerts).toEqual([]);
  expect(run.tick(5700).alerts).toMatchObject([{ messageKey: "global.aoe", dueMs: 5700 }]);
});

it("recovers the success route on Shockwave after missing the add exit", () => {
  const run = driver();
  pull(run);
  expect(run.tick(262000).structured?.frame.phaseId).toBe("train/add-enrage");
  expect(run.log(263000, combatInput.action("B24F", boss)).structured?.frame.phaseId).toBe(
    "train/car-four",
  );
  expect(run.upcoming().find(({ id }) => id.endsWith("/arcane-revelation-5405"))?.remainingMs).toBe(
    7300,
  );
});

it("finds the fourth car from fresh Hail movement after mid-fight entry", () => {
  const run = driver();
  run.log(200, combatInput.cast("B9A7", boss));
  run.log(210, `261 105:Add:${hail}:BNpcID:4A36`);
  run.log(300, combatInput.action("B259", boss));
  expect(run.log(600, move(hail, 110, 250)).alerts).toMatchObject([
    { messageKey: "hail.E", dueMs: 600, countdownMs: 10500 },
  ]);
});
