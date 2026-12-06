import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p7n.txt?raw";
import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { authoredSignal, scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Agdistis" };
const entry = registry.find(({ id }) => id === "ew-raid-p7n");
if (entry === undefined) {
  throw new Error("P7N is missing from the content registry");
}
const registration = entry;

function enter() {
  const driver = encounterDriver(registration, "p7n");
  driver.next({ kind: "zoneSnapshot", zoneId: "43D", elapsedMs: 0 });
  driver.log(0, "260|2026-11-27T00:00:00Z|0|0|0|0|0123456789abcdef");
  driver.log(1, "260|2026-11-27T00:00:00Z|0|1|0|1|0123456789abcdef");
  return driver;
}

it("retains each original source block and the two precast routes between blocks", () => {
  const document = timelineDocument.read(authored);
  const parsed = parseTimeline({ path: "p7n.txt", source });
  expect(parsed.diagnostics).toEqual([]);
  const rows = parsed.rows.filter((row) => row.kind === "event");
  for (const [id, origin, end] of [
    ["fight/opening", 0, 400000],
    ["fight/forbidden-fruit", 400000, 1000000],
    ["fight/hemitheos-holy", 1000000, Infinity],
  ] as const) {
    const body = document.phases.find((phase) => phase.id === id);
    if (body === undefined) {
      throw new Error(`Missing P7N step ${id}`);
    }
    scheduleMatches(
      rows.filter(
        (row) =>
          row.atMs >= origin &&
          row.atMs < end &&
          row.jump === undefined &&
          (origin === 0 || row.atMs !== origin),
      ),
      body,
      origin,
    );
  }
  for (const [step, target] of [
    ["fight/forbidden-fruit", 400000],
    ["fight/hemitheos-holy", 1000000],
  ] as const) {
    const signals = rows
      .filter(({ jump }) => jump?.target === target)
      .map((row) => {
        let origin = 0;
        if (row.atMs >= 1000000) {
          origin = 1000000;
        } else if (row.atMs >= 400000) {
          origin = 400000;
        }
        return {
          kind: row.signal?.kind,
          fields: row.signal?.fields,
          atMs: row.atMs - origin,
          beforeMs: row.beforeMs,
          afterMs: row.afterMs,
        };
      });
    expect(document.phases.find(({ id }) => id === step)?.enter.map(authoredSignal)).toEqual(
      signals,
    );
  }
});

it("warns for Burst four seconds ahead only after Forbidden Fruit is selected", async () => {
  const fruit = enter();
  fruit.log(250000, combatInput.cast("7800", boss));
  expect(fruit.tick(351399).alerts).toEqual([]);
  const { alerts } = fruit.tick(351400);
  expect(alerts).toMatchObject([
    { messageKey: "getTowers", speechKey: "getTowers", dueMs: 351400 },
  ]);
  const i18n = await content.createI18n("en", registration.catalogs);
  expect(content.translate(i18n, "getTowers", { language: "en" })).toMatchObject({
    text: "Get towers",
  });
  expect(content.translate(i18n, "getTowers", { language: "ko" })).toMatchObject({
    text: "기둥 들어가기",
  });

  const holy = enter();
  holy.log(250000, combatInput.cast("7807", boss));
  expect(holy.tick(351400).alerts).toEqual([]);
  holy.log(473000, combatInput.cast("7800", boss));
  expect(holy.tick(574400).alerts).toMatchObject([{ messageKey: "getTowers", dueMs: 574400 }]);

  const unresolved = enter();
  expect(unresolved.tick(351400).alerts).toEqual([]);
});

it("closes the timeline and cancels its next warning on combat exit", () => {
  const driver = enter();
  driver.log(250000, combatInput.cast("7800", boss));
  const stopped = driver.log(300000, "260|2026-11-27T00:00:00Z|0|0|0|1|0123456789abcdef");
  expect(stopped.structured?.frame.running).toBe(false);
  expect(driver.tick(351400).alerts).toEqual([]);
  const restarted = driver.log(360000, "260|2026-11-27T00:00:00Z|0|1|0|1|0123456789abcdef");
  expect(restarted.structured?.frame.phaseId).toBe("fight/opening");
});

it("recovers the opening on Agdistis's observed opening ability", () => {
  const driver = encounterDriver(registration, "p7n-recovery");
  driver.next({ kind: "zoneSnapshot", zoneId: "43D", elapsedMs: 0 });
  driver.log(100, "260|2026-11-27T00:00:00Z|0|1|0|1|0123456789abcdef");
  const recovered = driver.log(200, combatInput.action("78E3", boss));
  expect(recovered.structured?.frame.phaseId).toBe("fight/opening");
  expect(driver.upcoming()).toContainEqual(
    expect.objectContaining({ id: "fight/opening/bough-of-attis-out-158", remainingMs: 12800 }),
  );
});
