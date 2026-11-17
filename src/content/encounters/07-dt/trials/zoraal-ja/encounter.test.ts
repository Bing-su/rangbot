import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-trial-zoraal-ja");
if (registration === undefined) {
  throw new Error("Missing Everkeep");
}
const entry = registration;
const boss = { id: "40000001", name: "Zoraal Ja" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const third = { id: "10000003", name: "Third" };
const checkpoint = "266 10A:40000001:2493:44BF";
const wipe = "Director 21:80000000:4000000F:00:00:00:00";

function driver(language = "en") {
  const run = encounterDriver(entry, "zoraal-ja", language);
  run.next(combatInput.zone(1, 0, "4B0"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: jobIds.PLD,
  });
  return run;
}

function fang(id: string, ability: string, x: string, y: string, name = "Fang") {
  return `StartsCasting 14:${id}:${name}:${ability}:Sword:E0000000::1.50:${x}:${y}:0:0`;
}

it("moves from P1 to the intermission on Soul Overflow and from the yell to P2", () => {
  const run = driver();
  expect(run.log(100, "260 104:0:1:0:1").structured?.frame.running).toBe(false);
  run.log(200, "260 104:0:0:1:0");
  expect(run.log(300, "260 104:0:1:0:1").structured?.frame.phaseId).toBe("fight/duel");
  const midpoint = run.log(168000, combatInput.cast("9370", boss));
  expect(midpoint.alerts).toMatchObject([
    { messageKey: "global.bigAoe", severity: "alert", dueMs: 168000 },
  ]);
  expect(midpoint.structured?.frame.phaseId).toBe("fight/intermission");
  expect(run.upcoming().find(({ id }) => id.endsWith("/soul-overflow-3000"))?.remainingMs).toBe(
    7000,
  );
  expect(run.log(255000, checkpoint).structured?.frame.phaseId).toBe("fight/platforms");
  expect(run.upcoming().find(({ id }) => id.endsWith("/smiting-circuit-4071"))?.remainingMs).toBe(
    15800,
  );
});

it("uses the checkpoint yell after a wipe and ignores unrelated or duplicate yells", () => {
  const run = driver();
  expect(run.log(100, "266 10A:40000001:2494:44BF").structured?.frame.running).toBe(false);
  expect(run.log(1000, checkpoint).structured?.frame.phaseId).toBe("fight/platforms");
  expect(run.log(2000, checkpoint).structured?.frame.phaseId).toBe("fight/platforms");
  expect(run.upcoming().find(({ id }) => id.endsWith("/smiting-circuit-4071"))?.remainingMs).toBe(
    14800,
  );
  run.log(2500, wipe);
  expect(run.upcoming()).toEqual([]);
  expect(run.log(4000, checkpoint).structured?.frame.phaseId).toBe("fight/platforms");
  expect(run.upcoming().find(({ id }) => id.endsWith("/smiting-circuit-4071"))?.remainingMs).toBe(
    15800,
  );
});

it("recovers the intermission from the hit without inventing the opener", () => {
  const run = driver("ko");
  const result = run.log(1000, combatInput.action("9370", { ...boss, name: "조라쟈" }));
  const frame = result.structured?.frame;
  if (frame === undefined) {
    throw new Error("Missing timeline");
  }
  expect(frame.phaseId).toBe("fight/intermission");
  const rows = timelineRuntime.project(frame, { horizonMs: 100000, maxRows: 10 }).rows;
  expect(rows.find(({ eventId }) => eventId.endsWith("/targetable-3818"))?.remainingMs).toBe(81800);
});

it.each([398400, 399400, 399500])("aligns reprise to Dawn Of An Age at %s ms", (at) => {
  const run = driver();
  run.log(1000, checkpoint);
  run.log(212000, combatInput.action("9354", boss));
  const result = run.log(at, combatInput.action("9354", boss));
  expect(result.structured?.frame.phaseId).toBe("fight/platforms");
  expect(result.structured?.frame.timelineError).toBeUndefined();
  expect(run.upcoming().find(({ id }) => id.endsWith("/gateway-6164"))?.remainingMs).toBe(14100);
});

it.each([
  [Math.PI, "backThenFront"],
  [0, "frontThenBack"],
])("uses the first sword's heading %s, suppressing the second cast", (heading, key) => {
  const run = driver();
  expect(run.log(100, `263 107:40000002:9352:100:100:0:${heading}`).alerts).toMatchObject([
    { messageKey: key, severity: "alert", dueMs: 100, durationMs: 7300 },
  ]);
  expect(run.log(200, "263 107:40000003:9352:100:100:0:0").alerts).toEqual([]);
});

it("keeps the Vorpal Trail warning offsets and cancels the second after a wipe", () => {
  const run = driver();
  const cast = combatInput.cast("934E", boss);
  expect(run.log(100, cast).alerts).toMatchObject([
    { messageKey: "contracting", dueMs: 100, durationMs: 9500 },
  ]);
  expect(run.tick(11599).alerts).toEqual([]);
  expect(run.tick(11600).alerts).toMatchObject([
    { messageKey: "expanding", dueMs: 11600, durationMs: 9500 },
  ]);
  run.log(13000, cast);
  run.log(15000, wipe);
  expect(run.tick(25000).alerts).toEqual([]);
});

it("preserves the Bitter Reaping target pair and clears it before the next use", () => {
  const run = driver();
  run.log(100, combatInput.cast("937A", boss, other));
  run.log(140, combatInput.cast("937A", boss, other));
  run.log(150, combatInput.cast("937A", boss, third));
  expect(run.tick(299).alerts).toEqual([]);
  expect(run.tick(300).alerts).toMatchObject([
    {
      messageKey: "global.tankBusterOnPlayer",
      dueMs: 300,
      severity: "info",
      values: { player: "Other + Third" },
    },
  ]);
  run.log(1500, combatInput.cast("937A", boss, player));
  expect(run.tick(1700).alerts).toMatchObject([
    { messageKey: "global.tankBusterOnYou", dueMs: 1700, severity: "info" },
  ]);
});

it.each([
  {
    mirrored: false,
    language: "en",
    name: "Fang",
    coords: [
      ["100", "89"],
      ["111", "100"],
      ["100", "111"],
    ],
    text: "West",
  },
  {
    mirrored: true,
    language: "ko",
    name: "쌍송곳니",
    coords: [
      ["78.79", "67.79"],
      ["89.79", "121.21"],
      ["121.21", "132.21"],
    ],
    text: "서쪽",
  },
])(
  "finds the one safe Chasm corner with mirrored=$mirrored in $language",
  async ({ mirrored, language, name, coords, text }) => {
    const run = driver(language);
    if (mirrored) {
      run.log(100, combatInput.cast("9359", { ...boss, name: "조라쟈" }));
    }
    for (const [index, point] of coords.entries()) {
      const [x = "", y = ""] = point;
      run.log(200 + index * 50, fang("4000001" + index, "9358", x, y, name));
    }
    expect(run.tick(399).alerts).toEqual([]);
    const alert = run.tick(400).alerts[0];
    expect(alert).toMatchObject({ messageKey: "west", speechKey: "west", dueMs: 400 });
    const i18n = await content.createI18n(language, entry.catalogs);
    expect(content.translate(i18n, "west")).toMatchObject({ text });
  },
);

it("keeps the line-cleave fallback for incomplete coordinates and resolves a later two-platform wave", () => {
  const run = driver();
  run.log(100, fang("40000010", "9361", "", "66.02"));
  expect(run.tick(2100).alerts).toMatchObject([
    { messageKey: "avoidLineCleaves", dueMs: 2100, durationMs: 10500 },
  ]);
  run.log(4000, fang("40000011", "9361", "77.02", "66.02"));
  run.log(4100, fang("40000012", "9361", "122.98", "66.02"));
  expect(run.tick(5999).alerts).toEqual([]);
  expect(run.tick(6000).alerts).toMatchObject([
    { messageKey: "insideEast", dueMs: 6000, durationMs: 10500 },
  ]);
});

it("lets the side arrive during Half Circuit's delay and consumes it on delivery", async () => {
  const run = driver("ko");
  run.log(100, combatInput.cast("936E", boss));
  run.log(200, combatInput.cast("936B", boss));
  expect(run.tick(399).alerts).toEqual([]);
  expect(run.tick(400).alerts).toMatchObject([{ messageKey: "underLeft", dueMs: 400 }]);
  run.log(500, combatInput.cast("936F", boss));
  expect(run.tick(800).alerts).toMatchObject([{ messageKey: "global.getOut", dueMs: 800 }]);
  const i18n = await content.createI18n("ko", entry.catalogs);
  expect(content.translate(i18n, "underLeft")).toMatchObject({ text: "대상 아래로 + 보스 왼쪽" });
});
