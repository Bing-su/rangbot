import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-trial-zelenia-ex");
if (registration === undefined) {
  throw new Error("Missing Recollection Extreme");
}
const entry = registration;
const boss = { id: "40000001", name: "Zelenia" };
const shade = { id: "40000002", name: "Zelenia's Shade" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Ally" };
const wipe = "Director 21:80000000:4000000F:00:00:00:00";

function driver(language = "en", strategy = "none", job: number = jobIds.PLD) {
  const run = encounterDriver(entry, "zelenia-ex", language, {
    "dt-trial-zelenia-ex.escelonsFall": strategy,
  });
  run.next(combatInput.zone(1, 0, "4F7"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

function marker(id: string, target = player) {
  return `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
}

function observeDps(run: ReturnType<typeof driver>) {
  run.log(
    100,
    `AddCombatant 03:${other.id}:${other.name}:16:64:0000:0::0:0:1:1:0:0:0:0:100:100:0:0`,
  );
}

function tile(location: string, flag: string) {
  return `257 101:800375A9:${flag}:${location}:F3:0000`;
}

it.each([
  ["A8CD", "/middle-1669", 11000],
  ["AA16", "/queen-s-crusade-3521", 1000],
])("recovers at %s and resets on wipe", (ability, suffix, remainingMs) => {
  const run = driver("ko");
  const source = { ...boss, name: "젤레니아" };
  expect(run.log(100, combatInput.action("A89E", source)).structured?.frame.running).toBe(false);
  const aoe = combatInput.action(ability, source).replace(/^21\|/, "22|");
  expect(run.log(1000, aoe).structured?.frame.phaseId).toBe("fight/main");
  expect(run.upcoming().find(({ id }) => id.endsWith(suffix))?.remainingMs).toBe(remainingMs);
  run.log(2000, wipe);
  expect(run.upcoming()).toEqual([]);
});

it.each([
  {
    strategy: "none",
    job: jobIds.PLD,
    start: "near",
    en: "Near bait first",
    ko: "가까이 유도 먼저",
  },
  { strategy: "dpsIn", job: jobIds.PLD, start: "out", en: "Start out", ko: "바깥 시작" },
  { strategy: "supportFirst", job: jobIds.WHM, start: "in", en: "Start in", ko: "안 시작" },
  { strategy: "dpsFirst", job: jobIds.DRG, start: "in", en: "Start in", ko: "안 시작" },
])(
  "applies the $strategy strategy to the first pair of Escelon bait signals",
  async ({ strategy, job, start, en, ko }) => {
    const run = driver("en", strategy, job);
    expect(run.log(100, combatInput.gain("B9A", boss, boss, "2F6")).alerts).toEqual([]);
    const alert = run.log(150, combatInput.gain("B9A", boss, boss, "2F6")).alerts[0];
    expect(alert).toMatchObject({
      messageKey: "swapAfterFirstAndThird",
      dueMs: 150,
      durationMs: 19000,
      values: { start },
    });
    const [english, korean] = await Promise.all([
      content.createI18n("en", entry.catalogs),
      content.createI18n("ko", entry.catalogs),
    ]);
    const values = { values: alert?.values };
    expect(content.translate(english, "swapAfterFirstAndThird", values)).toMatchObject({
      text: en + ", Swap after first+third",
    });
    expect(content.translate(korean, "swapAfterFirstAndThird", values)).toMatchObject({
      text: ko + ", 1번째와 3번째 후 교대",
    });
  },
);

it("clears Escelon evidence after 30 seconds and uses swap-after-second for different baits", () => {
  const run = driver();
  const near = combatInput.gain("B9A", boss, boss, "2F6");
  const far = combatInput.gain("B9A", boss, boss, "2F7");
  run.log(100, near);
  expect(run.log(150, far).alerts).toMatchObject([
    { messageKey: "swapAfterSecond", values: { start: "near" } },
  ]);
  expect(run.log(30100, far).alerts).toEqual([]);
  expect(run.log(30200, near).alerts).toMatchObject([
    { messageKey: "swapAfterSecond", values: { start: "far" } },
  ]);
});

it.each([
  ["00020001", "A9BA", "bloom2OutWest"],
  ["00020001", "A9BB", "bloom2InEast"],
  ["01000040", "A9BA", "bloom2OutEast"],
  ["00800040", "A9BB", "bloom2InWest"],
])("resolves the second Bloom's %s tile and %s safe-ring order", (flag, id, key) => {
  const run = driver();
  run.log(100, combatInput.cast("AA14", boss));
  expect(run.log(200, combatInput.cast(id, boss)).alerts).toEqual([]);
  run.log(300, tile("0A", flag));
  expect(run.log(400, combatInput.cast(id, boss)).alerts).toMatchObject([
    { messageKey: key, dueMs: 400, durationMs: 11400 },
  ]);
  expect(run.log(500, combatInput.cast(id, boss)).alerts).toEqual([]);
});

it("assigns Bloom 3 towers after learning a marked player's role", () => {
  const run = driver();
  run.log(10, combatInput.cast("AA15", boss));
  expect(run.log(50, marker("0250", other)).alerts).toEqual([]);
  observeDps(run);
  expect(run.log(200, marker("0250", other)).alerts).toMatchObject([
    { messageKey: "soakTower", dueMs: 200 },
  ]);
});

it("resolves the fourth Bloom's rose and spread halves after collecting tiles for 500 ms", async () => {
  const run = driver("ko");
  observeDps(run);
  run.log(1000, combatInput.cast("AA16", boss));
  run.log(2000, tile("0F", "00020001"));
  run.log(2200, tile("10", "01000040"));
  expect(run.tick(2499).alerts).toEqual([]);
  expect(run.tick(2500).alerts).toMatchObject([{ messageKey: "rosesNorth", dueMs: 2500 }]);
  const alert = run.log(3000, marker("0250", other)).alerts[0];
  expect(alert).toMatchObject({
    messageKey: "bloom4PersonalSpread",
    dueMs: 3000,
    values: { half: "south" },
  });
  const i18n = await content.createI18n("ko", entry.catalogs);
  expect(content.translate(i18n, "bloom4PersonalSpread", { values: alert?.values })).toMatchObject({
    text: "산개징 대상자, 남쪽에서 산개",
  });
});

it.each([
  ["tile first", true],
  ["chakram first", false],
])("uses both the tile and chakram heading in the fifth Bloom (%s)", (_label, tileFirst) => {
  const run = driver();
  run.log(100, combatInput.cast("AA17", boss));
  const board = tile("0C", "00020001");
  const chakram = "271 10F:40000010:0:00:00:90:90:0";
  run.log(200, tileFirst ? board : chakram);
  run.log(300, tileFirst ? chakram : board);
  expect(run.session.alerts).toMatchObject([
    { messageKey: "bloom5Start", dueMs: 300, values: { direction: "NE" } },
  ]);
  run.log(350, "271 10F:40000011:0:00:00:110:110:0");
  expect(run.log(400, combatInput.cast("A9BB", boss)).alerts).toMatchObject([
    {
      messageKey: "bloom5InFirst",
      dueMs: 400,
      durationMs: 11400,
      values: { first: "NE", second: "SW" },
    },
  ]);
});

it.each([
  { target: player, id: "A8E1", key: "bloom6RoseIn", role: "roseOnYou" },
  { target: player, id: "A8DF", key: "bloom6RoseOut", role: "roseOnYou" },
  { target: other, id: "A8DF", key: "bloom6Tower", role: "towerLater" },
])("announces $key for Holy Hazard during Bloom 6", ({ target, id, key, role }) => {
  const run = driver();
  observeDps(run);
  run.log(200, combatInput.cast("AA17", boss));
  expect(run.log(400, combatInput.cast(id, boss)).alerts).toEqual([]);
  run.log(6000, combatInput.cast("AA18", boss));
  expect(run.log(6100, marker("0250", target)).alerts).toMatchObject([{ messageKey: role }]);
  run.log(6200, tile("0D", "01000040"));
  expect(run.log(6300, combatInput.cast(id, boss)).alerts).toMatchObject([
    { messageKey: key, dueMs: 6300, durationMs: 11400 },
  ]);
});

it("keeps only the cleave instruction at Bloom 6 when the role marker was missed", () => {
  const run = driver();
  run.log(100, combatInput.action("AA18", boss));
  expect(run.log(200, combatInput.cast("A8DF", boss)).alerts).toMatchObject([
    { messageKey: "bloom6Dodge", dueMs: 200 },
  ]);
});

it("keeps Shock's personal 7-second movement reminder and clears it on wipe", () => {
  const run = driver();
  expect(run.log(100, marker("0245", other)).alerts).toEqual([]);
  expect(run.log(200, marker("0245")).alerts).toMatchObject([{ messageKey: "global.spread" }]);
  expect(run.tick(7199).alerts).toEqual([]);
  expect(run.tick(7200).alerts).toMatchObject([{ messageKey: "global.move", dueMs: 7200 }]);
  run.log(8000, marker("0245"));
  run.log(9000, wipe);
  expect(run.tick(16000).alerts).toEqual([]);
});

it.each([
  [0, "east"],
  [Math.PI, "west"],
])("applies Power Break's source heading %s", (heading, key) => {
  const line = combatInput.cast("A8B0", shade).split(":");
  line[line.length - 1] = String(heading);
  expect(driver().log(100, line.join(":")).alerts).toMatchObject([{ messageKey: key, dueMs: 100 }]);
});
