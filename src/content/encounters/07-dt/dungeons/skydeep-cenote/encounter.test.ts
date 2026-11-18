import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-dungeon-skydeep-cenote");
if (entry === undefined) {
  throw new Error("Missing Skydeep Cenote registration");
}
const registration = entry;
const maulskull = { id: "40000001", name: "Maulskull" };
const position = (id: string, x: number, y: number) => `271 10F:${id}:0:00:00:${x}:${y}:0`;

it.each([
  ["13A7", "feather-ray", "troublesome-tail-10191", 4100],
  ["13A8", "firearms", "mirror-maneuver-20233", 8300],
  ["13A9", "maulskull", "stonecarver-second-30167", 1700],
])("recovers arena %s at its seal and stops on unseal", (seal, arena, event, remainingMs) => {
  const run = encounterDriver(registration, "skydeep-cenote");
  run.next(combatInput.zone(1, 0, "4AA"));
  const recovered = run.log(16000, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`);
  expect(recovered.structured?.frame.phaseId).toBe(arena + "/arena");
  expect(run.upcoming().find(({ id }) => id.endsWith("/" + event))?.remainingMs).toBe(remainingMs);
  run.log(17000, "SystemLogMessage 29:80000001:7DE:0:0:0");
  expect(run.upcoming()).toEqual([]);
});

it.each([
  ["en", "Feather Ray", "8F80", -117, -109, "Safe: NW (on hitbox)"],
  ["ko", "둥글날개", "8F81", -101, -93, "안전: 북서 (히트박스 안)"],
])(
  "finds the unique free cell after the %s shift and consumes the observations",
  async (language, name, id, west, east, expected) => {
    const run = encounterDriver(registration, "skydeep-cenote", language);
    run.next(combatInput.zone(1, 0, "4AA"));
    const boss = { id: "40000001", name };
    const current = combatInput.cast(id, boss);
    run.log(1000, position("40000002", west, -164));
    run.log(2000, combatInput.action("8F7F", boss));
    run.log(2010, position("40000003", east, -164));
    run.log(2020, position("40000004", west, -156));
    run.log(2030, position("40000005", east, -156));
    run.log(2040, position("40000005", east, -156));
    run.log(2050, position("40000001", -105, -160));
    const { alerts } = run.log(2100, current);
    expect(alerts).toMatchObject([
      { messageKey: "safeBubbleCell", values: { direction: "NW" }, dueMs: 2100 },
    ]);
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "safeBubbleCell", { values: alerts[0]?.values })).toMatchObject({
      text: expected,
    });
    expect(run.log(2200, current).alerts).toMatchObject([{ messageKey: "avoidShiftingBubbles" }]);
  },
);

it.each([
  ["13A8", "Firearms", "8E5B", "northWatchOrb", "northAwayFromOrb", "nearNorthOrb"],
  ["13A9", "Maulskull", "8F4F", "global.stackMarker", "stackThree", "stackFive"],
])(
  "uses seal evidence to determine the first %s call",
  (seal, name, skill, cutStart, first, later) => {
    const line = combatInput.cast(skill, { id: "40000001", name });
    const cut = encounterDriver(registration, "skydeep-cenote");
    cut.next(combatInput.zone(1, 0, "4AA"));
    expect(cut.log(1000, line).alerts).toMatchObject([{ messageKey: cutStart }]);
    expect(cut.log(2000, line).alerts).toMatchObject([{ messageKey: later }]);
    const anchored = encounterDriver(registration, "skydeep-cenote");
    anchored.next(combatInput.zone(1, 0, "4AA"));
    anchored.log(16000, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`);
    expect(anchored.log(17000, line).alerts).toMatchObject([{ messageKey: first }]);
    expect(anchored.log(18000, line).alerts).toMatchObject([{ messageKey: later }]);
  },
);

it.each([
  ["8F47", "dodgeThenSides", "global.sides"],
  ["8F4A", "dodgeThenMiddle", "getMiddle"],
])(
  "keeps the 10-second Shatter reminder and enables the heat warning afterward for %s",
  (id, dodge, move) => {
    const run = encounterDriver(registration, "skydeep-cenote");
    run.next(combatInput.zone(1, 0, "4AA"));
    const hit = combatInput.action(id, maulskull).replace(/^21\|/, "22|");
    const heat = combatInput.cast("8F65", maulskull);
    expect(run.log(1000, hit).alerts).toMatchObject([
      { dueMs: 1000, durationMs: 9000, messageKey: dodge },
    ]);
    expect(run.log(10999, heat).alerts).toEqual([]);
    expect(run.tick(11000).alerts).toMatchObject([{ dueMs: 11000, messageKey: move }]);
    expect(run.log(11001, heat).alerts).toMatchObject([
      { dueMs: 11001, durationMs: 7000, messageKey: "spreadAfter" },
    ]);
  },
);

it.each([
  ["8F3E", 110, "global.leftThenRight", 10000],
  ["8F3E", 90, "global.rightThenLeft", 10000],
  ["8F58", 110, "knockbackLeftThenRight", 11000],
  ["8F58", 90, "knockbackRightThenLeft", 11000],
])(
  "uses the actual Stonecarver caster position for %s at x=%s",
  (id, x, messageKey, durationMs) => {
    const run = encounterDriver(registration, "skydeep-cenote");
    run.next(combatInput.zone(1, 0, "4AA"));
    expect(run.log(1000, `263 107:40000001:${id}:100:100:0:0`).alerts).toEqual([]);
    expect(run.log(2000, `263 107:40000001:${id}:${x}:100:0:0`).alerts).toMatchObject([
      { dueMs: 2000, messageKey, durationMs },
    ]);
  },
);
