import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p6n.txt?raw";
import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { authoredSignal, scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { content } from "$src/engine/content";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";
import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Hegemone" };
const player = { id: "10000001", name: "Player" };
const registration = encounter(loadEncounterAssets("./encounters/06-ew/raids/p6n"));

function enter() {
  const driver = encounterDriver(registration, "p6n");
  driver.next({ kind: "zoneSnapshot", zoneId: "43B", elapsedMs: 0 });
  driver.log(1, "ChangePrimaryPlayer 02:10000001:Player");
  return driver;
}

it("waits for both Synergy markers and discards the prior assignment before the next pair", () => {
  const driver = enter();
  const markerOnOther = "TargetIcon 1B:10000002:Other:0000:0000:0157:0000:0000:0000";
  const markerOnSelf = "TargetIcon 1B:10000001:Player:0000:0000:0157:0000:0000:0000";
  expect(driver.log(100, markerOnOther).alerts).toEqual([]);
  expect(driver.log(200, markerOnSelf).alerts).toEqual([]);
  expect(driver.tick(399).alerts).toEqual([]);
  expect(driver.tick(400).alerts).toMatchObject([{ messageKey: "global.tankCleave", dueMs: 400 }]);
  expect(driver.tick(500).alerts).toEqual([]);
  driver.log(5150, markerOnSelf);
  expect(driver.tick(5450).alerts).toMatchObject([
    { messageKey: "global.tankCleave", dueMs: 5450 },
  ]);
  driver.log(10200, markerOnOther);
  expect(driver.tick(10500).alerts).toMatchObject([
    { messageKey: "global.avoidTankCleave", dueMs: 10500 },
  ]);
});

it.each([
  [15, "shortParasite", "Short parasite on YOU", "짧은 기생 디버프 대상자"],
  [15.01, "longParasite", "Long parasite on YOU", "긴 기생 디버프 대상자"],
] as const)(
  "announces a %fs parasite, then warns six seconds before expiry",
  async (seconds, key, en, ko) => {
    const driver = enter();
    const onset = 100;
    const dueMs = onset + Math.round(seconds * 1000) - 6000;
    expect(
      driver.log(onset, combatInput.gain("CF2", boss, player, "00", seconds)).alerts,
    ).toMatchObject([{ messageKey: key, speechKey: key, dueMs: onset, severity: "info" }]);
    expect(driver.tick(dueMs - 1).alerts).toEqual([]);
    expect(driver.tick(dueMs).alerts).toMatchObject([
      { messageKey: "faceOutside", speechKey: "faceOutside", dueMs, severity: "alert" },
    ]);
    const i18n = await content.createI18n("en", registration.catalogs);
    expect(content.translate(i18n, key, { language: "en" })).toMatchObject({ text: en });
    expect(content.translate(i18n, key, { language: "ko" })).toMatchObject({ text: ko });
  },
);

it("preserves the source schedule and observes the later raidwide before repeating", () => {
  const document = timelineDocument.read(authored);
  const parsed = parseTimeline({ path: "p6n.txt", source });
  expect(parsed.diagnostics).toEqual([]);
  const [opening, rotation] = document.phases;
  if (opening === undefined || rotation === undefined) {
    throw new Error("Expected an opening and a rotation");
  }
  const rows = parsed.rows
    .filter((row) => row.kind === "event")
    .filter((row) => row.jump?.target !== 0);
  scheduleMatches(
    rows.filter(({ atMs }) => atMs < 360200),
    opening,
    0,
  );
  scheduleMatches(
    rows
      .filter(({ atMs }) => atMs >= 360200)
      .flatMap((row) =>
        row.atMs === 360200 || row.jump !== undefined ? [{ ...row, signal: undefined }] : [row],
      ),
    rotation,
    360200,
  );
  expect(rows.find(({ atMs }) => atMs === 543900)?.jump).toEqual({ kind: "jump", target: 360200 });
  expect(rotation.enter.map(authoredSignal)).toEqual([
    {
      kind: "Ability",
      fields: { id: ["784E"], source: ["Hegemone"] },
      atMs: 360200,
      beforeMs: 2500,
      afterMs: 2500,
    },
    {
      kind: "Ability",
      fields: { id: ["784E"], source: ["Hegemone"] },
      atMs: 183700,
      beforeMs: 50000,
      afterMs: 50000,
    },
  ]);
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });
  const repeat = advance(pull, 546000, "Ability", { id: "784E", source: "Hegemone" });
  const options = { horizonMs: 18000, maxRows: 10 };
  expect(timelineRuntime.project(repeat, options).rows).toContainEqual(
    expect.objectContaining({ eventId: "fight/rotation/transmission-3720", remainingMs: 11800 }),
  );
  expect(timelineRuntime.project(advance(pull, 546000), options).rows).toContainEqual(
    expect.objectContaining({ eventId: "fight/rotation/transmission-5557", remainingMs: 9700 }),
  );
});
