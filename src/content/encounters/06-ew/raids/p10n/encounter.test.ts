import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p10n.txt?raw";
import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "ew-raid-p10n");
if (entry === undefined) {
  throw new Error("P10N is missing from the content registry");
}
const registration = entry;

it("aggregates Silkspit markers for 500 ms and then clears the assignment", () => {
  const driver = encounterDriver(registration, "p10n");
  driver.next({ kind: "zoneSnapshot", zoneId: "47D", elapsedMs: 0 });
  driver.log(1, "ChangePrimaryPlayer 02:10000001:Player");
  const other = "TargetIcon 1B:10000002:Other:0000:0000:01CE:0000:0000:0000";
  const self = "TargetIcon 1B:10000001:Player:0000:0000:01CE:0000:0000:0000";
  driver.log(100, other);
  driver.log(200, self);
  expect(driver.tick(599).alerts).toEqual([]);
  expect(driver.tick(600).alerts).toMatchObject([
    { messageKey: "silkspitSpread", severity: "alert", dueMs: 600 },
  ]);
  expect(driver.tick(700).alerts).toEqual([]);
  driver.log(2000, other);
  expect(driver.tick(2500).alerts).toMatchObject([
    { messageKey: "avoidMarkedPlayers", severity: "info", dueMs: 2500 },
  ]);
});

it.each([
  ["en", "Pandæmonium", 21, "soakTower", "alert"],
  ["ko", "판데모니움", 24, "avoidTowers", "info"],
] as const)(
  "matches %s boss text and warns for role %i",
  (language, name, job, messageKey, severity) => {
    const driver = encounterDriver(registration, "p10n", language);
    driver.next({ kind: "zoneSnapshot", zoneId: "47D", elapsedMs: 0 });
    driver.next({
      kind: "playerSnapshot",
      playerId: "10000001",
      playerName: "Player",
      job,
      elapsedMs: 1,
    });
    const boss = { id: "40000001", name };
    expect(driver.log(100, combatInput.cast("8272", boss)).alerts).toMatchObject([
      { messageKey, severity },
    ]);
    expect(driver.log(200, combatInput.cast("825D", boss)).alerts).toMatchObject([
      { messageKey: "global.getTowers", durationMs: 5000 },
    ]);
  },
);

it("gives a neutral Wicked Step warning before the role is known", async () => {
  const driver = encounterDriver(registration, "p10n");
  driver.next({ kind: "zoneSnapshot", zoneId: "47D", elapsedMs: 0 });
  driver.log(1, "ChangePrimaryPlayer 02:10000001:Player");
  const { alerts } = driver.log(
    100,
    combatInput.cast("8272", { id: "40000001", name: "Pandæmonium" }),
  );
  expect(alerts).toMatchObject([
    { messageKey: "watchTowers", speechKey: "watchTowers", severity: "info" },
  ]);
  const i18n = await content.createI18n("en", registration.catalogs);
  expect(content.translate(i18n, "watchTowers", { language: "en" }).text).toBe("Watch the towers");
  expect(content.translate(i18n, "watchTowers", { language: "ko" }).text).toBe("기둥 위치 확인");
});

it("preserves schedules with literal Unicode matching and repeats at observed Pillars", () => {
  const document = timelineDocument.read(authored);
  const parsed = parseTimeline({ path: "p10n.txt", source });
  expect(parsed.diagnostics).toEqual([]);
  const [opening, rotation] = document.phases;
  if (opening === undefined || rotation === undefined) {
    throw new Error("Expected an opening and a rotation");
  }
  const rows = parsed.rows
    .filter((row) => row.kind === "event")
    .filter((row) => row.jump?.target !== 0)
    .flatMap((row) => {
      const signal = row.signal;
      if (signal?.fields["source"]?.[0] === String.raw`Pand\u00e6monium`) {
        return [
          { ...row, signal: { ...signal, fields: { ...signal.fields, source: ["Pandæmonium"] } } },
        ];
      }
      return [row];
    });
  scheduleMatches(
    rows.filter(({ atMs }) => atMs < 339500),
    opening,
    0,
  );
  scheduleMatches(
    rows
      .filter(({ atMs }) => atMs >= 339500)
      .flatMap((row) =>
        row.atMs === 339500 || row.jump !== undefined ? [{ ...row, signal: undefined }] : [row],
      ),
    rotation,
    339500,
  );
  expect(rows.find(({ atMs }) => atMs === 485000)?.jump).toEqual({ kind: "jump", target: 339500 });
  const begun = advance(timelineRuntime.create(document), 0, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });
  const repeat = advance(begun, 489000, "Ability", { source: "Pandæmonium", id: "825D" });
  expect(timelineRuntime.project(repeat, { horizonMs: 60000, maxRows: 30 }).rows).toContainEqual(
    expect.objectContaining({ eventId: "fight/rotation/silkspit-marked-3920", remainingMs: 52500 }),
  );
});
