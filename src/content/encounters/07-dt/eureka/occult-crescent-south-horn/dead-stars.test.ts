import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-eureka-occult-crescent-south-horn");
if (registration === undefined) {
  throw new Error("Missing South Horn");
}
const southHorn = registration;
const phobos = { id: "40000001", name: "Phobos" };
const triton = { id: "40000002", name: "Triton" };
const jump = (id: string, x: number, y: number) =>
  `264 108:${id}:A5B4:00000664:1:${x}:${y}:0:0:1234ABCD`;

function enter(strategy: string) {
  const run = encounterDriver(southHorn, "dead-stars", "en", {
    "dt-eureka-occult-crescent-south-horn.deadStarsVengefulDirection": strategy,
  });
  run.next(combatInput.zone(1, 0, "4E4"));
  run.log(100, "SystemLogMessage 29:00:7DC:00:1451:00");
  return run;
}

it.each([
  ["direction", "global.dirN", "N"],
  ["waymark", "vengefulWaymark", "A"],
  ["both", "vengefulCombined", "A (N)"],
])(
  "preserves the %s Vengeful strategy and requires two distinct landings",
  async (strategy, key, text) => {
    const run = enter(strategy);
    expect(run.log(200, jump(phobos.id, -810, 340)).alerts).toEqual([]);
    run.log(300, combatInput.action("A5BC", phobos));
    run.log(2300, jump(phobos.id, -810, 340));
    expect(run.log(2301, jump(phobos.id, -810, 340)).alerts).toEqual([]);
    const [alert] = run.log(2302, jump(triton.id, -790, 340)).alerts;
    expect(alert).toMatchObject({ messageKey: key, dueMs: 2302, durationMs: 7500 });
    if (alert === undefined) {
      throw new Error("Missing Vengeful alert");
    }
    const i18n = await content.createI18n("en", southHorn.catalogs);
    expect(content.translate(i18n, alert.messageKey, { values: alert.values ?? {} })).toMatchObject(
      { text },
    );
  },
);

it("discards an incomplete set before an unrelated later jump", () => {
  const run = enter("both");
  run.log(200, combatInput.action("A5BC", phobos));
  run.log(2200, jump(phobos.id, -810, 340));
  run.log(10000, combatInput.action("A5BF", phobos));
  expect(run.log(12000, jump(triton.id, -790, 340)).alerts).toEqual([]);

  run.log(13000, combatInput.action("A5BC", triton));
  run.log(15000, jump(triton.id, -788, 371));
  expect(run.log(15002, jump(phobos.id, -786, 373)).alerts).toMatchObject([
    { messageKey: "vengefulCombined", values: { direction: "SE", waymark: "C/D" } },
  ]);
});
