import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-deep-dungeon-pilgrims-traverse-01-10");
if (entry === undefined) {
  throw new Error("Missing Pilgrim's Traverse Stones 01–10");
}
const registration = entry;

it("identifies the wide Hedge Mazing safe spot from three distinct casts", () => {
  const run = encounterDriver(registration, "ornamental-leafman", "ko");
  run.next(combatInput.zone(1, 0, "501"));
  const north = "263 107:40000002:AF37:-300:-310:0:0";
  const south = "263 107:40000003:AF37:-300:-290:0:0";
  const northwest = "263 107:40000004:AF37:-310:-310:0:0";
  expect([
    run.log(100, north).alerts,
    run.log(150, north).alerts,
    run.log(200, south).alerts,
    run.log(300, northwest).alerts,
  ]).toMatchObject([
    [],
    [],
    [],
    [{ messageKey: "hedgeSafe", values: { safe: "E" }, severity: "info", durationMs: 13200 }],
  ]);
  const boss = { id: "40000001", name: "꽃인간" };
  run.log(14000, combatInput.action("AF36", boss));
  expect([
    run.log(14100, north).alerts,
    run.log(14200, south).alerts,
    run.log(14300, northwest).alerts,
  ]).toMatchObject([[], [], [{ messageKey: "hedgeSafe", dueMs: 14300 }]]);
});

it("warns five seconds before Leafmash", () => {
  const run = encounterDriver(registration, "ornamental-leafman");
  run.next(combatInput.zone(1, 0, "501"));
  run.log(100, "StartsCasting 14:40000001:Ornamental Leafman:AC17:Leafmash:E0000000::8.00:0:0:0:0");
  expect(run.tick(3099).alerts).toEqual([]);
  expect(run.tick(3100).alerts).toMatchObject([{ messageKey: "awayFromJumps", dueMs: 3100 }]);
});
