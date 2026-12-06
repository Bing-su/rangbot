import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p11n.txt?raw";
import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { authoredSignal, scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { registry } from "$src/content/registry";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "ew-raid-p11n");
if (entry === undefined) {
  throw new Error("P11N is missing from the content registry");
}
const registration = entry;

function enter() {
  const driver = encounterDriver(registration, "p11n", "ko");
  driver.next({ kind: "zoneSnapshot", zoneId: "47F", elapsedMs: 0 });
  driver.log(1, "ChangePrimaryPlayer 02:10000001:Player");
  return driver;
}

it("reports both Dike assignments after 500 ms and resets for the next pair", () => {
  const driver = enter();
  const other = "TargetIcon 1B:10000002:Other:0000:0000:00DA:0000:0000:0000";
  const self = "TargetIcon 1B:10000001:Player:0000:0000:00DA:0000:0000:0000";
  driver.log(100, other);
  driver.log(200, self);
  expect(driver.tick(599).alerts).toEqual([]);
  expect(driver.tick(600).alerts).toMatchObject([
    { messageKey: "global.tankBusterOnYou", severity: "info", dueMs: 600 },
  ]);
  expect(driver.log(700, self).alerts).toEqual([]);
  driver.log(12000, other);
  expect(driver.tick(12500).alerts).toMatchObject([{ messageKey: "tankBusters", dueMs: 12500 }]);
});

it("distinguishes the boss and its double in Korean", () => {
  const driver = enter();
  expect(
    driver.log(100, combatInput.cast("81D7", { id: "40000001", name: "테미스" })).alerts,
  ).toEqual([]);
  expect(
    driver.log(200, combatInput.cast("81D7", { id: "40000002", name: "테미스의 환영" })).alerts,
  ).toMatchObject([{ messageKey: "lineThenInOnDark", severity: "info" }]);
});

it("retains the source windows and repeats on the later center signal", () => {
  const document = timelineDocument.read(authored);
  const parsed = parseTimeline({ path: "p11n.txt", source });
  expect(parsed.diagnostics).toEqual([]);
  const [opening, rotation] = document.phases;
  if (opening === undefined || rotation === undefined) {
    throw new Error("Expected an opening and a rotation");
  }
  const rows = parsed.rows
    .filter((row) => row.kind === "event")
    .filter((row) => row.jump?.target !== 0);
  scheduleMatches(
    rows.filter(({ atMs }) => atMs < 391400),
    opening,
    0,
  );
  scheduleMatches(
    rows
      .filter(({ atMs }) => atMs >= 391400)
      .flatMap((row) =>
        row.atMs === 391400 || row.jump !== undefined ? [{ ...row, signal: undefined }] : [row],
      ),
    rotation,
    391400,
  );
  expect(rows.find(({ atMs }) => atMs === 599600)?.jump).toEqual({ kind: "jump", target: 391400 });
  expect(rotation.enter.map(authoredSignal)).toEqual([
    {
      kind: "Ability",
      fields: { id: ["8235"], source: ["Themis"] },
      atMs: 391400,
      beforeMs: 15000,
      afterMs: 15000,
    },
    {
      kind: "Ability",
      fields: { id: ["8235"], source: ["Themis"] },
      atMs: 208200,
      beforeMs: 30000,
      afterMs: 30000,
    },
  ]);
  const begun = advance(timelineRuntime.create(document), 0, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });
  const repeat = advance(begun, 604000, "Ability", { source: "Themis", id: "8235" });
  expect(timelineRuntime.project(repeat, { horizonMs: 6000, maxRows: 10 }).rows).toContainEqual(
    expect.objectContaining({ eventId: "fight/rotation/dineis-cast-3964", remainingMs: 5000 }),
  );
});
