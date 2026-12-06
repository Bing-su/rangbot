import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p5n.txt?raw";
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

const boss = { id: "40000001", name: "Proto-Carbuncle" };
const registration = encounter(loadEncounterAssets("./encounters/06-ew/raids/p5n"));

function enter() {
  const driver = encounterDriver(registration, "p5n");
  driver.next({ kind: "zoneSnapshot", zoneId: "439", elapsedMs: 0 });
  return driver;
}

function ray(id: string, x: string, y: string) {
  const castTime = id === "76EA" ? "9.700" : "3.700";
  return `20|2026-11-27T00:00:00.0000000+00:00|40000002|Proto-Carbuncle|${id}|Topaz Ray|E0000000||${castTime}|${x}|${y}|0|0|0123456789abcdef`;
}

it.each([false, true])(
  "combines both Topaz ray observations in either order (%s)",
  async (reverse) => {
    const driver = enter();
    const casts = [ray("76E7", "100", "107.5"), ray("76EA", "92.5", "100")];
    if (reverse) {
      casts.reverse();
    }
    for (const [index, cast] of casts.entries()) {
      driver.log(100 + index * 100, cast);
    }
    const values = { start: "NW", end: "SW" };
    expect(driver.alerts).toMatchObject([
      {
        messageKey: "topazCluster",
        speechKey: "topazCluster",
        dueMs: 200,
        durationMs: 7000,
        values,
      },
    ]);
    const i18n = await content.createI18n("en", registration.catalogs);
    expect(content.translate(i18n, "topazCluster", { language: "en", values })).toMatchObject({
      text: "start at NW -> move to SW",
    });
    expect(content.translate(i18n, "topazCluster", { language: "ko", values })).toMatchObject({
      text: "북서쪽에서 시작 -> 남서쪽으로 이동",
    });
    driver.log(300, combatInput.action("76E6", boss));
    expect(driver.log(400, ray("76E7", "100", "92.5")).alerts).toEqual([]);
    expect(driver.log(500, ray("76EA", "", "100")).alerts).toEqual([]);
    expect(driver.log(600, ray("76EA", "107.5", "100")).alerts).toMatchObject([
      { messageKey: "topazCluster", values: { start: "SE", end: "NE" } },
    ]);
  },
);

it.each([false, true])(
  "keeps each Topaz Cluster independent (first ray missing: %s)",
  (missingRay) => {
    const driver = enter();
    if (!missingRay) {
      driver.log(336500, ray("76E7", "100", "107.5"));
    }
    driver.log(336510, ray("76EA", "92.5", "100"));
    // The first Cluster effect at 340.2s is missing. The second Cluster lands at 488.7s.
    expect(driver.log(485000, ray("76E7", "100", "92.5")).alerts).toEqual([]);
    expect(driver.log(485010, ray("76EA", "107.5", "100")).alerts).toMatchObject([
      { messageKey: "topazCluster", values: { start: "SE", end: "NE" } },
    ]);
  },
);

it("keeps stone evidence through reflected Searing Ray and expires it after nine seconds", () => {
  const driver = enter();
  const stone = combatInput.cast("76DF", boss);
  const resolve = combatInput.action("76DE", boss);
  driver.log(100, stone);
  expect(driver.log(200, resolve).alerts).toEqual([]);
  driver.tick(9200);
  driver.log(10000, combatInput.cast("78EB", boss));
  driver.log(10100, stone);
  driver.log(10200, stone);
  expect(driver.log(10300, resolve).alerts).toEqual([]);
  expect(driver.log(19299, combatInput.cast("76D8", boss)).alerts).toMatchObject([
    { messageKey: "goFrontAvoid" },
  ]);
  driver.tick(19300);
  expect(driver.log(19400, combatInput.cast("76D8", boss)).alerts).toMatchObject([
    { messageKey: "global.goFront" },
  ]);
});

it("preserves the opening and confirmed Topaz Cluster repeat from the source", () => {
  const document = timelineDocument.read(authored);
  const parsed = parseTimeline({ path: "p5n.txt", source });
  expect(parsed.diagnostics).toEqual([]);
  const [opening, rotation] = document.phases;
  if (opening === undefined || rotation === undefined) {
    throw new Error("Expected an opening and a rotation");
  }
  const rows = parsed.rows
    .filter((row) => row.kind === "event")
    .filter((row) => row.jump?.target !== 0);
  scheduleMatches(
    rows.filter(({ atMs }) => atMs < 340200),
    opening,
    0,
  );
  scheduleMatches(
    rows
      .filter(({ atMs }) => atMs >= 340200)
      .flatMap((row) =>
        row.atMs === 340200 || row.jump !== undefined ? [{ ...row, signal: undefined }] : [row],
      ),
    rotation,
    340200,
  );
  expect(rows.find(({ atMs }) => atMs === 488700)?.jump).toEqual({ kind: "jump", target: 340200 });
  expect(rotation.enter.map(authoredSignal)).toEqual([
    {
      kind: "Ability",
      fields: { id: ["76E6"], source: ["Proto-Carbuncle"] },
      atMs: 340200,
      beforeMs: 5000,
      afterMs: 5000,
    },
    {
      kind: "Ability",
      fields: { id: ["76E6"], source: ["Proto-Carbuncle"] },
      atMs: 148500,
      beforeMs: 5000,
      afterMs: 5000,
    },
  ]);
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });
  const repeat = advance(pull, 490000, "Ability", { id: "76E6", source: "Proto-Carbuncle" });
  expect(timelineRuntime.project(repeat, { horizonMs: 30000, maxRows: 10 }).rows).toContainEqual(
    expect.objectContaining({ eventId: "fight/rotation/searing-ray-3681", remainingMs: 27900 }),
  );
  expect(
    timelineRuntime.project(advance(pull, 490000), { horizonMs: 30000, maxRows: 10 }).rows,
  ).toEqual([]);
});
