import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-dungeon-vanguard");
if (entry === undefined) {
  throw new Error("Missing Vanguard registration");
}
const registration = entry;
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };

it("realigns the first Syntheslither with either variant and repeats only on 8EE3", () => {
  const run = encounterDriver(registration, "vanguard");
  run.next(combatInput.zone(1, 0, "4AE"));
  const boss = { id: "40000001", name: "Zander the Snakeskinner" };
  const nextSyntheslither = () =>
    run.upcoming().find(({ id }) => id.endsWith("/syntheslither-35543"))?.remainingMs;
  run.log(1000, combatInput.action("8EE0", boss));
  const entered = run.log(46000, combatInput.action("8EE8", boss));
  expect(entered.structured?.frame.phaseId).toBe("zander/transformed-rotation");
  expect(nextSyntheslither()).toBe(8200);
  run.log(127100, combatInput.action("8EE8", boss));
  expect(nextSyntheslither()).toBe(9300);
  run.log(129300, combatInput.action("8EE3", boss));
  expect(nextSyntheslither()).toBe(8200);
});

it.each([
  ["en", "Zander the Snakeskinner", "8EE0", true, 24200],
  ["ko", "뱀영혼 잔더", "8EE2", true, 5000],
  ["en", "Zander the Snakeskinner", "8EE2", false, 5000],
])(
  "enters the second schedule with the %s combatant name %s and signal %s",
  (language, name, signal, opening, remainingMs) => {
    const run = encounterDriver(registration, "vanguard", language);
    run.next(combatInput.zone(1, 0, "4AE"));
    if (opening) {
      run.log(1000, "SystemLogMessage 29:80000001:7DC:0:1335:F");
    }
    run.tick(40000);
    expect(run.upcoming().some(({ id }) => id.endsWith("/soulbane-saber-1-30476"))).toBe(opening);
    const boss = { id: "40000001", name };
    const transformed = run.log(50000, combatInput.action(signal, boss));
    expect(transformed.structured?.frame.phaseId).toBe("zander/transformed");
    expect(run.upcoming().find(({ id }) => id.endsWith("/targetable-35242"))).toMatchObject({
      remainingMs,
    });
    expect(run.upcoming().some(({ id }) => id.includes("/opening/"))).toBe(false);
    run.log(51000, "SystemLogMessage 29:80000001:7DE:0:0:0");
    expect(run.upcoming()).toEqual([]);
  },
);

it.each([
  ["1333", "commander/arena"],
  ["1334", "protector/arena"],
  ["1335", "zander/opening"],
])("recovers arena %s after the sealing announcement was missed", (seal, phase) => {
  const run = encounterDriver(registration, "vanguard");
  run.next(combatInput.zone(1, 0, "4AE"));
  const recovered = run.log(16000, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`);
  expect(recovered.structured?.frame.phaseId).toBe(phase);
});

it.each([
  ["en", "Vanguard Sentry R8", "Dodge North/South line cleaves", "Spread + dodge grid cleaves"],
  ["ko", "뱅가드 보초병 R8", "남/북쪽 직선 장판 피하기", "산개 + 격자 장판 피하기"],
])("distinguishes the first Rush from later casts in %s", async (language, name, first, later) => {
  const run = encounterDriver(registration, "vanguard", language);
  run.next(combatInput.zone(1, 0, "4AE"));
  run.log(1000, "SystemLogMessage 29:80000001:7DC:0:1333:F");
  const rush = combatInput.cast("8ED9", { id: "40000001", name });
  expect(run.log(2000, rush).alerts).toMatchObject([
    { messageKey: "dodgeNorthSouth", dueMs: 2000, durationMs: 6000, severity: "alert" },
  ]);
  expect(run.log(2999, rush).alerts).toEqual([]);
  expect(run.log(3000, rush).alerts).toMatchObject([
    { messageKey: "spreadAndDodgeGrid", dueMs: 3000, durationMs: 6000, severity: "alert" },
  ]);
  run.log(4000, "SystemLogMessage 29:80000001:7DE:0:0:0");
  run.log(5000, "SystemLogMessage 29:80000001:7DC:0:1333:F");
  expect(run.log(6000, rush).alerts).toMatchObject([{ messageKey: "dodgeNorthSouth" }]);
  const i18n = await content.createI18n(language, registration.catalogs);
  expect(content.translate(i18n, "dodgeNorthSouth")).toMatchObject({ text: first });
  expect(content.translate(i18n, "spreadAndDodgeGrid")).toMatchObject({ text: later });
});

it("warns only the Acceleration Bomb target five seconds before expiry", () => {
  const run = encounterDriver(registration, "vanguard");
  run.next(combatInput.zone(1, 0, "4AE"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 19,
  });
  const boss = { id: "40000001", name: "Protector" };
  run.log(1000, combatInput.gain("EDA", boss, other, "00", 15));
  run.log(2000, combatInput.gain("EDA", boss, player, "00", 15));
  expect(run.tick(11999).alerts).toEqual([]);
  expect(run.tick(12000).alerts).toMatchObject([
    {
      messageKey: "global.stopMoving",
      dueMs: 12000,
      countdownMs: 5000,
      durationMs: 5000,
      severity: "alarm",
    },
  ]);
});
