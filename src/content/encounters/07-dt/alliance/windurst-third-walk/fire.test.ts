import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-alliance-windurst-third-walk");
if (registration === undefined) {
  throw new Error("Missing Windurst registration");
}
const boss = { id: "40000001", name: "Shantotto the Demon" };

it.each([
  { setup: "SystemLogMessage 29:80000001:7DC:0:1594:0", hits: 4, warnings: [8500] },
  { setup: combatInput.action("C40B", boss), hits: 6, warnings: [12500] },
  { setup: undefined, hits: 6, warnings: [] },
])("uses observed Fire progress ($setup)", ({ setup, hits, warnings }) => {
  const run = encounterDriver(registration, "windurst-fire");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "558" });
  if (setup !== undefined) {
    run.log(100, setup);
  }
  run.log(200, combatInput.cast("C418", boss));
  for (let index = 0; index < hits; index += 1) {
    const ability = index === 0 ? "C419" : "C41A";
    run.log(1000 + index * 2000, combatInput.cast(ability, boss));
    run.log(2000 + index * 2000, combatInput.action(ability, boss));
    expect(run.tick(2499 + index * 2000).alerts).toEqual([]);
    run.tick(2500 + index * 2000);
  }
  expect(
    run.alerts.filter((alert) => alert.messageKey === "global.getOut").map((alert) => alert.dueMs),
  ).toEqual(warnings);
  expect(run.failures).toEqual([]);
});

it.each(["en", "ko"])(
  "keeps unknown Fire advice general in %s until Blizzard is observed",
  async (language) => {
    const run = encounterDriver(registration, "windurst-fire-unknown", language);
    const source = { ...boss, name: language === "ko" ? "악마 샨토토" : boss.name };
    run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "558" });
    run.log(100, combatInput.cast("C41A", source));
    run.log(200, combatInput.action("C41A", source));
    expect(run.session.alerts).toMatchObject([
      { messageKey: "avoidFire", dueMs: 200, durationMs: 3000 },
    ]);
    const locale = await content.createI18n(language, registration.catalogs);
    expect(content.translate(locale, "avoidFire", { language }).text).toBe(
      language === "ko" ? "불 원형 장판 피하기" : "Avoid fire circles",
    );
    run.log(1000, combatInput.action("C41B", source));
    run.log(2000, combatInput.cast("C418", source));
    expect(run.session.sharedState).toMatchObject({ fireSequenceLength: 6, fireCount: 0 });
    run.log(3000, "Director 21:80000000:4000000F:00:00:00:00");
    run.log(4000, combatInput.cast("C41A", source));
    run.log(5000, combatInput.action("C41A", source));
    expect(run.session.alerts).toMatchObject([{ messageKey: "avoidFire" }]);
  },
);
