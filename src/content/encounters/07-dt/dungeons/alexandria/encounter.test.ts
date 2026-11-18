import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-dungeon-alexandria");
if (entry === undefined) {
  throw new Error("Missing Alexandria registration");
}
const registration = entry;
const player = { id: "10000001", name: "Player" };
const ally = { id: "10000002", name: "Ally" };

const marker = (id: string, target: typeof player) =>
  `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;

const interferon = (actorId: string, npcNameId: string) =>
  `AddCombatant 03:${actorId}:Interferon:00:64:0000:00::${npcNameId}:1:100:100:0:0:0:0:0:0:0:0`;

it.each([
  ["1104", "antivirus", "immune-response-sides-10242", 9200],
  ["118F", "amalgam", "disassembly-20197", 4700],
  ["1193", "eliminator", "partition-30205", 5500],
])("recovers arena %s at the observed seal", (seal, phase, rowId, remainingMs) => {
  const run = encounterDriver(registration, "alexandria");
  run.next(combatInput.zone(1, 0, "4AF"));
  const recovered = run.log(16000, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`);
  expect(recovered.structured?.frame.phaseId).toBe(phase + "/arena");
  expect(run.upcoming().find(({ id }) => id.endsWith("/" + rowId))?.remainingMs).toBe(remainingMs);
});

it.each([
  ["en", "Eliminator", "21"],
  ["ko", "일리미네이터", "22"],
])(
  "recovers from Holo Ark and preserves its five-second warning delay in %s",
  (language, name, lineType) => {
    const run = encounterDriver(registration, "alexandria", language);
    run.next(combatInput.zone(1, 0, "4AF"));
    const hit = combatInput.action("8FB5", { id: "40000001", name });
    const recovery = run.log(10000, hit.replace(/^21\|/, lineType + "|"));
    expect(recovery.structured?.frame.phaseId).toBe("eliminator/arena");
    expect(run.upcoming().find(({ id }) => id.endsWith("/holo-ark-31573"))?.remainingMs).toBe(9900);
    expect(run.tick(14999).alerts).toEqual([]);
    expect(run.tick(15000).alerts).toMatchObject([{ messageKey: "global.aoe", dueMs: 15000 }]);
    run.log(20000, "SystemLogMessage 29:80000001:7DE:0:0:0");
    expect(run.upcoming()).toEqual([]);
  },
);

it.each([
  ["en", "In => Avoid => In => In => Avoid"],
  ["ko", "안으로 => 피하기 => 안으로 => 안으로 => 피하기"],
])(
  "calls the observed five distinct Interferons once at the source deadline in %s",
  async (language, text) => {
    const run = encounterDriver(registration, "alexandria", language);
    run.next(combatInput.zone(1, 0, "4AF"));
    const actor = "40000001";
    run.log(1000, interferon(actor, "12842"));
    run.log(1001, interferon(actor, "12842"));
    for (const [index, npcNameId] of ["12843", "12842", "12842", "12843"].entries()) {
      run.log(1002 + index, interferon("4000000" + (index + 2), npcNameId));
    }
    expect(run.tick(1499).alerts).toEqual([]);
    const { alerts } = run.tick(1500);
    expect(alerts).toMatchObject([
      {
        messageKey: "interferonOrder",
        values: { first: "in", second: "avoid", third: "in", fourth: "in", fifth: "avoid" },
        dueMs: 1500,
        durationMs: 15000,
      },
    ]);
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "interferonOrder", { values: alerts[0]?.values })).toMatchObject(
      { text },
    );
    expect(run.tick(1600).alerts).toEqual([]);
  },
);

it("discards incomplete Interferon waves at the first Purge hit", () => {
  const run = encounterDriver(registration, "alexandria");
  run.next(combatInput.zone(1, 0, "4AF"));
  for (const suffix of [1, 2, 3, 4]) {
    run.log(1000 + suffix, interferon("4000000" + suffix, "12842"));
  }
  expect(run.tick(1600).alerts).toEqual([]);
  run.log(2000, combatInput.action("8E1E", { id: "40000001", name: "Interferon R" }));
  run.log(2100, interferon("40000005", "12843"));
  expect(run.tick(2600).alerts).toEqual([]);
});

it("uses the 500 ms stack delay to see a reordered Disinfection marker", () => {
  const run = encounterDriver(registration, "alexandria");
  run.next(combatInput.zone(1, 0, "4AF"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 19,
  });
  run.log(1000, marker("003E", ally));
  expect(run.log(1100, marker("0158", player)).alerts).toMatchObject([
    { messageKey: "avoidStackWithCleave", dueMs: 1100 },
  ]);
  expect(run.tick(1500).alerts).toEqual([]);
  run.log(1800, combatInput.action("8E21", { id: "40000001", name: "Antivirus X" }));
  run.log(2000, marker("003E", ally));
  expect(run.tick(2499).alerts).toEqual([]);
  expect(run.tick(2500).alerts).toMatchObject([
    { messageKey: "global.stackOnPlayer", values: { player: "Ally" }, dueMs: 2500 },
  ]);
});

it("uses the active arena to distinguish tankbuster and spread on marker 00DA", () => {
  const run = encounterDriver(registration, "alexandria");
  run.next(combatInput.zone(1, 0, "4AF"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 19,
  });
  const selfMarker = marker("00DA", player);
  expect(run.log(1000, selfMarker).alerts).toEqual([]);
  run.log(2000, "SystemLogMessage 29:80000001:7DC:0:118F:F");
  expect(run.log(2100, selfMarker).alerts).toMatchObject([
    { messageKey: "global.tankBusterOnYou" },
  ]);
  run.log(3000, "SystemLogMessage 29:80000001:7DE:0:0:0");
  run.log(4000, "SystemLogMessage 29:80000001:7DC:0:1193:F");
  expect(run.log(4100, selfMarker).alerts).toMatchObject([{ messageKey: "global.spread" }]);
  expect(run.log(4200, marker("00DA", ally)).alerts).toEqual([]);
});

it.each([
  ["Amalgam", "8DF1", "global.tankBusterOnYou"],
  ["일리미네이터", "8F9D", "global.spread"],
] as const)("reads 00DA from the observed %s cast without a seal", (name, ability, messageKey) => {
  const run = encounterDriver(registration, "alexandria");
  run.next(combatInput.zone(1, 0, "4AF"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 19,
  });
  run.log(100, combatInput.cast(ability, { id: "40000001", name }));
  const warning = run.log(200, marker("00DA", player));
  expect(warning.structured?.frame.phaseId).toBeUndefined();
  expect(warning.alerts).toMatchObject([{ messageKey, dueMs: 200 }]);
  run.log(300, "SystemLogMessage 29:80000001:7DE:0:0:0");
  expect(run.log(400, marker("00DA", player)).alerts).toEqual([]);
});
