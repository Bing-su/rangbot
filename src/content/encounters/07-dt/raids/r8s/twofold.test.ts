import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const entry = registry.find(({ id }) => id === "dt-raid-r8s");
if (entry === undefined) {
  throw new Error("Missing R8S registration");
}
const registration = entry;
const player = { id: "10FF0001", name: "Player" };
const other = { id: "10FF0002", name: "Player" };
const point = (id: string, x: number, y: number) => `271 10F:${id}:0:00:00:${x}:${y}:0`;
const tether = (id: string) =>
  `Tether 23:40000001:Howling Blade:${id}:Player:0000:0000:0054:0000:0000:0000`;

function driver(language = "en") {
  const run = encounterDriver(registration, "r8s-twofold", language);
  const boss = { id: "40000001", name: language === "en" ? "Howling Blade" : "하울링 블레이드" };
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4EF" });
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 24,
  });
  run.log(100, combatInput.cast("A471", boss));
  return { run, boss };
}

it.each([
  ["en", 115, "SE", "Pass Tether to SE", ["NE", "NW", "SW"]],
  ["ko", 115, "SE", "선 넘기기: 남동", ["NE", "NW", "SW"]],
  ["en", 85, "SW", "Pass Tether to SW", ["NW", "NE", "SE"]],
  ["ko", 85, "SW", "선 넘기기: 남서", ["NW", "NE", "SE"]],
] as const)(
  "preserves the %s route starting on the %i side",
  async (language, x, start, text, steps) => {
    const { run, boss } = driver(language);
    run.log(200, point(player.id, x, 85));
    expect(run.log(300, tether(player.id)).alerts).toMatchObject([
      { messageKey: "passTether", dueMs: 300, severity: "info", values: { dir: start } },
    ]);
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "passTether", { language, values: { dir: start } }).text).toBe(
      text,
    );
    for (const [index, dir] of steps.entries()) {
      const atMs = 1000 + index * 2000;
      run.log(atMs, point(player.id, x, 85));
      expect(run.log(atMs + 100, combatInput.action("A472", boss)).alerts).toMatchObject([
        { messageKey: "passTether", dueMs: atMs + 100, durationMs: 3000, values: { dir } },
      ]);
    }
    expect(run.log(7100, combatInput.action("A472", boss)).alerts).toEqual([]);
    expect(run.frames.flatMap((frame) => frame.positionRequests)).toEqual([]);
  },
);

it.each([true, false])(
  "keeps the pass-time owner when tether identity changes during acquisition: %s",
  (you) => {
    const { run, boss } = driver();
    const target = you ? player : other;
    run.log(200, point(target.id, 125, 110));
    run.log(300, tether(target.id));
    run.log(2000, combatInput.action("A472", boss));
    const request = run.request();
    run.log(2050, tether(you ? other.id : player.id));
    expect(
      run.reply(2100, request, {
        kind: "positions",
        positions: [{ actorId: player.id, sampledAtMs: 2090, x: 75, y: 110 }],
      }).alerts,
    ).toMatchObject([
      { messageKey: you ? "passTether" : "baitNear", dueMs: 2100, values: { dir: "NE" } },
    ]);
  },
);

it("withholds a directional pass without the initial side, then clears it on wipe", () => {
  const { run, boss } = driver();
  run.log(200, point(player.id, 75, 110));
  const frame = run.log(300, combatInput.action("A472", boss));
  expect(frame.alerts).toEqual([]);
  expect(frame.ruleTrace.some(({ reason }) => reason === "insufficientEvidence")).toBe(true);
  run.log(400, "Director 21:80034E6C:4000000F:4EF:00:00:00");
  run.log(500, combatInput.cast("A471", boss));
  expect(run.session.sharedState).toMatchObject({
    twofoldSide: null,
    twofoldWave: 0,
    twofoldYou: false,
  });
  run.log(600, point(other.id, 75, 110));
  expect(run.log(700, tether(other.id)).alerts).toMatchObject([
    { messageKey: "tetherDirection", values: { dir: "SW" } },
  ]);
});
