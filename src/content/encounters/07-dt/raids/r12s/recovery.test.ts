import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find((entry) => entry.id === "dt-raid-r12s");
if (registration === undefined) {
  throw new Error("Missing R12S registration");
}
const boss = { id: "40000001", name: "Lindwurm" };
const player = { id: "10FF0001", name: "Player" };
const action = (id: string, name = "Lindwurm") => combatInput.action(id, { ...boss, name });
const cast = (id: string) => combatInput.cast(id, boss);
const gain = (id: string, count = "00") => combatInput.gain(id, boss, player, count);
const wipe = "Director 21:80000000:4000000F:00:00:00:00";

const scenarios = [
  {
    name: "Act 1",
    anchor: action("BEBD"),
    next: "phagocyte-spotlight-1-occurrence-1",
    remainingMs: 9200,
    setup: [],
    follow: action("B49A"),
    delayMs: 0,
    key: "global.dirW",
    severity: "info",
    durationMs: 3000,
    en: "W",
    ko: "서",
  },
  {
    name: "Act 2",
    anchor: action("BEBE"),
    next: "phagocyte-spotlight-1-occurrence-2",
    remainingMs: 9200,
    setup: [],
    follow: gain("BBC"),
    delayMs: 500,
    key: "fleshOrder",
    severity: "info",
    durationMs: 10000,
    en: "1",
    ko: "1",
  },
  {
    name: "Act 3",
    anchor: action("BEBF"),
    next: "untargetable",
    remainingMs: 3100,
    setup: [gain("DE6", "437")],
    follow: cast("B4A1"),
    delayMs: 0,
    key: "global.dirW",
    severity: "info",
    durationMs: 3000,
    en: "W",
    ko: "서",
  },
  {
    name: "Curtain Call",
    anchor: action("BEC0"),
    next: "phagocyte-spotlight-1-occurrence-3",
    remainingMs: 4000,
    setup: [gain("129B")],
    follow: action("B49A"),
    delayMs: 0,
    key: "getHitEast",
    severity: "alert",
    durationMs: 3000,
    en: "Spread in East Cleave",
    ko: "동쪽 부채꼴에서 산개",
  },
  {
    name: "P2 opening",
    anchor: "Director 21:80000000:80000027:15:02:330A:00",
    next: "arcadia-aflame-occurrence-1",
    remainingMs: 15200,
    setup: [],
    follow: cast("B528"),
    delayMs: 0,
    key: "global.bigAoe",
    severity: "alert",
    durationMs: 3000,
    en: "big AoE!",
    ko: "강한 전체 공격!",
  },
  {
    name: "Mutating Cells",
    anchor: action("B505"),
    next: "blood-mana",
    remainingMs: 6200,
    setup: [gain("12A1")],
    follow: action("B4FD", "Mana Sphere"),
    delayMs: 200,
    key: "manaShapesalpha",
    severity: "info",
    durationMs: 8300,
    en: "Avoid Shape AoEs, Wait by Black Hole",
    ko: "도형 장판 피하기, 블랙홀 옆에서 대기",
  },
  {
    name: "Meteor",
    anchor: action("B4F2"),
    next: "downfall",
    remainingMs: 6100,
    setup: [],
    follow: gain("1044"),
    delayMs: 0,
    key: "idyllicFireEarthTowerLater",
    severity: "info",
    durationMs: 3000,
    en: "Soak Fire/Earth Meteor (later)",
    ko: "불/땅 메테오 밟기 (나중에)",
  },
  {
    name: "Temporal Curtain",
    anchor: action("B51C"),
    next: "clone-takes-portal",
    remainingMs: 3100,
    setup: [],
    follow: cast("B509"),
    delayMs: 0,
    key: "global.bigAoe",
    severity: "alert",
    durationMs: 4700,
    en: "big AoE!",
    ko: "강한 전체 공격!",
  },
  {
    name: "Final vision",
    anchor: action("B51E", "Lindschrat"),
    next: "clone-mana-burst-x2-occurrence-2",
    remainingMs: 1200,
    setup: [],
    follow: cast("B509"),
    delayMs: 0,
    key: "global.bigAoe",
    severity: "alert",
    durationMs: 4700,
    en: "big AoE!",
    ko: "강한 전체 공격!",
  },
];

describe.each(["en", "ko"])("%s recovery", (language) => {
  it.each(scenarios)("recovers $name through subsequent guidance and wipe", async (scenario) => {
    const run = encounterDriver(registration, "r12s-recovery", language);
    const localized = (line: string) =>
      language === "ko"
        ? line
            .replaceAll("Lindwurm", "린드블룸")
            .replaceAll("Lindschrat", "인간형 분열체")
            .replaceAll("Mana Sphere", "마나 구체")
        : line;
    run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "52F" });
    run.next({
      kind: "playerSnapshot",
      elapsedMs: 0,
      playerId: player.id,
      playerName: player.name,
      job: 24,
    });
    run.log(1000, localized(scenario.anchor));
    expect(run.upcoming().find((row) => row.id.endsWith(`/${scenario.next}`))?.remainingMs).toBe(
      scenario.remainingMs,
    );
    for (const [index, line] of scenario.setup.entries()) {
      run.log(1100 + index, localized(line));
    }
    run.log(2000, localized(scenario.follow));
    expect(run.session.alerts).toHaveLength(scenario.delayMs === 0 ? 1 : 0);
    const delivered = scenario.delayMs === 0 ? run.session : run.tick(2000 + scenario.delayMs);
    expect(delivered.alerts).toMatchObject([
      {
        messageKey: scenario.key,
        speechKey: scenario.key,
        severity: scenario.severity,
        durationMs: scenario.durationMs,
        dueMs: 2000 + scenario.delayMs,
      },
    ]);
    const locale = await content.createI18n(language, registration.catalogs);
    expect(
      content.translate(locale, scenario.key, { language, values: delivered.alerts[0]?.values })
        .text,
    ).toBe(language === "ko" ? scenario.ko : scenario.en);
    run.log(3000, wipe);
    expect(run.upcoming()).toEqual([]);
    const restarted = run.log(4000, localized(action("B49A")));
    expect(restarted.sharedState).toMatchObject({
      phase: "doorboss",
      hasRot: null,
      towerAssignment: null,
      idyllic: { vision: null },
    });
    expect(restarted.alerts).toMatchObject([{ messageKey: "global.dirW", dueMs: 4000 }]);
    expect(run.failures).toEqual([]);
  });
});

it.each([
  {
    anchor: action("B51C"),
    follow: [cast("BBE2"), action("BBE2")],
    vision: 6,
  },
  {
    anchor: action("B51E", "Lindschrat"),
    follow: [action("BE5D")],
    vision: 8,
  },
])("does not reconstruct lost clone assignments at vision $vision", (scenario) => {
  const run = encounterDriver(registration, "r12s-missing-assignments", "en");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "52F" });
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 24,
  });
  run.log(1000, scenario.anchor);
  const followups = scenario.follow.map((line, index) => run.log(2000 + index * 100, line));
  expect(followups.flatMap((frame) => frame.alerts)).toEqual([]);
  expect(run.session.sharedState).toMatchObject({
    idyllic: { vision: scenario.vision, plan: null, visionEight: null },
  });
  expect(run.failures).toEqual([]);
});
