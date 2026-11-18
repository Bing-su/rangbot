import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-map-cenote-ja-ja-gural");
if (entry === undefined) {
  throw new Error("Missing Cenote Ja Ja Gural registration");
}
const registration = entry;
const player = { id: "10000001", name: "Player" };

it.each([
  { language: "en", name: "Golden Molter", spawnText: "Fortune spawned!" },
  { language: "ko", name: "황금 허물", spawnText: "Fortune 등장!" },
])(
  "warns before combat and filters the personal cast in $language",
  async ({ language, name, spawnText }) => {
    const run = encounterDriver(registration, "cenote", language);
    run.next(combatInput.zone(1, 0, "4B9"));
    run.next({
      kind: "playerSnapshot",
      elapsedMs: 0,
      playerId: player.id,
      playerName: player.name,
      job: 19,
    });
    const spawn = (at: number, actorId: string, nameId: number) =>
      run.log(
        at,
        `AddCombatant 03:${actorId}:Fortune:00:64:0000:00::${nameId}:1:100:100:0:0:0:0:0:0:0:0`,
      ).alerts;
    const first = spawn(100, "40000001", 13240);
    expect(first).toMatchObject([{ messageKey: "fortuneSpawn", dueMs: 100, severity: "info" }]);
    expect(spawn(200, "40000002", 13240)).toEqual([]);
    expect(spawn(300, "40000003", 13241)).toMatchObject([{ messageKey: "fortuneSpawn" }]);
    expect(
      [spawn(400, "40000004", 13242), spawn(500, "40000005", 13243)].map((alerts) =>
        alerts.map(({ messageKey }) => messageKey),
      ),
    ).toEqual([["troupesSpawn"], []]);
    expect(spawn(1100, "40000006", 13240)).toMatchObject([{ messageKey: "fortuneSpawn" }]);

    const boss = { id: "40000007", name };
    expect(
      run.log(1200, combatInput.cast("96B4", boss, { id: "10000002", name: "Other" })).alerts,
    ).toEqual([]);
    expect(run.log(1300, combatInput.cast("96B4", boss, player)).alerts).toMatchObject([
      { messageKey: "global.spread", dueMs: 1300 },
    ]);
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "fortuneSpawn", { values: first[0]?.values })).toMatchObject({
      text: spawnText,
    });
  },
);
