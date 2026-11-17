import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-trial-suzaku-un");
if (entry === undefined) {
  throw new Error("Missing Suzaku Unreal registration");
}
const registration = entry;
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };

function marker(id: string, target: typeof player) {
  return "TargetIcon 1B:" + target.id + ":" + target.name + ":0000:0000:" + id + ":0000:0000:0000";
}

it.each([
  { language: "en", name: "Suzaku", raidwide: "AoE", behind: "Get Behind" },
  { language: "ko", name: "주작", raidwide: "전체 공격", behind: "뒤로 이동" },
])(
  "preserves Suzaku's cast, action and marker callouts in $language",
  async ({ language, name, raidwide, behind }) => {
    const run = encounterDriver(registration, "suzaku-un", language);
    const boss = { id: "40000001", name };
    run.next(combatInput.zone(1, 0, "4F8"));
    run.next({
      kind: "playerSnapshot",
      elapsedMs: 0,
      playerId: player.id,
      playerName: player.name,
      job: 19,
    });
    run.log(20, combatInput.action("A801", boss));
    expect(run.log(30, marker("008B", other)).alerts).toEqual([]);
    expect(run.log(40, combatInput.cast("A802", { ...boss, name: "Other" })).alerts).toEqual([]);
    const warnings = [
      [combatInput.cast("A7FC", boss), "aoe", "info"],
      [marker("008B", player), "spread", "info"],
      [combatInput.cast("A7FB", boss, player), "tankBusterOnYou", "alert"],
      [combatInput.cast("A807", boss), "aoe", "info"],
      [combatInput.cast("A804", boss, boss), "tankBuster", "alert"],
      [combatInput.action("A804", boss), "getBehind", "alert"],
      [marker("00A1", other), "stackOnPlayer", "alert"],
      [combatInput.cast("A802", boss), "getOut", "alert"],
      [combatInput.cast("A803", boss), "getIn", "alert"],
    ] as const;
    for (const [index, [line, key, severity]] of warnings.entries()) {
      const dueMs = 100 + index * 100;
      expect(run.log(dueMs, line).alerts).toMatchObject([
        {
          dueMs,
          durationMs: 3000,
          messageKey: "global." + key,
          severity,
          speechKey: "global." + key,
        },
      ]);
    }
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "global.aoe")).toMatchObject({ text: raidwide });
    expect(content.translate(i18n, "global.getBehind")).toMatchObject({ text: behind });
  },
);
