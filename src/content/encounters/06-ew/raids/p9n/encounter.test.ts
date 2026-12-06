import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p9n.txt?raw";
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

const boss = { id: "40000001", name: "Kokytos" };
const entry = registry.find(({ id }) => id === "ew-raid-p9n");
if (entry === undefined) {
  throw new Error("P9N is missing from the content registry");
}
const registration = entry;
const document = timelineDocument.read(authored);

it("tells players to move away from Comet Burst", async () => {
  const driver = encounterDriver(registration, "p9n");
  driver.next({ kind: "zoneSnapshot", zoneId: "47B", elapsedMs: 0 });
  const comet = { id: "40000002", name: "Comet" };
  const { alerts } = driver.log(100, combatInput.cast("8136", comet));
  expect(alerts).toMatchObject([
    { messageKey: "global.moveAway", speechKey: "global.moveAway", severity: "info" },
  ]);
  const i18n = await content.createI18n("en", registration.catalogs);
  expect(content.translate(i18n, "global.moveAway", { language: "en" })).toMatchObject({
    text: "Move away!",
  });
  expect(content.translate(i18n, "global.moveAway", { language: "ko" })).toMatchObject({
    text: "멀어지기!",
  });
});

it.each([
  ["8148", "Get Behind and Under", "보스 뒤 그리고 안으로"],
  ["814A", "Go Front and Under", "보스 앞 그리고 안으로"],
  ["8147", "Get Behind and Out", "보스 뒤 바깥쪽으로"],
  ["8149", "Go Front and Out", "보스 앞 바깥쪽으로"],
] as const)("renders the safe Roundhouse position for %s", async (id, en, ko) => {
  const driver = encounterDriver(registration, "p9n");
  driver.next({ kind: "zoneSnapshot", zoneId: "47B", elapsedMs: 0 });
  const { alerts } = driver.log(100, combatInput.cast(id, boss));
  expect(alerts).toHaveLength(1);
  const [alert] = alerts;
  expect(alert?.dueMs).toBe(100);
  const i18n = await content.createI18n("en", registration.catalogs);
  for (const [language, text] of [
    ["en", en],
    ["ko", ko],
  ] as const) {
    for (const key of [alert?.messageKey, alert?.speechKey]) {
      expect(key).toBeDefined();
      expect(content.translate(i18n, key ?? "", { language })).toMatchObject({ text });
    }
  }
});

it("retains both mage blocks, source syncs and the conditional repeat", () => {
  const parsed = parseTimeline({ path: "p9n.txt", source });
  expect(parsed.diagnostics).toEqual([]);
  const [opening, rotation] = document.phases;
  if (opening === undefined || rotation === undefined) {
    throw new Error("Expected an opening and a rotation");
  }
  const rows = parsed.rows
    .filter((row) => row.kind === "event")
    .filter((row) => row.jump?.target !== 0);
  scheduleMatches(
    rows.filter(({ atMs }) => atMs < 304300),
    opening,
    0,
  );
  scheduleMatches(
    rows
      .filter(({ atMs }) => atMs >= 304300)
      .flatMap((row) =>
        row.atMs === 304300 || row.jump !== undefined ? [{ ...row, signal: undefined }] : [row],
      ),
    rotation,
    304300,
  );
  expect(rows.find(({ atMs }) => atMs === 549800)?.jump).toEqual({ kind: "jump", target: 304300 });
  const begun = advance(timelineRuntime.create(document), 0, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });
  const repeat = advance(begun, 550000, "Ability", { source: boss.name, id: "8118" });
  expect(timelineRuntime.project(repeat, { horizonMs: 30000, maxRows: 10 }).rows).toContainEqual(
    expect.objectContaining({
      eventId: "fight/rotation/iceflame-summoning-3252",
      remainingMs: 20900,
    }),
  );
});

it.each([
  ["814E", "fight/opening/fire-iii-resolve-563"],
  ["814F", "fight/opening/blizzard-iii-resolve-760"],
] as const)("recovers directly to the opening mage cast %s", (id, eventId) => {
  const idle = timelineRuntime.create(document);
  expect(advance(idle, 1000, "Ability", { source: boss.name, id: "8118" }).running).toBe(false);
  const recovered = advance(idle, 1000, "Ability", { source: boss.name, id });
  expect(timelineRuntime.project(recovered, { horizonMs: 8000, maxRows: 10 }).rows).toContainEqual(
    expect.objectContaining({ eventId, remainingMs: 7900 }),
  );
});
