import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-trial-seiryu-un");
if (entry === undefined) {
  throw new Error("Missing Seiryu Unreal");
}
const registration = entry;
const boss = { id: "40000001", name: "Seiryu" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const wipe = "Director 21:80000000:4000000F:00:00:00:00";

function driver(job: number = jobIds.PLD, language = "en") {
  const run = encounterDriver(registration, "seiryu", language);
  run.next(combatInput.zone(1, 0, "516"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

function marker(target: string) {
  return "TargetIcon 1B:" + target + ":Target:0000:0000:00A9:0000:0000:0000";
}

it("cancels the add enrage and reanchors the following row on the intermission action", () => {
  const run = driver();
  run.log(50, "260 104:0:0:1:0");
  run.log(100, "260 104:0:1:0:1");
  expect(run.tick(105000).structured?.frame.phaseId).toBe("fight/opening");
  const transitioned = run.log(120000, combatInput.action("ABC0", boss));
  expect(transitioned.structured?.frame.phaseId).toBe("fight/main");
  expect(run.upcoming().find((row) => row.id.endsWith("/dragon-s-wake-4270"))?.remainingMs).toBe(
    27000,
  );
  expect(
    run.tick(250000).structured?.frame.cues.some(({ eventId }) => eventId.endsWith("/enrage-1600")),
  ).toBe(false);
});

it("keeps one line stack reminder and the separate healer group reminder", () => {
  const run = driver();
  run.log(1000, combatInput.action("ABC0", boss));
  expect(run.tick(94299).alerts).toEqual([]);
  expect(run.tick(94300).alerts).toMatchObject([
    {
      messageKey: "global.stackMarker",
      speechKey: "global.stackMarker",
      severity: "info",
      dueMs: 94300,
    },
  ]);
  expect(run.tick(96300).alerts).toEqual([]);
  expect(run.tick(186800).alerts).toMatchObject([
    { messageKey: "global.healerGroups", speechKey: "global.healerGroups", dueMs: 186800 },
  ]);
});

it.each([
  { job: jobIds.PLD, language: "en", duty: "take", text: "Grab Tank Tether, Point Cleave Away" },
  {
    job: jobIds.BLU,
    language: "ko",
    duty: "take",
    text: "탱커 선 가져오기, 탱버 밖으로 향하게 하기",
  },
  { job: jobIds.WHM, language: "en", duty: "avoid", text: "Avoid Tank Cleaves" },
])(
  "preserves Kanabo role guidance at seven seconds before impact ($job)",
  async ({ job, language, duty, text }) => {
    const run = driver(job, language);
    run.log(1000, combatInput.action("ABC0", boss));
    expect(run.tick(261499).alerts.some(({ messageKey }) => messageKey === "kanaboTether")).toBe(
      false,
    );
    const frame = run.tick(261500);
    expect(frame.alerts).toMatchObject([
      { messageKey: "kanaboTether", speechKey: "kanaboTether", dueMs: 261500, values: { duty } },
    ]);
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "kanaboTether", { values: { duty } })).toMatchObject({ text });
  },
);

it.each([
  { job: jobIds.PLD, spread: "spreadDpsTowers", tower: "getSupportTower" },
  { job: jobIds.DRG, spread: "spreadSupportTowers", tower: "getDpsTower" },
])(
  "counts distinct Serpent Ascending marks after Aramitama recovery ($job)",
  ({ job, spread, tower }) => {
    const run = driver(job);
    expect(run.log(100, marker(player.id)).alerts).toEqual([]);
    run.log(200, combatInput.action("ABDB", boss));
    run.log(300, combatInput.cast("AC02", boss));
    run.log(400, marker(other.id));
    run.log(500, marker("10000003"));
    run.log(600, marker("10000004"));
    expect(run.log(650, marker(other.id)).alerts).toEqual([]);
    expect(run.log(700, marker("10000005")).alerts).toMatchObject([
      { messageKey: tower, severity: "alarm", dueMs: 700 },
    ]);
    expect(run.tick(1300).alerts).toMatchObject([
      { messageKey: "global.baitPuddles", dueMs: 1300 },
    ]);
    run.log(2000, combatInput.cast("AC02", boss));
    expect(run.log(2100, marker(player.id)).alerts).toMatchObject([
      { messageKey: spread, severity: "info", dueMs: 2100 },
    ]);
  },
);

it("uses the extra cast heading for snake movement and clears the progression on wipe", () => {
  const run = driver();
  expect(run.log(100, "263 107:40000002:ABEE:100:100:0:1.5707963267948966").alerts).toMatchObject([
    { messageKey: "goTowardSnakes", values: { dir: "W" }, severity: "alarm" },
  ]);
  expect(run.log(200, "263 107:40000002:ABEE:100:100:0:-1.5707963267948966").alerts).toMatchObject([
    { messageKey: "knockbackTowardSnakes", values: { dir: "E" }, severity: "alarm" },
  ]);
  run.log(300, wipe);
  expect(run.log(400, "263 107:40000002:ABEE:100:100:0:0").alerts).toMatchObject([
    { messageKey: "goTowardUnknownSnakes" },
  ]);
});

it.each([
  ["ABFC", "inThenOut", "global.getOut"],
  ["ABFA", "outThenIn", "global.getIn"],
])("keeps Onmyo Sigil %s's two orders and their onset", (id, first, second) => {
  const run = driver();
  expect(run.log(100, combatInput.cast(id, boss)).alerts).toMatchObject([
    { messageKey: first, dueMs: 100 },
  ]);
  expect(run.tick(2799).alerts).toEqual([]);
  expect(run.tick(2800).alerts).toMatchObject([{ messageKey: second, dueMs: 2800 }]);
});

it("applies Cursekeeper targeting and the non-tank follow-up independently", () => {
  const tank = driver();
  expect(tank.log(100, combatInput.cast("ABC9", boss, player)).alerts).toMatchObject([
    { messageKey: "tankSwap" },
  ]);
  expect(tank.log(200, combatInput.cast("ABC9", boss, other)).alerts).toMatchObject([
    { messageKey: "swapThenBuster" },
  ]);
  expect(tank.tick(3200).alerts).toEqual([]);
  const healer = driver(jobIds.WHM);
  expect(healer.log(100, combatInput.cast("ABC9", boss, other)).alerts).toEqual([]);
  expect(healer.tick(3100).alerts).toMatchObject([{ messageKey: "awayFromTanks", dueMs: 3100 }]);
});
