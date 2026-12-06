import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import original from "$project/tests/fixtures/cactbot/alzadaals_legacy.txt?raw";
import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { content } from "$src/engine/content";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";
import timeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const registration = encounter(loadEncounterAssets("./encounters/06-ew/dungeons/alzadaals-legacy"));

const document = timelineDocument.read(timeline);
const parsed = parseTimeline({ path: "alzadaals_legacy.txt", source: original });
const rows = parsed.rows.filter((row) => row.kind === "event");
const fresh = timelineRuntime.create(document);
const project = (frame: typeof fresh) =>
  timelineRuntime.project(frame, { horizonMs: 30000, maxRows: 30 }).rows;

const rotations = [
  {
    boss: "ambujam",
    arena: "103E",
    source: "Ambujam",
    abilityId: "6F59",
    origin: 0,
    start: 47600,
    repeat: 113800,
    end: 1000000,
    window: 30000,
    nextId: "corrosive-venom-toxin-shower-602",
    tailId: "corrosive-venom-toxin-shower-1264",
    delayMs: 12600,
  },
  {
    boss: "chariot",
    arena: "103F",
    source: "Armored Chariot",
    abilityId: "6F25",
    origin: 1000000,
    start: 1135000,
    repeat: 1246500,
    end: 2000000,
    window: 10000,
    nextId: "diffusion-ray-11451",
    tailId: "diffusion-ray-12566",
    delayMs: 10100,
  },
  {
    boss: "kapikulu",
    arena: "1040",
    source: "Kapikulu",
    abilityId: "6F72",
    origin: 2000000,
    start: 2151100,
    repeat: 2199400,
    end: Infinity,
    window: 2500,
    nextId: "billowing-bolts-21582",
    tailId: "billowing-bolts-22065",
    delayMs: 7100,
  },
];

function sourceSchedule(origin: number, start: number, end: number, enters: number[] = []) {
  const body = structuredClone(rows.filter(({ atMs }) => start <= atMs && atMs < end));
  for (const row of body) {
    if (enters.includes(row.atMs)) {
      row.signal = undefined;
    }
    if (row.beforeMs > 2500) {
      row.beforeMs = Math.min(row.beforeMs, row.atMs - origin);
    }
  }
  return body;
}

it.each(rotations)("preserves the source schedule for $boss", (scenario) => {
  expect(parsed.diagnostics).toEqual([]);
  const { boss, origin, start, repeat, end } = scenario;
  const opening = document.phases.find(({ id }) => id === `${boss}/opening`);
  const rotation = document.phases.find(({ id }) => id === `${boss}/rotation`);
  if (opening === undefined || rotation === undefined) {
    throw new Error("Missing schedule for " + boss);
  }
  scheduleMatches(sourceSchedule(origin, origin + 1, start), opening, origin);
  scheduleMatches(sourceSchedule(start, start, end, [start, repeat]), rotation, start);
});

it.each(rotations)("checks $boss repeat boundaries and omitted observations", (scenario) => {
  const { boss, arena, source, abilityId, origin, start, repeat, nextId, tailId, delayMs, window } =
    scenario;
  const firstAtMs = start - origin;
  const seal = { id: "7DC", param1: arena };
  const effect = { id: abilityId, source };
  const opening = advance(fresh, 0, "SystemLogMessage", seal);
  expect(advance(opening, firstAtMs - 1).phaseId).toBe(`${boss}/opening`);
  expect(advance(opening, firstAtMs).phaseId).toBe(`${boss}/rotation`);
  const observed = advance(opening, firstAtMs - 200, "Ability", effect);
  const repeatAtMs = repeat - origin - 200;
  const expected = {
    eventId: `${boss}/rotation/${nextId}`,
    remainingMs: delayMs,
  };
  for (const atMs of [repeatAtMs - window, repeatAtMs + window - 1]) {
    expect(project(advance(observed, atMs, "Ability", effect))).toContainEqual(
      expect.objectContaining(expected),
    );
  }
  for (const atMs of [repeatAtMs - window - 1, repeatAtMs + window]) {
    expect(project(advance(observed, atMs, "Ability", effect))).not.toContainEqual(
      expect.objectContaining(expected),
    );
  }
  const missing = advance(observed, repeatAtMs, "Ability", { ...effect, source: "Other actor" });
  expect(project(missing)).toContainEqual(
    expect.objectContaining({ eventId: `${boss}/rotation/${tailId}`, remainingMs: delayMs }),
  );
  const retry = advance(opening, firstAtMs - 1, "SystemLogMessage", seal);
  expect(advance(retry, firstAtMs).phaseId).toBe(`${boss}/opening`);
  const lateRetry = advance(observed, repeatAtMs, "SystemLogMessage", seal);
  expect(lateRetry.phaseId).toBe(`${boss}/opening`);
});

it("uses the correct Chariot block for both switch IDs and keeps earlier 6F24 as a sync", () => {
  expect(rows.find(({ atMs }) => atMs === 1246500)?.jump).toEqual({
    kind: "jump",
    target: 2135000,
  });
  const opening = advance(fresh, 0, "SystemLogMessage", { id: "7DC", param1: "103F" });
  const effect = { id: "6F24", source: "Armored Chariot" };
  const active = advance(opening, 135000, "Ability", effect);
  const earlier = advance(active, 220100, "Ability", effect);
  expect(project(earlier)).toContainEqual(
    expect.objectContaining({
      eventId: "chariot/rotation/articulated-bits-12293",
      remainingMs: 9200,
    }),
  );
  const repeated = advance(earlier, 246500, "Ability", effect);
  expect(project(repeated)).toContainEqual(
    expect.objectContaining({ eventId: "chariot/rotation/rail-cannon-11552", remainingMs: 20200 }),
  );
});

it("recovers only from the distinct first Tentacle Dig when the seal is missing", () => {
  const source = "Ambujam";
  expect(advance(fresh, 47600, "Ability", { id: "6F59", source }).running).toBe(false);
  const recovered = advance(fresh, 20800, "Ability", { id: "6F55", source });
  expect(recovered.phaseId).toBe("ambujam/opening");
  expect(project(recovered)).toContainEqual(
    expect.objectContaining({ eventId: "ambujam/opening/toxin-shower-334", remainingMs: 12600 }),
  );
});

const ambujam = { id: "40000001", name: "Ambujam" };
const chariot = { id: "40000002", name: "Armored Chariot" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other Player" };
const arenaSeal = "SystemLogMessage 29:80000001:7DC:0:103E:F";
const arenaWipe = "SystemLogMessage 29:80000001:7DE:0:103E:F";
const combatExit = "260 104:1:0:1:0";
const map = (location: string, flags: string) => `257 101:800375A9:${flags}:${location}:00:0000`;

function startDriver(logLanguage = "en") {
  const driver = encounterDriver(registration, "alzadaal", logLanguage);
  driver.next(combatInput.zone(1, 0, "41A"));
  driver.next({ kind: "playerSnapshot", elapsedMs: 1, playerId: player.id, job: jobIds.WHM });
  driver.log(10, "260 104:0:0:0:0");
  driver.log(20, "260 104:0:1:0:1");
  return driver;
}

it("reads MapEffect at the Dig deadline and handles interleaved effect rows once", () => {
  const driver = startDriver("ko");
  const source = { ...ambujam, name: "암부잠" };
  driver.log(30, arenaSeal);
  driver.log(20830, combatInput.action("6F55", source, { actionSequence: "71" }));
  driver.log(21830, map("11", "00080004"));
  expect(driver.tick(23129).alerts).toEqual([]);
  const single = driver.tick(23130).alerts;
  expect(single).toMatchObject([
    { messageKey: "safeDirection", severity: "info", values: { direction: "SE" } },
  ]);

  driver.log(47300, map("10", "00800004"));
  driver.log(47500, map("11", "02000004"));
  driver.log(
    47630,
    combatInput.action("6F59", source, { actionSequence: "ABCD", targetIndex: 1, targetCount: 4 }),
  );
  driver.log(
    47640,
    combatInput.action("6F59", source, {
      actionSequence: "0000abcd",
      targetIndex: 2,
      targetCount: 4,
    }),
  );
  driver.log(
    47650,
    combatInput.action("6F55", source, { actionSequence: "71", targetIndex: 1, targetCount: 4 }),
  );
  const double = driver.tick(49930).alerts;
  expect(double).toMatchObject([
    {
      messageKey: "safeWedge",
      severity: "info",
      speechKey: "safeWedge",
      values: { direction: "E", otherDirection: "SE" },
    },
  ]);
  expect(driver.tick(49940).alerts).toEqual([]);
  expect(driver.tick(49950).alerts).toEqual([]);
  expect(driver.failures).toEqual([]);
});

it.each([
  ["safeDirection", { direction: "SE" }, "Go SE", "남동쪽으로"],
  ["safeWedge", { direction: "E", otherDirection: "SE" }, "Go E / SE", "동/남동쪽으로"],
] as const)("renders the %s callout in both languages", async (messageKey, values, en, ko) => {
  const locale = await content.createI18n("en", registration.catalogs);
  expect(content.translate(locale, messageKey, { language: "en", values }).text).toBe(en);
  expect(content.translate(locale, messageKey, { language: "ko", values }).text).toBe(ko);
});

it.each(["10", "11"] as const)(
  "withholds a direction when the newer %s tentacle row is missing",
  (missing) => {
    const driver = startDriver();
    // The earlier Dig's cast and effect are both missing, leaving its recorded map effect unused.
    driver.log(21830, map("11", "02000004"));
    if (missing === "10") {
      driver.log(47500, map("11", "02000004"));
    } else {
      driver.log(47500, map("10", "00800004"));
    }
    driver.log(47630, combatInput.action("6F59", ambujam, { actionSequence: "72" }));
    expect(driver.tick(49930).alerts).toMatchObject([{ messageKey: "avoidTentacleExplosions" }]);
  },
);

it("does not treat cyan evidence as the single scarlet tentacle", () => {
  const driver = startDriver();
  driver.log(20600, map("10", "00080004"));
  driver.log(20830, combatInput.action("6F55", ambujam, { actionSequence: "71" }));
  expect(driver.tick(23130).alerts).toMatchObject([{ messageKey: "avoidTentacleExplosions" }]);
});

it.each([arenaSeal, arenaWipe, combatExit])("cancels an old pending Dig on %s", (reset) => {
  const driver = startDriver();
  driver.log(30, arenaSeal);
  driver.log(20830, combatInput.action("6F55", ambujam, { actionSequence: "71" }));
  driver.log(21700, map("11", "02000004"));
  driver.log(22000, reset);
  expect(driver.tick(23130).alerts).toEqual([]);
});

it("warns the Graviton Cannon target four seconds before impact", () => {
  const driver = startDriver();
  const cast = (target: typeof player) =>
    combatInput.cast("7373", chariot, target).replace(":1.50:", ":10.00:");
  driver.log(100, cast(player));
  driver.log(200, cast(other));
  expect(driver.tick(6099).alerts).toEqual([]);
  expect(driver.tick(6100).alerts).toMatchObject([{ messageKey: "global.spread" }]);
  expect(driver.tick(6200).alerts).toEqual([]);
});

it("targets stack and spread markers independently of the timeline", () => {
  const driver = startDriver();
  const marker = (id: string, target: typeof player) =>
    `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
  expect(driver.log(100, marker("00A1", other)).alerts).toMatchObject([
    { messageKey: "global.stackOnPlayer", values: { player: other.name } },
  ]);
  expect(driver.log(200, marker("0060", other)).alerts).toEqual([]);
  expect(driver.log(300, marker("0060", player)).alerts).toMatchObject([
    { messageKey: "global.spread" },
  ]);
});
