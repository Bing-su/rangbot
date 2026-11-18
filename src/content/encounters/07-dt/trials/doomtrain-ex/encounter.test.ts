import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-trial-doomtrain-ex");
if (registration === undefined) {
  throw new Error("Missing Hell on Rails (Extreme)");
}
const entry = registration;
const boss = { id: "40000001", name: "Doomtrain" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const koBoss = { ...boss, name: "글라시아 라볼라스" };
const hail = "40000020";
const train = "40000030";

function driver(language = "en") {
  const run = encounterDriver(entry, "doomtrain-ex", language);
  run.next(combatInput.zone(1, 0, "51C"));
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

function marker(id: string, target = boss) {
  return `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
}

function move(id: string, x: number, y: number, type = "0000") {
  return `270 10E:${id}:0:00:${type}:${x}:${y}:0`;
}

function turret(x: number) {
  return `StartsCasting 14:40000010:Kinematic Turret:B271:Electray:E0000000::3.0:${x}:0:0:0`;
}

it("warns two seconds before the first Third Rail and calls movement on the hit", () => {
  const run = driver();
  pull(run);
  expect(run.log(200000, combatInput.action("B24C", boss)).structured?.frame.phaseId).toBe(
    "train/restored",
  );
  expect(run.tick(268999).alerts).toEqual([]);
  expect(run.tick(269000).alerts).toMatchObject([
    { messageKey: "global.baitPuddles", dueMs: 269000 },
  ]);
  expect(
    run.log(271000, combatInput.action("B261", boss).replace(/^21\|/, "22|")).alerts,
  ).toMatchObject([{ messageKey: "global.move", severity: "alert", dueMs: 271000 }]);
});

it.each([true, false])("uses the add enrage route with an early name toggle: %s", (early) => {
  const run = driver("ko");
  pull(run);
  const enrageAt = early ? 225200 : 235000;
  expect(run.tick(enrageAt - 1).structured?.frame.phaseId).toBe("train/opening");
  const frame = early
    ? run.log(enrageAt, combatInput.nameToggle({ id: "40000010", name: "에테르 구체" }, "00"))
    : run.tick(enrageAt);
  expect(frame.structured?.frame.phaseId).toBe("train/add-enrage");
  expect(
    run.upcoming().find(({ id }) => id.endsWith("/runaway-train-enrage-20193"))?.remainingMs,
  ).toBe(19300);
  expect(
    run.log(frame.elapsedMs + 4200, combatInput.action("B24C", koBoss)).structured?.frame.phaseId,
  ).toBe("train/add-enrage");
});

it.each([
  ["B283", "/lightning-burst-5433", 9900],
  ["B284", "/derail-6831", 11100],
  ["B285", "/derail-7602", 11600],
])(
  "recovers the restored schedule from %s without using an ambiguous action",
  (id, next, remaining) => {
    const run = driver();
    expect(
      run.log(100, combatInput.action("B257", boss)).structured?.frame.phaseId,
    ).toBeUndefined();
    expect(
      run.log(200, combatInput.action("B24C", boss)).structured?.frame.phaseId,
    ).toBeUndefined();
    expect(run.log(300, combatInput.action(id, boss)).structured?.frame.phaseId).toBe(
      "train/restored",
    );
    expect(run.upcoming().find(({ id: value }) => value.endsWith(next))?.remainingMs).toBe(
      remaining,
    );
  },
);

it("stores partners, prepends the observed turret side on car two, and warns for tankbusters", async () => {
  const run = driver();
  run.log(100, combatInput.cast("B237", boss));
  run.log(200, combatInput.cast("B260", boss));
  run.log(300, turret(90));
  const [alert] = run.log(400, combatInput.cast("B266", boss)).alerts;
  expect(alert).toMatchObject({ messageKey: "expressSecondCar", durationMs: 11100, dueMs: 400 });
  const [en, ko] = await Promise.all([
    content.createI18n("en", entry.catalogs),
    content.createI18n("ko", entry.catalogs),
  ]);
  const options = { values: alert?.values };
  expect(content.translate(en, "expressSecondCar", options)).toMatchObject({
    text: "LoS West => Knockback => Dodge Lasers => Stack With Partner",
  });
  expect(content.translate(ko, "expressSecondCar", options)).toMatchObject({
    text: "서쪽 상자 => 넉백 => 레이저 피하기 => 파트너와 쉐어",
  });
  expect(run.log(2000, turret(110)).alerts).toMatchObject([
    { messageKey: "turretsThenBusters", values: { side: "east" }, durationMs: 9200 },
  ]);
  expect(run.log(2100, turret(90)).alerts).toEqual([]);
});

it("tracks car six turret counts separately and only appends the authored tankbuster followup", () => {
  const run = driver();
  run.log(100, combatInput.action("B285", boss));
  run.log(200, combatInput.cast("B28F", boss));
  run.log(300, combatInput.cast("B25F", boss));
  expect(run.log(400, turret(90)).alerts).toMatchObject([
    { messageKey: "turretAvoid", values: { side: "west" } },
  ]);
  expect(run.log(1500, turret(110)).alerts).toMatchObject([{ messageKey: "upAndDodge" }]);
  expect(run.log(2600, turret(90)).alerts).toMatchObject([{ messageKey: "downAndDodge" }]);
  expect(run.log(4000, combatInput.cast("B280", boss)).alerts).toMatchObject([
    { messageKey: "expressThenBusters", values: { movement: "pull", stored: "spread" } },
  ]);
  expect(run.log(8000, combatInput.cast("B266", boss)).alerts).toMatchObject([
    { messageKey: "expressLastCar" },
  ]);
});

it.each([
  ["0096", "S"],
  ["00FA", "WSW"],
])("predicts the add train's %s movement and consumes the personal marker", (speed, direction) => {
  const run = driver();
  run.log(100, move(train, -400, -425, speed));
  expect(run.log(200, marker("027F")).alerts).toMatchObject([
    { messageKey: "trainDirection", values: { direction } },
  ]);
  run.log(210, marker("019C", player));
  expect(run.log(220, marker("027D")).alerts).toMatchObject([
    {
      messageKey: "trainAssignment",
      values: { assignment: "cleave", direction },
      durationMs: 6500,
    },
  ]);
  run.log(2000, marker("019C", other));
  expect(run.log(2100, marker("027E")).alerts).toMatchObject([
    { messageKey: "trainAssignment", values: { assignment: "spread", direction: "Unknown" } },
  ]);
});

it.each([true, false])(
  "rearms Hail after stacks when the car transition is observed=%s",
  (phaseObserved) => {
    const run = driver();
    if (phaseObserved) {
      run.log(100, combatInput.action("B284", boss));
    }
    run.log(200, combatInput.cast("B9A7", boss));
    run.log(210, `261 105:Add:${hail}:BNpcID:4A36`);
    run.log(220, combatInput.action("B259", boss));
    expect(run.log(600, move(hail, 110, 250)).alerts).toMatchObject([
      { messageKey: "hailSafe", dueMs: 600, values: { side: "E" }, durationMs: 10500 },
    ]);
    expect(run.session.alerts[0]).not.toHaveProperty("countdownMs");
    expect(run.log(12000, move(hail, 100, 260)).alerts).toEqual([]);
    run.log(12100, combatInput.action("B292", boss));
    expect(run.log(12101, move(hail, 100, 260)).alerts).toMatchObject([
      { messageKey: "hailSafe", dueMs: 12101, values: { side: "S" }, durationMs: 10500 },
    ]);
  },
);

it("calls the second Psychokinesis tankbusters and resumes bait calls on car six", () => {
  const run = driver();
  expect(run.log(100, combatInput.cast("B264", boss)).alerts).toMatchObject([
    { messageKey: "spreadThenBait" },
  ]);
  expect(run.log(1000, combatInput.cast("B264", boss)).alerts).toMatchObject([
    { messageKey: "spreadThenBusters", durationMs: 7000 },
  ]);
  run.log(2000, combatInput.action("B285", boss));
  run.log(2100, combatInput.cast("B28F", boss));
  expect(run.log(10000, combatInput.cast("B264", boss)).alerts).toMatchObject([
    { messageKey: "spreadThenBait" },
  ]);
});

it("recovers the success route on Shockwave after missing the add exit", () => {
  const run = driver();
  pull(run);
  expect(run.tick(236000).structured?.frame.phaseId).toBe("train/add-enrage");
  expect(run.log(237000, combatInput.action("B283", boss)).structured?.frame.phaseId).toBe(
    "train/restored",
  );
  expect(run.upcoming().find(({ id }) => id.endsWith("/lightning-burst-5433"))?.remainingMs).toBe(
    9900,
  );
});
