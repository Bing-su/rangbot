import { combatInput } from "$project/tests/helpers/combat-input";
import type { InputFixture } from "$project/tests/helpers/input-fixture";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { router } from "$src/engine/encounter-router";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-deep-dungeon-pilgrims-traverse");
if (entry === undefined) {
  throw new Error("Missing Pilgrim's Traverse registration");
}
const registration = entry;
const pilgrimZones = registry
  .filter(({ id }) => id.startsWith("dt-deep-dungeon-pilgrims-traverse"))
  .map(({ id, zoneIds, encounter }) => ({ id, zoneIds, encounter }));

function enter(zone: string, logLanguage = "en") {
  const sourceId = "pilgrims-traverse";
  let state = router.create(pilgrimZones, sourceId, { logLanguage });
  function send(input: Record<string, InputFixture>) {
    state = router.step(state, {
      sourceId,
      sequence: (state.session.sequence ?? 0) + 1,
      ...input,
    }).state;
    return state.session;
  }
  send(combatInput.zone(1, 0, zone));
  return {
    send,
    log: (elapsedMs: number, body: string) =>
      send({
        kind: "log",
        elapsedMs,
        imported: false,
        line: combatInput.log(0, elapsedMs, body).line,
      }),
  };
}

it.each([
  ["501", "1C36", "24", "haste"],
  ["505", "23F8", "05", "poisonfruit"],
  ["50A", "282F", "05", "barkbalm"],
  ["50A", "282F", "09", "unknown"],
])("reads duplicate items in %s using message %s and param %s", (zone, id, param, item) => {
  const run = enter(zone);
  expect(
    run.log(100, "SystemLogMessage 29:80000001:" + id + ":0:" + param + ":0").alerts,
  ).toMatchObject([
    { messageKey: "duplicateItem", values: { item }, severity: "info", dueMs: 100 },
  ]);
  expect(run.log(200, "SystemLogMessage 29:80000001:1C4D:0:0:0").alerts).toMatchObject([
    { messageKey: "pylonActive", dueMs: 200 },
  ]);
});

it.each([
  [21, ["interruptMimic"]],
  [24, []],
])("uses the job's interrupt capability with Korean Mimic casts on job %s", (job, expected) => {
  const run = enter("504", "ko");
  run.send({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: "10000001",
    playerName: "Player",
    job,
  });
  const spell = combatInput.cast("AF34", { id: "40000001", name: "미믹" });
  expect(run.log(100, spell).alerts.map(({ messageKey }) => messageKey)).toEqual(expected);
});

it.each([
  ["en", "Poisonfruit duplicate"],
  ["ko", "숙명 중복"],
])("localizes duplicate incense in %s", async (language, expected) => {
  const i18n = await content.createI18n(language, registration.catalogs);
  expect(content.translate(i18n, "duplicateItem", { values: { item: "poisonfruit" } }).text).toBe(
    expected,
  );
});

it("dispatches both shared and floor-specific rules through the live router", () => {
  const run = enter("504", "ko");
  const boss = { id: "40000001", name: "면죄된 순진" };
  expect(run.log(100, "SystemLogMessage 29:80000001:1C4D:0:0:0").alerts).toMatchObject([
    { contentId: "dt-deep-dungeon-pilgrims-traverse", messageKey: "pylonActive" },
  ]);
  expect(run.log(200, combatInput.cast("A48B", boss)).alerts).toMatchObject([
    {
      contentId: "dt-deep-dungeon-pilgrims-traverse-31-40",
      messageKey: "knockbacks",
      durationMs: 18000,
    },
  ]);
});
