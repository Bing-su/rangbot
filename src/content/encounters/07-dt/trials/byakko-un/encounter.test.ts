import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-trial-byakko-un");
if (entry === undefined) {
  throw new Error("Missing Byakko Unreal");
}
const registration = entry;
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const boss = { id: "40000001", name: "Byakko" };
const tiger = { id: "40000002", name: "Hakutei" };
const wipe = "Director 21:80000000:4000000F:00:00:00:00";

function driver(job: number = jobIds.PLD, language = "en") {
  const run = encounterDriver(registration, "byakko", language);
  run.next(combatInput.zone(1, 0, "4D7"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

function marker(id: string, target: typeof player) {
  return "TargetIcon 1B:" + target.id + ":" + target.name + ":0000:0000:" + id + ":0000:0000:0000";
}

it.each([
  [combatInput.cast("9BFB", boss, player), "global.tankCleaveOnYou", "alert"],
  [combatInput.cast("9C15", boss), "global.getIn", "alert"],
  [combatInput.cast("9BFC", boss), "global.getBehind", "alert"],
  [combatInput.cast("9BFD", boss), "global.aoe", "info"],
  [marker("0065", player), "dropBubble", "alert"],
  [combatInput.gain("5C9", boss, player), "pinkBubble", "alert"],
  [marker("0004", player), "puddlesOnYou", "alarm"],
])("preserves direct Byakko warning at receipt: %s", (line, messageKey, severity) => {
  expect(driver().log(500, line).alerts).toMatchObject([
    { messageKey, speechKey: messageKey, severity, dueMs: 500, durationMs: 3000 },
  ]);
});

it.each([
  { language: "en", name: "Byakko", text: "Provoke Boss" },
  { language: "ko", name: "백호", text: "보스 도발" },
])(
  "keeps the immediate and delayed tank swap calls in $language",
  async ({ language, name, text }) => {
    const run = driver(jobIds.PLD, language);
    const source = { ...boss, name };
    const immediate = run.log(100, combatInput.cast("9C01", source, other));
    expect(immediate.alerts).toMatchObject([
      { messageKey: "provokeBoss", speechKey: "provokeBoss", dueMs: 100 },
    ]);
    expect(run.log(1000, combatInput.cast("9C01", source, player)).alerts).toEqual([]);
    expect(run.tick(12999).alerts).toEqual([]);
    expect(run.tick(13000).alerts).toMatchObject([{ messageKey: "provokeBoss", dueMs: 13000 }]);
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "provokeBoss")).toMatchObject({ text });
  },
);

it.each([
  { job: jobIds.PLD, calls: true },
  { job: jobIds.BLU, calls: true },
  { job: jobIds.DRG, calls: false },
])("calls the tiger add and second roar for supported roles ($job)", ({ job, calls }) => {
  const run = driver(job);
  const add = run.log(100, "267 10B:00000000:80034E2B:02CE:48AE:5000:0:2:0:0");
  expect(add.alerts.map((alert) => alert.messageKey)).toEqual(calls ? ["tigerAdd"] : []);
  run.log(1000, combatInput.cast("9C19", tiger));
  expect(run.tick(15000).alerts).toEqual([]);
  run.log(20000, combatInput.cast("9C19", tiger));
  expect(run.tick(33999).alerts).toEqual([]);
  expect(run.tick(34000).alerts.map((alert) => alert.messageKey)).toEqual(
    calls ? ["tankLimitBreak"] : [],
  );
});

it("withholds the delayed get-under call while marked for White Herald", () => {
  const run = driver();
  const clap = combatInput.cast("9BFE", boss, boss);
  run.log(10, marker("0057", other));
  expect(run.log(50, clap).alerts).toEqual([]);
  expect(run.tick(150).alerts).toMatchObject([{ messageKey: "global.getUnder", dueMs: 150 }]);
  expect(run.log(200, marker("0057", player)).alerts).toMatchObject([
    { messageKey: "awayFromGroup" },
  ]);
  run.log(300, clap);
  expect(run.tick(400).alerts).toEqual([]);
  run.log(450, combatInput.action("9C1A", tiger));
  run.log(500, clap);
  expect(run.tick(600).alerts).toMatchObject([{ messageKey: "global.getUnder", dueMs: 600 }]);
});

it("counts Highest Stakes within a pair and clears the counter at its original deadline", () => {
  const run = driver();
  const stake = combatInput.cast("9C03", boss);
  expect(run.log(1000, stake).alerts).toMatchObject([
    { messageKey: "stackNumber", values: { num: 1 } },
  ]);
  expect(run.log(11000, stake).alerts).toMatchObject([
    { messageKey: "stackNumber", values: { num: 2 } },
  ]);
  run.tick(21000);
  expect(run.log(22000, stake).alerts).toMatchObject([
    { messageKey: "stackNumber", values: { num: 1 } },
  ]);
});

it("recovers before Fell Swoop and warns five seconds before the impact", () => {
  const run = driver();
  run.log(1000, combatInput.action("9C22", boss));
  expect(run.tick(10999).alerts).toEqual([]);
  expect(run.tick(11000).alerts).toMatchObject([
    { messageKey: "global.bigAoe", speechKey: "global.bigAoe", severity: "alert", dueMs: 11000 },
  ]);
});

it("drops pending tank-swap and Fell Swoop warnings on wipe", () => {
  const run = driver();
  run.log(1000, combatInput.action("9C22", boss));
  run.log(2000, combatInput.cast("9C01", boss, player));
  run.log(5000, wipe);
  expect(run.tick(15000).alerts).toEqual([]);
});
