import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-alliance-jeuno-first-walk");
if (registration === undefined) {
  throw new Error("Missing Jeuno registration");
}
const scenarios = [
  {
    name: "Prishe",
    place: "141E",
    source: "Prishe Of The Distant Chains",
    localizedSource: "아득한 주박의 프리슈",
    ability: "9FE8",
    next: "knuckle-sandwich-100325",
    remainingMs: 17500,
    delayMs: 4000,
    key: "prishe-knuckle-sandwich.smallCircle",
    severity: "info",
    durationMs: 7700,
    en: "Outside small circle => in",
    ko: "안쪽 원 바깥 => 안으로",
  },
  {
    name: "Fafnir",
    place: "141F",
    source: "Fafnir The Forgotten",
    localizedSource: "파프니르",
    ability: "9F6E",
    next: "offensive-posture-200242",
    remainingMs: 9200,
    delayMs: 0,
    key: "common.getUnder",
    severity: "info",
    durationMs: 7000,
    en: "Get Under",
    ko: "대상 아래로",
  },
  {
    name: "Ark Angels",
    place: "1420",
    source: "Ark Angel MR",
    localizedSource: "아크 엔젤 MR",
    ability: "A06C",
    next: "meikyo-shisui-300222",
    remainingMs: 7200,
    delayMs: 5500,
    key: "global.knockback",
    severity: "alert",
    durationMs: 3000,
    en: "Knockback",
    ko: "넉백",
  },
  {
    name: "Shadow Lord",
    place: "1418",
    source: "Shadow Lord",
    localizedSource: "어둠의 왕",
    ability: "9F50",
    next: "giga-slash-1-400221",
    remainingMs: 7100,
    delayMs: 0,
    key: "shadow-lord-dark-nebula.lineSingleKnockback",
    severity: "alert",
    durationMs: 3000,
    en: "Knockback from line",
    ko: "선에서 넉백",
  },
];

it.each(["en", "ko"])(
  "recovers Shadow Lord at Tera Slash with subsequent %s guidance",
  async (language) => {
    const run = encounterDriver(registration, "jeuno-tera-recovery", language);
    const boss = { id: "40000001", name: language === "ko" ? "어둠의 왕" : "Shadow Lord" };
    run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4E0" });
    run.log(1000, combatInput.action("A0B9", boss));
    expect(
      run.upcoming().find((row) => row.id.endsWith("/giga-slash-nightfall-1-402487"))?.remainingMs,
    ).toBe(27100);
    run.log(2000, combatInput.cast("9F50", boss));
    expect(run.session.alerts).toMatchObject([
      {
        messageKey: "shadow-lord-dark-nebula.lineMultiKnockback",
        speechKey: "shadow-lord-dark-nebula.lineMultiKnockback",
        dueMs: 2000,
        severity: "alert",
        durationMs: 3000,
      },
    ]);
    const locale = await content.createI18n(language, registration.catalogs);
    expect(
      content.translate(locale, "shadow-lord-dark-nebula.lineMultiKnockback", { language }).text,
    ).toBe(language === "ko" ? "4연속 선에서 넉백" : "4x knockback from lines");
    run.log(3000, "Director 21:80000000:4000000F:00:00:00:00");
    expect(run.upcoming()).toEqual([]);
    run.log(4000, combatInput.cast("9F50", boss));
    expect(run.session.alerts).toMatchObject([
      { messageKey: "shadow-lord-dark-nebula.lineSingleKnockback" },
    ]);
    expect(run.failures).toEqual([]);
  },
);

it.each([
  ["9FE7", "Prishe Of The Distant Chains"],
  ["9F96", "Fafnir The Forgotten"],
  ["A177", "Shadow Lord"],
])("does not mistake recurring %s for a known timeline occurrence", (ability, name) => {
  const run = encounterDriver(registration, "jeuno-unknown-occurrence");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4E0" });
  run.log(1000, combatInput.cast(ability, { id: "40000001", name }));
  run.log(2000, combatInput.action(ability, { id: "40000001", name }));
  expect(run.upcoming()).toEqual([]);
  expect(run.failures).toEqual([]);
});

describe.each(["en", "ko"])("%s arena recovery", (language) => {
  it.each(scenarios)("recovers $name guidance from its seal", async (scenario) => {
    const run = encounterDriver(registration, "jeuno-recovery", language);
    run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4E0" });
    run.log(20000, `SystemLogMessage 29:80000001:7DD:0:${scenario.place}:0`);
    expect(run.upcoming().find((row) => row.id.endsWith(`/${scenario.next}`))?.remainingMs).toBe(
      scenario.remainingMs,
    );
    run.log(
      21000,
      combatInput.cast(scenario.ability, {
        id: "40000001",
        name: language === "ko" ? scenario.localizedSource : scenario.source,
      }),
    );
    expect(run.session.alerts).toHaveLength(scenario.delayMs === 0 ? 1 : 0);
    const immediate = run.session;
    run.tick(21000 + Math.max(0, scenario.delayMs - 1));
    expect(run.session.alerts).toEqual([]);
    const delivered = scenario.delayMs === 0 ? immediate : run.tick(21000 + scenario.delayMs);
    expect(delivered.alerts).toMatchObject([
      {
        messageKey: scenario.key,
        speechKey: scenario.key,
        severity: scenario.severity,
        dueMs: 21000 + scenario.delayMs,
        durationMs: scenario.durationMs,
      },
    ]);
    const locale = await content.createI18n(language, registration.catalogs);
    expect(content.translate(locale, scenario.key, { language }).text).toBe(
      language === "ko" ? scenario.ko : scenario.en,
    );
    run.log(30000, "SystemLogMessage 29:80000001:7DE:0:0:0");
    expect(run.upcoming()).toEqual([]);
    expect(run.failures).toEqual([]);
  });
});

it("cancels Prishe's charged warning when observed combat ends before unseal", () => {
  const run = encounterDriver(registration, "jeuno-combat-exit");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4E0" });
  run.next({
    kind: "overlayEvent",
    elapsedMs: 100,
    payload: JSON.stringify({
      type: "InCombat",
      inACTCombat: true,
      inGameCombat: true,
    }),
  });
  run.log(20000, "SystemLogMessage 29:80000001:7DD:0:141E:0");
  run.log(
    21000,
    combatInput.cast("9FE8", { id: "40000001", name: "Prishe Of The Distant Chains" }),
  );
  run.next({
    kind: "overlayEvent",
    elapsedMs: 22000,
    payload: JSON.stringify({
      type: "InCombat",
      inACTCombat: false,
      inGameCombat: false,
    }),
  });
  run.tick(26000);
  expect(run.alerts).toEqual([]);
  expect(run.upcoming()).toEqual([]);
  run.log(30000, "SystemLogMessage 29:80000001:7DD:0:141F:0");
  expect(run.session.structured?.frame.phaseId).toBe("fafnir/arena");
  expect(
    run.upcoming().find((row) => row.id.endsWith("/offensive-posture-200242"))?.remainingMs,
  ).toBe(9200);
  expect(run.failures).toEqual([]);
});

it("keeps a recovered arena running on the first out-of-combat snapshot", () => {
  const run = encounterDriver(registration, "jeuno-initial-combat");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4E0" });
  run.log(20000, "SystemLogMessage 29:80000001:7DD:0:141E:0");
  run.next({
    kind: "overlayEvent",
    elapsedMs: 20100,
    payload: JSON.stringify({ type: "InCombat", inACTCombat: false, inGameCombat: false }),
  });
  expect(run.session.structured?.frame.phaseId).toBe("prishe/arena");
  expect(
    run.upcoming().find((row) => row.id.endsWith("/knuckle-sandwich-100325"))?.remainingMs,
  ).toBe(17400);
  expect(run.failures).toEqual([]);
});
