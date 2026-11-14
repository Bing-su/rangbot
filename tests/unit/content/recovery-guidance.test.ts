import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { r4nCleave, r4nPosition } from "$project/tests/helpers/r4n";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

it.each(["en", "ko"])(
  "restores R4N forecast and grouped clone guidance in %s",
  async (language) => {
    const registration = registry.find(({ id }) => id === "dt-raid-r4n");
    if (registration === undefined) {
      throw new Error("Missing R4N");
    }
    const run = encounterDriver(registration, "r4n-recovered", language);
    const boss = { id: "40000001", name: language === "en" ? "Wicked Thunder" : "위키드 선더" };
    run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4CF" });
    run.log(100, combatInput.action("92AD", boss));
    expect(run.upcoming().find((row) => row.id.endsWith("/fourfold-blast-1218"))?.remainingMs).toBe(
      20400,
    );
    run.log(1000, combatInput.cast("92BC", boss));
    run.log(2100, r4nPosition("40000002", Math.PI));
    run.log(2200, r4nCleave("40000002", "left"));
    expect(run.tick(2700).alerts).toEqual([]);
    run.log(2800, r4nPosition("40000003", Math.PI / 2));
    run.log(2900, r4nCleave("40000003", "right"));
    expect(run.tick(3400).alerts).toMatchObject([
      {
        messageKey: "twice",
        speechKey: "twice",
        severity: "info",
        dueMs: 3400,
        durationMs: 7300,
        values: { dir: "NE" },
      },
    ]);
    const locale = await content.createI18n(language, registration.catalogs);
    expect(content.translate(locale, "twice", { values: { dir: "NE" } }).text).toBe(
      language === "en" ? "NE x2" : "북동 x2",
    );
    run.log(3500, "Director 21:80000000:4000000F:00:00:00:00");
    expect(run.upcoming()).toEqual([]);
    expect(run.failures).toEqual([]);
  },
);

it.each(["en", "ko"])("keeps the source-empty R7N registration silent in %s", (language) => {
  const registration = registry.find(({ id }) => id === "dt-raid-r7n");
  if (registration === undefined) {
    throw new Error("Missing R7N");
  }
  const run = encounterDriver(registration, "r7n-empty", language);
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4EC" });
  run.log(0, "260 104:1:0:1:1");
  run.log(100, "260 104:1:1:1:1");
  run.tick(60000);
  expect(run.upcoming()).toEqual([]);
  expect(run.alerts).toEqual([]);
  run.log(60100, "Director 21:80000000:4000000F:00:00:00:00");
  expect(run.upcoming()).toEqual([]);
  expect(run.failures).toEqual([]);
});

const cases = [
  {
    id: "dt-raid-r9n",
    zone: "528",
    boss: "Vamp Fatale",
    koreanBoss: "뱀프 파탈",
    anchor: "B35B",
    row: "middle-551",
    probeMs: 1000,
    remainingMs: 5200,
    cast: "BEB8",
    message: "rightMax",
    severity: "info",
    durationMs: 3000,
    en: "Right max melee => Left max melee",
    ko: "오른쪽 칼끝딜 => 왼쪽 칼끝딜",
  },
  {
    id: "dt-raid-r9n",
    zone: "528",
    boss: "Vamp Fatale",
    koreanBoss: "뱀프 파탈",
    anchor: "B342",
    row: "pulping-pulse-3393",
    probeMs: 1000,
    remainingMs: 6000,
    cast: "BEBA",
    message: "leftMax",
    severity: "info",
    durationMs: 3000,
    en: "Left max melee => Right max melee",
    ko: "왼쪽 칼끝딜 => 오른쪽 칼끝딜",
  },
  {
    id: "dt-raid-r5n",
    zone: "4E8",
    boss: "Dancing Green",
    koreanBoss: "댄싱 그린",
    anchor: "A6FF",
    row: "funky-floor-774",
    probeMs: 1000,
    remainingMs: 3100,
    cast: "A6C9",
    message: "west",
    severity: "info",
    durationMs: 3000,
    en: "West",
    ko: "서쪽",
  },
  {
    id: "dt-raid-r6n",
    zone: "4EA",
    boss: "Sugar Riot",
    koreanBoss: "슈거 라이엇",
    anchor: "A663",
    row: "taste-of-fire-taste-of-thunder-cast-3302",
    probeMs: 1000,
    remainingMs: 22100,
    cast: "A65B",
    message: "waterStacks",
    severity: "info",
    durationMs: 3000,
    en: "Healer Groups (in water)",
    ko: "물에서 힐러 그룹 쉐어",
  },
  {
    id: "dt-raid-r2n",
    zone: "4CB",
    boss: "Honey B. Lovely",
    koreanBoss: "허니 B. 러블리",
    anchor: "917A",
    row: "fracture-971",
    probeMs: 1000,
    remainingMs: 9000,
    cast: "9173",
    message: "awayFromFront",
    severity: "alert",
    durationMs: 3000,
    en: "Away From Front",
    ko: "대상 전방 피하기",
  },
  {
    id: "dt-raid-r3n",
    zone: "4CD",
    boss: "Brute Bomber",
    koreanBoss: "브루트 봄버",
    anchor: "93BE",
    row: "lariat-combo-cast-2037",
    probeMs: 11000,
    remainingMs: 28000,
    cast: "9ADC",
    message: "eastWest",
    severity: "info",
    durationMs: 15000,
    en: "East, then West",
    ko: "동쪽 => 서쪽",
  },
] as const;

it.each(
  cases.flatMap((scenario) => (["en", "ko"] as const).map((language) => ({ scenario, language }))),
)(
  "recovers $scenario.id on $scenario.anchor and delivers subsequent $language guidance without an opening",
  async ({ scenario, language }) => {
    const registration = registry.find(({ id }) => id === scenario.id);
    if (registration === undefined) {
      throw new Error(`Missing ${scenario.id}`);
    }
    const run = encounterDriver(registration, scenario.id, language);
    const boss = {
      id: "40000001",
      name: language === "en" ? scenario.boss : scenario.koreanBoss,
    };
    run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: scenario.zone });
    expect(run.upcoming()).toEqual([]);
    run.log(1000, combatInput.action(scenario.anchor, boss));
    run.tick(scenario.probeMs);
    expect(run.upcoming().find((row) => row.id.endsWith(`/${scenario.row}`))?.remainingMs).toBe(
      scenario.remainingMs,
    );
    const alert = run.log(scenario.probeMs + 100, combatInput.cast(scenario.cast, boss)).alerts[0];
    if (alert === undefined) {
      throw new Error(`Missing post-recovery guidance for ${scenario.id}`);
    }
    expect(alert).toMatchObject({
      messageKey: scenario.message,
      speechKey: scenario.message,
      dueMs: scenario.probeMs + 100,
      severity: scenario.severity,
      durationMs: scenario.durationMs,
    });
    const locale = await content.createI18n(language, registration.catalogs);
    expect(content.translate(locale, alert.messageKey)).toMatchObject({
      text: scenario[language],
    });
    expect(run.failures).toEqual([]);
    run.log(scenario.probeMs + 200, "Director 21:80000000:4000000F:00:00:00:00");
    expect(run.upcoming()).toEqual([]);
  },
);
