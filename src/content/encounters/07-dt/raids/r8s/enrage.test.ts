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
const boss = { id: "40000001", name: "Howling Blade" };
const hit = (id: string, duration = 11.8, name = boss.name) =>
  `StartsCasting 14:${boss.id}:${name}:${id}:Action:E0000000::${duration.toFixed(2)}:0:0:0:0`;
function driver(language = "en") {
  const run = encounterDriver(registration, "r8s-enrage", language);
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4EF" });
  return run;
}

it("keeps all four platform changes at cast end and stops after the fifth platform", () => {
  const run = driver();
  for (const [atMs, id, duration, dueMs, key, number] of [
    [1000, "AA0A", 14.8, 15800, "numberedPlatform", 1],
    [20000, "A49C", 11.8, 31800, "numberedPlatform", 2],
    [40000, "A49C", 11.8, 51800, "numberedPlatform", 3],
    [60000, "A49C", 11.8, 71800, "finalPlatform", undefined],
    [80000, "A49C", 11.8, 91800, undefined, undefined],
  ] as const) {
    run.log(atMs, hit(id, duration));
    expect(run.tick(dueMs - 1).alerts).toEqual([]);
    const alerts = run.tick(dueMs).alerts;
    expect(alerts).toMatchObject(
      key === undefined ? [] : [{ messageKey: key, dueMs, severity: "info", durationMs: 3000 }],
    );
    expect(alerts[0]?.values?.["number"]).toBe(number);
  }
  expect(run.log(100000, combatInput.cast("A494", boss)).alerts).toEqual([]);
});

it.each(["en", "ko"])(
  "keeps unnumbered platform advice on an unknown %s cut start",
  async (language) => {
    const run = driver(language);
    const name = language === "en" ? boss.name : "하울링 블레이드";
    run.log(0, "260 104:1:1:1:1");
    expect(run.log(100, combatInput.cast("A494", { ...boss, name })).alerts).toMatchObject([
      { messageKey: "stackEight", dueMs: 100, durationMs: 15000 },
    ]);
    run.log(1000, hit("A49C", 11.8, name));
    expect(run.tick(12799).alerts).toEqual([]);
    expect(run.tick(12800).alerts).toMatchObject([
      {
        messageKey: "unknownPlatform",
        speechKey: "unknownPlatform",
        dueMs: 12800,
        severity: "info",
      },
    ]);
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "unknownPlatform", { language }).text).toBe(
      language === "en" ? "Move if another platform remains" : "다른 플랫폼이 남았다면 이동",
    );
    run.log(14000, hit("A49C", 11.8, name));
    run.log(15000, "Director 21:80034E6C:4000000F:4EF:00:00:00");
    expect(run.tick(25800).alerts).toEqual([]);
  },
);

it.each([
  [combatInput.action("A82D", boss), 1],
  [combatInput.cast("AA02", boss), 1],
  [hit("AA0A", 14.8), 2],
] as const)("establishes platform progress from %s", (anchor, number) => {
  const run = driver();
  run.log(100, anchor);
  run.tick(16000);
  run.log(20000, hit("A49C"));
  expect(run.tick(31800).alerts).toMatchObject([
    { messageKey: "numberedPlatform", values: { number } },
  ]);
});

it("does not reuse a pre-wipe pull to number platform changes", () => {
  const run = driver();
  run.log(0, "260 104:1:0:1:1");
  run.log(10, "260 104:1:1:1:1");
  run.log(100, hit("A49C"));
  expect(run.tick(11900).alerts).toMatchObject([
    { messageKey: "numberedPlatform", values: { number: 1 } },
  ]);
  run.log(12000, "Director 21:80034E6C:4000000F:4EF:00:00:00");
  run.log(13000, hit("A49C"));
  expect(run.tick(24800).alerts).toMatchObject([{ messageKey: "unknownPlatform" }]);
});

it("does not rewind known progress on earlier opening signals", () => {
  const run = driver();
  run.log(100, hit("AA0A", 14.8));
  run.tick(14900);
  run.log(20000, hit("A49C"));
  run.tick(31800);
  for (const signal of [
    combatInput.action("A82D", boss),
    combatInput.cast("AA02", boss),
    hit("AA0A", 14.8),
  ]) {
    run.log(33000, signal);
  }
  expect(run.session.sharedState).toMatchObject({ platforms: 3 });
  run.tick(47800);
  run.log(50000, hit("A49C"));
  expect(run.tick(61800).alerts).toMatchObject([
    { messageKey: "numberedPlatform", values: { number: 3 } },
  ]);
});
