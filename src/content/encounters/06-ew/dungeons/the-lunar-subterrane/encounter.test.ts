import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "ew-dungeon-the-lunar-subterrane");
if (entry === undefined) {
  throw new Error("Missing The Lunar Subterrane registration");
}

const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other Player" };
const elf = { id: "40000001", name: "Dark Elf" };
const antlion = { id: "40000002", name: "Damcyan Antlion" };
const staff = { id: "40000004", name: "Hexing Staff" };
const durante = { id: "40000006", name: "Durante" };
const orb = { id: "40000007", name: "Aetheric Charge" };
const seal = (arena: string) => `SystemLogMessage 29:80000001:7DC:0:${arena}:F`;
const wipe = "SystemLogMessage 29:80000001:7DE:0:1155:F";
const exit = "260 104:0:0:0:1";
const confluence = combatInput.cast("8985", elf);
const fount = combatInput.action("88BB", durante);
const unsplit = combatInput.action("88BE", orb);
const grace = combatInput.cast("8C2A", durante, other);
const contrapasso = combatInput.action("8C41", durante);
const splitExplosion = combatInput.action("88BD", durante);

const staffCast = (id: string, x: number | "", y: number | "", ability = "89B6") =>
  combatInput.cast(ability, { ...staff, id }).replace(":1.50:0:0:0:0", `:1.50:${x}:${y}:0:0`);
const orbSpawn = (index: number, x: number | "", y: number | "") =>
  `03|2021-04-26T14:11:31.0200000-04:00|4000010${index}|Aetheric Charge|24|46|0000|28|Jenova|0|0|100|100|0|1000|0|0|${x}|${y}|0|0|c0e6f1c201e7285884fb6bf107c533ee`;

const start = (logLanguage = "en", job: number = jobIds.WHM) => {
  const driver = encounterDriver(entry, "lunar", logLanguage);
  driver.next(combatInput.zone(1, 0, "48C"));
  driver.next({ kind: "playerSnapshot", elapsedMs: 1, playerId: player.id, job });
  driver.log(10, "260 104:0:0:0:0");
  driver.log(20, "260 104:0:1:0:1");
  return driver;
};

it.each([
  ["both inner axes excluded", -405, -235, "staffSoutheast"],
  ["only the inner row excluded", -413, -235, "checkStaffLanes"],
  ["empty coordinates", "", "", "checkStaffLanes"],
] as const)("chooses a staff warning with %s", (_label, x, y, key) => {
  const run = start();
  run.log(100, seal("1153"));
  run.log(15500, confluence);
  run.log(15600, staffCast("40000004", x, y));
  expect(run.tick(15999).alerts).toEqual([]);
  expect(run.tick(16000).alerts).toMatchObject([{ messageKey: key, dueMs: 16000 }]);
  expect(run.failures).toEqual([]);
});

it("can combine the two staff axes without requiring a particular staff count", () => {
  const run = start();
  run.log(58000, staffCast("40000004", -413, -235, "87DF"));
  run.log(58100, staffCast("40000005", -397, -243, "87DF"));
  run.log(58800, confluence);
  expect(run.tick(59300).alerts).toMatchObject([{ messageKey: "staffSouthwest" }]);
  expect(run.failures).toEqual([]);
});

it.each([true, false])(
  "keeps staff evidence out of the next Confluence with prior cue observed=%s",
  (previousCue) => {
    const run = start();
    if (previousCue) {
      run.log(15500, confluence);
    }
    run.log(15600, staffCast("40000004", -405, -235));
    expect(run.tick(16000).alerts.map(({ messageKey }) => messageKey)).toEqual(
      previousCue ? ["staffSoutheast"] : [],
    );
    run.log(58800, confluence);
    expect(run.tick(59300).alerts).toMatchObject([{ messageKey: "checkStaffLanes" }]);
    expect(run.failures).toEqual([]);
  },
);

it.each([wipe, exit, seal("1153")])("drops pending staff advice at %s", (boundary) => {
  const run = start();
  run.log(100, seal("1153"));
  run.log(15500, confluence);
  run.log(15600, staffCast("40000004", -405, -235));
  run.log(15800, boundary);
  expect(run.tick(16000).alerts).toEqual([]);
  expect(run.failures).toEqual([]);
});

it.each([
  ["both observations", unsplit, grace, "fountMiddle"],
  ["missing explosion", undefined, grace, "watchOrbs"],
  ["missing Fallen Grace", unsplit, undefined, "fountMiddle"],
  ["both omitted", undefined, undefined, "watchOrbs"],
] as const)("handles second Forsaken Fount with %s", (_label, explosion, fallenGrace, key) => {
  const run = start();
  run.log(100, seal("1155"));
  run.log(35600, fount);
  expect(run.tick(36600).alerts).toMatchObject([{ messageKey: "awayFromOrbs", dueMs: 36600 }]);
  if (explosion !== undefined) {
    run.log(44400, explosion);
  }
  if (fallenGrace !== undefined) {
    run.log(63200, fallenGrace);
  }
  run.log(76200, fount);
  expect(run.tick(77199).alerts).toEqual([]);
  expect(run.tick(77200).alerts).toMatchObject([{ messageKey: key, dueMs: 77200 }]);
  expect(run.failures).toEqual([]);
});

it("does not treat the third Fount as the second when the second summon and split are missing", () => {
  const run = start();
  run.log(44400, unsplit);
  run.log(99900, fount);
  expect(run.tick(100900).alerts).toMatchObject([{ messageKey: "watchOrbs" }]);
  expect(run.failures).toEqual([]);
});

it("keeps the first Fount neutral without a seal and uses the new seal after a retry", () => {
  const run = start();
  run.log(35500, fount);
  expect(run.tick(36500).alerts).toMatchObject([{ messageKey: "watchOrbs" }]);
  run.log(44300, unsplit);
  run.log(63100, grace);
  run.log(90000, seal("1155"));
  run.log(125500, fount);
  expect(run.tick(126500).alerts).toMatchObject([{ messageKey: "awayFromOrbs" }]);
  expect(run.failures).toEqual([]);
});

const horizontal = [
  [-12.8, -422],
  [0, -422],
  [12.8, -422],
] as const;
const vertical = [
  [0, -409.2],
  [0, -422],
  [0, -434.8],
] as const;
const west = [...horizontal, [9.15, -431.1], [3.65, -412.9]] as const;
const east = [...horizontal, [-9.25, -431.05], [-3.65, -412.95]] as const;
const north = [...vertical, [9.05, -412.8], [-9.05, -418.35]] as const;
const hourglass = [...vertical, [-9.05, -418.35], [9.15, -425.55]] as const;
const ambiguous = [...horizontal, [9.15, -431.1], [-9.15, -412.9]] as const;

function spawnOrbs(
  run: ReturnType<typeof start>,
  atMs: number,
  positions: readonly (readonly [number | "", number | ""])[],
) {
  for (const [index, [x, y]] of positions.entries()) {
    run.log(atMs + index, orbSpawn(index, x, y));
  }
}

it.each([
  ["west from cast despite missing effect", contrapasso, true, west, "global.direction.W"],
  ["east from effect despite missing cast", contrapasso, false, east, "global.direction.E"],
  ["north confirmed by split explosion alone", splitExplosion, false, north, "global.direction.N"],
  ["hourglass", contrapasso, false, hourglass, "fountMiddle"],
  ["ambiguous horizontal sum", contrapasso, false, ambiguous, "watchOrbs"],
  [
    "empty position",
    contrapasso,
    false,
    [...horizontal, [9.15, -431.1], ["", -412.9]],
    "watchOrbs",
  ],
] as const)("uses a complete later orbs layout for %s", (_label, split, cast, layout, key) => {
  const run = start();
  run.log(94100, split);
  if (cast) {
    run.log(98300, combatInput.cast("88BB", durante));
  }
  spawnOrbs(run, 99799, layout);
  if (!cast) {
    run.log(99806, fount);
  }
  expect(run.tick(100298).alerts).toEqual([]);
  expect(run.tick(100299).alerts).toMatchObject([{ messageKey: key, dueMs: 100299 }]);
  expect(run.failures).toEqual([]);
});

it("does not combine missing positions from two summons", () => {
  const run = start();
  run.log(81200, contrapasso);
  run.log(99800, fount);
  spawnOrbs(run, 99800, west.slice(0, -1));
  expect(run.tick(100300).alerts).toEqual([]);
  run.log(191000, fount);
  run.log(191010, orbSpawn(4, 3.65, -412.9));
  expect(run.tick(191510).alerts).toEqual([]);
  expect(run.failures).toEqual([]);
});

it.each([wipe, exit, seal("1155")])("drops pending orb advice at %s", (boundary) => {
  const run = start();
  run.log(100, seal("1155"));
  run.log(81300, contrapasso);
  run.log(99900, fount);
  spawnOrbs(run, 99900, west);
  run.log(100100, boundary);
  expect(run.tick(100400).alerts).toEqual([]);
  expect(run.failures).toEqual([]);
});

it("withholds geometry without a summons signal or a previously confirmed split", () => {
  const noSummon = start();
  noSummon.log(81200, contrapasso);
  spawnOrbs(noSummon, 99800, west);
  expect(noSummon.tick(100300).alerts).toEqual([]);
  const noSplit = start();
  noSplit.log(99800, fount);
  spawnOrbs(noSplit, 99800, west);
  expect(noSplit.tick(100300).alerts).toEqual([]);
  expect(noSplit.tick(100800).alerts).toMatchObject([{ messageKey: "watchOrbs" }]);
  expect([...noSummon.failures, ...noSplit.failures]).toEqual([]);
});

it.each([
  ["21", { target: player }],
  ["later 22", { target: player, targetIndex: 1, targetCount: 4 }],
] as const)("warns for %s on the local Geyser target", (_label, options) => {
  const run = start();
  expect(run.log(100, combatInput.action("8806", antlion, { target: other })).alerts).toEqual([]);
  expect(run.log(200, combatInput.action("8806", antlion, options)).alerts).toMatchObject([
    { messageKey: "global.getOut", dueMs: 200 },
  ]);
  expect(run.failures).toEqual([]);
});

it("uses the Antipodal target and warns once from later Hard Slash rows", () => {
  const run = start();
  expect(
    run.log(130400, combatInput.action("38FC", durante, { target: other })).alerts,
  ).toMatchObject([{ messageKey: "global.stackOnPlayer", values: { player: other.name } }]);
  const hit = (index: number) =>
    combatInput.action("88C0", durante, { targetIndex: index, targetCount: 4 });
  expect(run.log(135400, hit(1)).alerts).toMatchObject([{ messageKey: "sidesOnWall" }]);
  expect(run.log(135401, hit(2)).alerts).toEqual([]);
  expect(run.log(248400, combatInput.action("88C0", durante)).alerts).toMatchObject([
    { messageKey: "sidesOnWall" },
  ]);
  expect(run.failures).toEqual([]);
});

it("warns in a localized log and renders untranslated or conditional labels cleanly", async () => {
  const run = start("ko");
  const darkElf = { ...elf, name: "다크 엘프" };
  const { structured, alerts } = run.log(100, combatInput.cast("87DB", darkElf));
  expect(alerts).toMatchObject([{ messageKey: "blueSquareSafe" }]);
  expect(structured?.frame.running).toBe(false);
  const locale = await content.createI18n("en", entry.catalogs);
  expect(content.translate(locale, "blueSquareSafe", { language: "en" }).text).toBe(
    "Blue Square Safe",
  );
  expect(content.translate(locale, "blueSquareSafe", { language: "ko" }).text).toBe(
    "파란색 네모 안전",
  );
  expect(content.translateTimeline(locale, "--north--", { language: "en" }).text).toBe("North");
  expect(content.translateTimeline(locale, "--north--", { language: "ko" }).text).toBe("북쪽");
  expect(content.translateTimeline(locale, "Void Dark II (spread)", { language: "ko" }).text).toBe(
    "보이드 다라 (산개)",
  );
  expect(run.failures).toEqual([]);
});
