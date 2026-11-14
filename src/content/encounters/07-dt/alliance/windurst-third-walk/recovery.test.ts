import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-alliance-windurst-third-walk");
if (registration === undefined) {
  throw new Error("Missing Windurst registration");
}
const scenarios = [
  {
    name: "Shockwave",
    source: "Shantotto the Demon",
    koSource: "악마 샨토토",
    anchor: "C40B",
    cast: false,
    next: "falling-rubble-11671",
    remainingMs: 7900,
    follow: "C41E",
    followSource: "Shantotto the Demon",
    koFollowSource: "악마 샨토토",
    delayMs: 0,
    key: "awayFront",
    severity: "alert",
    en: "Avoid Front",
    ko: "앞쪽 피하기",
  },
  {
    name: "Perfect Defense",
    source: "Alexander Resurrected",
    koSource: "부활한 알렉산더",
    anchor: "C3E5",
    cast: true,
    next: "karmic-shielding-21586",
    remainingMs: 16000,
    follow: "C5FE",
    followSource: "Gordius System",
    koFollowSource: "고르디우스 시스템",
    delayMs: 0,
    key: "alexander-karmic-shielding",
    severity: "alarm",
    en: "Attack only unshielded Gordius",
    ko: "보호막 없는 시스템만 공격",
  },
  {
    name: "Divine Judgment",
    source: "Alexander Resurrected",
    koSource: "부활한 알렉산더",
    anchor: "C3E9",
    cast: false,
    next: "middle-22135",
    remainingMs: 13200,
    follow: "C3DF",
    followSource: "Alexander Resurrected",
    koFollowSource: "부활한 알렉산더",
    delayMs: 500,
    key: "avoidSpears",
    severity: "info",
    en: "Avoid spear triangles",
    ko: "회전하는 부채꼴 피하기",
  },
  {
    name: "intermission tether",
    source: "Promathia",
    koSource: "프로마시아",
    anchor: "C4A9",
    cast: false,
    next: "false-genesis-31238",
    remainingMs: 8600,
    follow: "C48D",
    followSource: "Promathia",
    koFollowSource: "프로마시아",
    delayMs: 0,
    key: "global.aoe",
    severity: "info",
    en: "AoE",
    ko: "전체 공격",
  },
  {
    name: "Deadly Rebirth",
    source: "Promathia",
    koSource: "프로마시아",
    anchor: "C4AB",
    cast: false,
    next: "middle-33206",
    remainingMs: 8200,
    follow: "C490",
    followSource: "Promathia",
    koFollowSource: "프로마시아",
    delayMs: 500,
    key: "avoidExplosions",
    severity: "info",
    en: "Avoid Puddle Explosions",
    ko: "장판 폭발 피하기",
  },
  {
    name: "Celestial Trail",
    source: "Hollow King",
    koSource: "공허의 왕",
    anchor: "BFF3",
    cast: false,
    next: "celestial-trail-1-towers-42379",
    remainingMs: 26700,
    follow: "C000",
    followSource: "Hollow King",
    koFollowSource: "공허의 왕",
    delayMs: 0,
    key: "northwest",
    severity: "info",
    en: "Northwest",
    ko: "북서쪽",
  },
];

describe.each(["en", "ko"])("%s milestone recovery", (language) => {
  it.each(scenarios)("recovers at $name through subsequent guidance and wipe", async (scenario) => {
    const run = encounterDriver(registration, "windurst-recovery", language);
    run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "558" });
    const anchorSource = {
      id: "40000001",
      name: language === "ko" ? scenario.koSource : scenario.source,
    };
    run.log(
      1000,
      scenario.cast
        ? combatInput.cast(scenario.anchor, anchorSource)
        : combatInput.action(scenario.anchor, anchorSource),
    );
    expect(run.upcoming().find((row) => row.id.endsWith(`/${scenario.next}`))?.remainingMs).toBe(
      scenario.remainingMs,
    );
    run.log(
      2000,
      combatInput.cast(scenario.follow, {
        id: "40000002",
        name: language === "ko" ? scenario.koFollowSource : scenario.followSource,
      }),
    );
    const immediate = run.session;
    run.tick(2000 + Math.max(0, scenario.delayMs - 1));
    expect(run.session.alerts).toEqual([]);
    const delivered = scenario.delayMs === 0 ? immediate : run.tick(2000 + scenario.delayMs);
    expect(delivered.alerts).toMatchObject([
      {
        messageKey: scenario.key,
        speechKey: scenario.key,
        severity: scenario.severity,
        dueMs: 2000 + scenario.delayMs,
        durationMs: 3000,
      },
    ]);
    const locale = await content.createI18n(language, registration.catalogs);
    expect(content.translate(locale, scenario.key, { language }).text).toBe(
      language === "ko" ? scenario.ko : scenario.en,
    );
    run.log(3000, "Director 21:80000000:4000000F:00:00:00:00");
    expect(run.upcoming()).toEqual([]);
    expect(run.failures).toEqual([]);
  });
});
