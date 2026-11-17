import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-trial-valigarmanda-ex");
if (registration === undefined) {
  throw new Error("Missing Valigarmanda Extreme");
}
const entry = registration;
const boss = { id: "40000001", name: "Valigarmanda" };
const sphere = { id: "40000002", name: "Arcane Sphere" };
const beacon = { id: "40000003", name: "Flame-kissed Beacon" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const wipe = "Director 21:80000000:4000000F:00:00:00:00";

function driver(language = "en", job: number = jobIds.PLD) {
  const run = encounterDriver(entry, "valigarmanda-ex", language);
  run.next(combatInput.zone(1, 0, "4AC"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

function addSphere(id: string, x: string, y: string, name = sphere.name) {
  return `AddCombatant 03:${id}:${name}:0:64:0000:0::0:0:1:1:0:0:0:0:${x}:${y}:0:0`;
}

it.each([
  ["95C3", "storm", "8FD1", "ice"],
  ["8FD1", "ice", "95C3", "storm"],
])(
  "recovers adds, then follows the observed %s route through to Wrath",
  (first, firstStep, second, secondStep) => {
    const run = driver();
    expect(run.log(1000, combatInput.action("9692", boss)).structured?.frame.phaseId).toBe(
      "intermission/beacons",
    );
    expect(
      run
        .upcoming()
        .slice(0, 4)
        .map(({ remainingMs }) => remainingMs),
    ).toEqual([0, 2300, 3300, 9200]);
    expect(run.log(48000, combatInput.action("9565", beacon)).structured?.frame.phaseId).toBe(
      "intermission/beacon-cleared",
    );
    expect(run.upcoming()).toEqual([]);
    run.log(51700, combatInput.cast("9008", boss));
    expect(run.upcoming()[0]).toMatchObject({
      id: "intermission/tulidisaster/tulidisaster-cast-10067",
      remainingMs: 6700,
    });
    expect(run.log(82000, combatInput.cast(first, boss)).structured?.frame.phaseId).toBe(
      "elements/" + firstStep,
    );
    expect(run.log(290000, combatInput.cast(second, boss)).structured?.frame.phaseId).toBe(
      "elements/" + secondStep,
    );
    expect(run.log(480000, combatInput.cast("9007", boss)).structured?.frame.phaseId).toBe(
      "finale/wrath",
    );
  },
);

it.each([
  ["95C4", "opening/fire", 5400],
  ["9008", "intermission/tulidisaster", 3100],
  ["95C3", "elements/storm", 5400],
  ["8FD1", "elements/ice", 5400],
  ["9007", "finale/wrath", 3300],
])("advances into %s's schedule from a cold action observation", (ability, phase, delay) => {
  const run = driver("ko");
  expect(
    run.log(1000, combatInput.action(ability, { ...boss, name: "발리가르만다" })).structured?.frame
      .phaseId,
  ).toBe(phase);
  expect(run.upcoming().find(({ remainingMs }) => remainingMs > 0)?.remainingMs).toBe(delay);
});

it("uses only the extra cast's position for the first feather", () => {
  const run = driver();
  expect(run.log(100, combatInput.cast("901D", boss)).alerts).toEqual([]);
  expect(run.log(200, "263 107:40000010:901D:96:100:0:0").alerts).toMatchObject([
    { messageKey: "east", dueMs: 200 },
  ]);
  expect(run.log(300, "263 107:40000010:901D:104:100:0:0").alerts).toMatchObject([
    { messageKey: "west", dueMs: 300 },
  ]);
});

it.each([
  ["EEC", "EF0", "elevatedSpread", "groundSpread"],
  ["EF0", "EEC", "groundSpread", "elevatedSpread"],
])(
  "uses the player's short %s debuff, then reverses the instructed tile",
  (first, second, firstKey, secondKey) => {
    const run = driver();
    expect(run.log(100, combatInput.action("8FDF", boss)).alerts).toEqual([]);
    run.log(200, combatInput.gain(first, boss, player, "0", 59));
    run.log(300, combatInput.gain(second, boss, player, "0", 99));
    run.log(400, combatInput.gain(second, boss, other, "0", 59));
    expect(run.log(500, combatInput.action("8FDF", boss)).alerts).toMatchObject([
      { messageKey: firstKey, dueMs: 500, durationMs: 10000 },
    ]);
    expect(run.log(600, combatInput.action("985A", sphere)).alerts).toMatchObject([
      { messageKey: secondKey, dueMs: 600, durationMs: 9000 },
    ]);
    const aoe = combatInput.action("985A", sphere).replace(/^21\|/, "22|");
    expect(run.log(700, aoe).alerts).toEqual([]);
    expect(run.log(1600, aoe).alerts).toMatchObject([
      { messageKey: secondKey, dueMs: 1600, durationMs: 9000 },
    ]);
  },
);

it("schedules personal movement from the received debuff duration and ignores other players", () => {
  const run = driver();
  run.log(100, combatInput.gain("EEE", boss, other, "0", 8));
  run.log(200, combatInput.gain("EEE", boss, player, "0", 14));
  run.log(300, combatInput.gain("EEF", boss, player, "0", 19));
  expect(run.tick(10199).alerts).toEqual([]);
  expect(run.tick(10200).alerts).toMatchObject([
    { messageKey: "moveAround", dueMs: 10200, durationMs: 6000 },
  ]);
  expect(run.tick(13300).alerts).toMatchObject([
    { messageKey: "global.spread", dueMs: 13300, durationMs: 6000 },
  ]);
});

it.each([
  ["en", "Arcane Sphere", "Middle Row, Back Half - elevated tile"],
  ["ko", "입체마법진", "가운데 줄, 뒷부분 - 공중부양 칸"],
])(
  "collects only current storm spheres and renders the safe lane in %s",
  async (language, name, text) => {
    const run = driver(language);
    run.log(100, combatInput.action("8FD1", boss));
    run.log(200, addSphere("40000020", "96", "102.5", name));
    run.log(1000, combatInput.action("95C3", boss));
    for (const [index, y] of ["87.5", "92.5", "97.5", "107.5", "112.5"].entries()) {
      run.log(1100 + index * 50, addSphere("4000001" + index, "100", y, name));
    }
    expect(run.tick(2099).alerts).toEqual([]);
    const alert = run.tick(2100).alerts[0];
    expect(alert).toMatchObject({ messageKey: "middleBack", speechKey: "middleBack", dueMs: 2100 });
    const i18n = await content.createI18n(language, entry.catalogs);
    expect(content.translate(i18n, alert?.messageKey ?? "")).toMatchObject({ text });
  },
);

it.each([
  ["en", "00020001", "frontCorner-coneNortheast", "Front Corner - NE Safe"],
  ["ko", "00200010", "frontCorner-coneNorthwest", "앞쪽 구석으로 - 왼쪽 위 안전"],
])("renders the cone and avalanche quadrant together in %s", async (language, flags, key, text) => {
  const run = driver(language);
  const cone = combatInput.cast("8FC6", boss);
  expect(run.log(100, cone).alerts).toEqual([]);
  run.log(200, `257 101:800375A9:${flags}:03:F3:0000`);
  const alerts = run.log(300, cone).alerts;
  expect(alerts).toMatchObject([{ messageKey: key, speechKey: key, dueMs: 300, durationMs: 7000 }]);
  expect(run.log(400, cone).alerts).toEqual([]);
  const i18n = await content.createI18n(language, entry.catalogs);
  expect(content.translate(i18n, key)).toMatchObject({ text });
});

it("counts distinct ice waves and consumes late avalanche direction only on the second wave", () => {
  const run = driver();
  run.log(100, combatInput.cast("8FD1", boss));
  const first = addSphere("40000010", "95", "88");
  expect(run.log(200, first).alerts).toMatchObject([{ messageKey: "northeast" }]);
  expect(run.log(300, first).alerts).toEqual([]);
  expect(run.log(400, combatInput.action("8FC2", sphere)).alerts).toEqual([]);
  run.log(500, "257 101:800375A9:00200010:03:F3:0000");
  expect(run.log(600, addSphere("40000011", "105", "88")).alerts).toMatchObject([
    { messageKey: "northwest" },
  ]);
  expect(run.log(700, combatInput.action("8FC2", sphere)).alerts).toMatchObject([
    { messageKey: "avalancheLeft", dueMs: 700 },
  ]);
  expect(run.log(800, combatInput.action("8FC2", sphere)).alerts).toEqual([]);
});

it("orders the Mountain Fire tank and wedge advice for an AoE action packet", () => {
  const run = driver();
  const aoe = combatInput.action("900C", boss).replace(/^21\|/, "22|");
  expect(run.log(100, aoe).alerts).toMatchObject([
    { messageKey: "towerSwap", severity: "info", dueMs: 100, durationMs: 30500 },
  ]);
  expect(run.tick(1099).alerts).toEqual([]);
  expect(run.tick(1100).alerts).toMatchObject([
    { messageKey: "middleWedge", severity: "alert", dueMs: 1100 },
  ]);
  expect(run.log(10000, combatInput.action("900D", boss)).alerts).toMatchObject([
    { messageKey: "rightWedge", dueMs: 10000 },
  ]);
  expect(run.log(15000, combatInput.action("9010", boss)).alerts).toMatchObject([
    { messageKey: "leftWedge", dueMs: 15000 },
  ]);
});

it("retains the three Tulidisaster offsets and clears pending alerts on wipe", () => {
  const run = driver();
  run.log(100, combatInput.cast("9008", boss));
  expect(run.tick(5099).alerts).toEqual([]);
  for (const dueMs of [5100, 13600, 21600]) {
    expect(run.tick(dueMs).alerts).toMatchObject([{ messageKey: "global.aoe", dueMs }]);
  }
  run.log(22000, combatInput.cast("9008", boss));
  run.log(23000, wipe);
  expect(run.tick(44000).alerts).toEqual([]);
});
