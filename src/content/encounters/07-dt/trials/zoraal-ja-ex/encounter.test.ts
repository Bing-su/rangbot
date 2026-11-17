import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-trial-zoraal-ja-ex");
if (registration === undefined) {
  throw new Error("Missing Everkeep Extreme");
}
const entry = registration;
const boss = { id: "40000001", name: "Zoraal Ja" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const wipe = "Director 21:80000000:4000000F:00:00:00:00";

function driver(language = "en", priority?: string) {
  const options: Record<string, string> = {};
  if (priority !== undefined) {
    options["dt-trial-zoraal-ja-ex.chasmVollokPriority"] = priority;
  }
  const run = encounterDriver(entry, "zoraal-ja-ex", language, options);
  run.next(combatInput.zone(1, 0, "4B1"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: jobIds.PLD,
  });
  return run;
}

function sword(id: string, ability: string, x: number | "", y: number | "") {
  return `StartsCasting 14:${id}:Fang:${ability}:Sword:E0000000::1.50:${x}:${y}:0:0`;
}

function map(flags: string, location: string) {
  return `257 101:800375A9:${flags}:${location}:F3:0000`;
}

const outerTilePositions = [
  [96, 93],
  [104, 93],
  [93, 96],
  [107, 96],
  [93, 104],
  [107, 104],
  [96, 107],
  [104, 107],
] as const;

function collectOuterSwords(run: ReturnType<typeof driver>, start: number, count: number) {
  for (const [index, [x, y]] of outerTilePositions.slice(0, count).entries()) {
    const mirrorY = y < 100 ? y - 21.21 : y + 21.21;
    run.log(start + index * 10, sword("4000001" + index, "9399", x - 21.21, mirrorY));
  }
}

it("starts on observed combat entry and lets a wipe clear the timeline", () => {
  const run = driver();
  expect(run.log(100, "260 104:0:1:0:1").structured?.frame.running).toBe(false);
  run.log(200, "260 104:0:0:1:0");
  expect(run.log(300, "260 104:0:1:0:1").structured?.frame.phaseId).toBe("fight/main");
  expect(run.upcoming()[0]).toMatchObject({ id: "fight/main/actualize-160", remainingMs: 16000 });
  run.log(400, wipe);
  expect(run.upcoming()).toEqual([]);
});

it.each([
  ["938F", "/vollok-3155", 11100],
  ["939F", "/siege-of-vollok-walls-of-vollok-4287", 2800],
])(
  "recovers the schedule from %s but ignores a recurring raidwide",
  (ability, next, remainingMs) => {
    const run = driver("ko");
    const source = { ...boss, name: "조라쟈" };
    expect(run.log(100, combatInput.action("9398", source)).structured?.frame.running).toBe(false);
    const aoe = combatInput.action(ability, source).replace(/^21\|/, "22|");
    expect(run.log(1000, aoe).structured?.frame.phaseId).toBe("fight/main");
    expect(run.upcoming().find(({ id }) => id.endsWith(next))?.remainingMs).toBe(remainingMs);
  },
);

it.each([
  { priority: undefined, key: "insideWest", en: "Inner West Diamond", ko: "안 왼쪽 칸" },
  {
    priority: "north",
    key: "leanCornerN",
    en: "North Corner Diamond - Lean West",
    ko: "북쪽 구석 칸 - 왼쪽",
  },
  {
    priority: "south",
    key: "leanCornerS",
    en: "South Corner Diamond - Lean West",
    ko: "남쪽 구석 칸 - 왼쪽",
  },
  {
    priority: "northSouth",
    key: "leanCornerNS",
    en: "North/South Corner Diamonds - Lean West",
    ko: "남/북쪽 구석 칸 - 왼쪽",
  },
])(
  "applies the $priority Chasm priority to eight distinct unsafe tiles",
  async ({ priority, key, en, ko }) => {
    const run = driver("en", priority);
    run.log(100, combatInput.cast("9397", boss));
    collectOuterSwords(run, 200, 8);
    const alert = run.log(300, combatInput.cast("9368", boss)).alerts[0];
    expect(run.failures).toEqual([]);
    expect(alert).toMatchObject({ messageKey: key, speechKey: key, durationMs: 6000, dueMs: 300 });
    const [english, korean] = await Promise.all([
      content.createI18n("en", entry.catalogs),
      content.createI18n("ko", entry.catalogs),
    ]);
    expect(content.translate(english, key, { values: alert?.values })).toMatchObject({ text: en });
    expect(content.translate(korean, key, { values: alert?.values })).toMatchObject({ text: ko });
  },
);

it("keeps incomplete Chasm evidence silent, then resolves the later no-cleave version one second after its first sword", () => {
  const run = driver();
  run.log(100, combatInput.cast("9397", boss));
  collectOuterSwords(run, 200, 7);
  expect(run.log(300, combatInput.cast("9368", boss)).alerts).toEqual([]);
  run.log(400, combatInput.action("939F", boss));
  run.log(1000, combatInput.cast("9397", boss));
  collectOuterSwords(run, 1100, 8);
  expect(run.tick(2099).alerts).toEqual([]);
  expect(run.tick(2100).alerts).toMatchObject([
    { messageKey: "allInside", durationMs: 6000, dueMs: 2100 },
  ]);
});

it.each([
  ["05", "03", 129.98, 126.98, "fire"],
  ["08", "03", 129.98, 126.98, "wind"],
  ["05", "02", 126.98, 129.98, "fire"],
  ["08", "02", 126.98, 129.98, "wind"],
])(
  "combines Forged Track layout %s/%s with observed swords at 600 ms",
  async (north, south, x, y, effect) => {
    const run = driver();
    run.log(100, combatInput.cast("9397", boss));
    run.log(200, map("00020001", north));
    run.log(210, map("02000100", south));
    run.log(300, combatInput.cast("935F", boss));
    run.log(500, sword("40000030", "939C", x, y));
    run.log(650, sword("40000031", "939C", 77.02, 66.02));
    expect(run.tick(899).alerts).toEqual([]);
    const alert = run.tick(900).alerts[0];
    expect(alert).toMatchObject({
      messageKey: "forgedTrack",
      speechKey: "forgedTrack",
      durationMs: 9000,
      dueMs: 900,
      values: { effect, platform: "southwest", tile: "right" },
    });
    const i18n = await content.createI18n("en", entry.catalogs);
    const movement = effect === "fire" ? "Go Far" : "Knockback";
    expect(content.translate(i18n, "forgedTrack", { values: alert?.values })).toMatchObject({
      text: movement + " Southwest + Inside Right (Facing Boss) =>",
    });
  },
);

it("uses Forged Track's generic fallback when a layout is missing and consumes the evidence", () => {
  const run = driver("ko");
  run.log(100, combatInput.cast("9397", boss));
  run.log(200, map("00020001", "05"));
  run.log(300, combatInput.cast("935F", boss));
  run.log(500, sword("40000030", "939C", 129.98, 126.98));
  run.log(650, sword("40000031", "939C", 77.02, 66.02));
  expect(run.tick(900).alerts).toMatchObject([{ messageKey: "avoidSwords", dueMs: 900 }]);
  run.log(1000, map("02000100", "03"));
  run.log(1100, combatInput.cast("935F", boss));
  expect(run.tick(1700).alerts).toMatchObject([{ messageKey: "avoidSwords", dueMs: 1700 }]);
});

it.each([
  { target: player, drum: "enumOnYou", spread: "spreadLeft", move: "stay" },
  { target: other, drum: "enumKnockback", spread: "spreadRight", move: "goAcross" },
])("selects $spread and $move from the observed Drum target", ({ target, drum, spread, move }) => {
  const run = driver();
  run.log(100, combatInput.cast("938F", boss, target));
  expect(run.tick(399).alerts).toEqual([]);
  expect(run.tick(400).alerts).toMatchObject([{ messageKey: drum, dueMs: 400 }]);
  run.log(500, sword("40000040", "9393", 105, 100));
  run.log(550, sword("40000041", "9393", 78.79, 67.79));
  expect(run.tick(700).alerts).toMatchObject([{ messageKey: spread, dueMs: 700 }]);
  expect(run.log(800, combatInput.cast("999A", boss)).alerts).toMatchObject([
    { messageKey: "frontRightKnockaround", values: { movement: move } },
  ]);
});

it("gives the boss-relative dodge but omits the platform move when Drum targets were missed", () => {
  const run = driver();
  run.log(100, combatInput.action("938F", boss));
  expect(run.log(200, combatInput.cast("999C", boss)).alerts).toMatchObject([
    { messageKey: "backLeft", dueMs: 200 },
  ]);
});

it("uses the long personal wind debuff for chains and ignores the short or other player's debuff", () => {
  const run = driver();
  const chains = combatInput.gain("301", boss, player);
  run.log(100, combatInput.action("938F", boss));
  run.log(200, combatInput.gain("830", boss, other, "00", 46));
  run.log(300, combatInput.gain("830", boss, player, "00", 8));
  expect(run.log(400, chains).alerts).toMatchObject([{ messageKey: "chainsGoAcross" }]);
  run.log(500, combatInput.gain("830", boss, player, "00", 46));
  expect(run.log(600, chains).alerts).toMatchObject([{ messageKey: "chainsStay" }]);
  run.log(700, wipe);
  expect(run.log(800, chains).alerts).toMatchObject([{ messageKey: "chainsGoAcross" }]);
});
