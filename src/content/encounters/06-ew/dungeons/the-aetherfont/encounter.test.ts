import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import sourceTimeline from "$project/tests/fixtures/cactbot/aetherfont.txt?raw";
import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

import timeline from "./timeline.kdl?raw";

const entry = registry.find(({ id }) => id === "ew-dungeon-the-aetherfont");
if (entry === undefined) {
  throw new Error("Missing The Aetherfont registration");
}
const registration = entry;
vi.setConfig({ testTimeout: 5000 });

const rotations = [
  {
    boss: "lyngbakr",
    arena: "10CD",
    actor: "Lyngbakr",
    anchor: "8237",
    origin: 100_000,
    first: 154_800,
    repeat: 264_500,
    end: 500_000,
    earlier: 131_800,
    nextId: "upsweep-1635",
    tailId: "upsweep-2732",
    delay: 8700,
  },
  {
    boss: "arkas",
    arena: "10CE",
    actor: "Arkas",
    anchor: "8254",
    origin: 500_000,
    first: 572_300,
    repeat: 665_000,
    end: 1_000_000,
    nextId: "lightning-rampage-1-5834",
    tailId: "lightning-rampage-1-6761",
    delay: 11100,
  },
  {
    boss: "octomammoth",
    arena: "10CF",
    actor: "Mammoth Tentacle",
    anchor: "8244",
    origin: 1_000_000,
    first: 1_208_300,
    repeat: 1_266_600,
    end: Infinity,
    earlier: 1_130_800,
    nextId: "saline-spit-12136",
    tailId: "saline-spit-12719",
    delay: 5300,
  },
];

const document = timelineDocument.read(timeline);
const fresh = timelineRuntime.create(document);
const upcoming = (frame: typeof fresh) =>
  timelineRuntime.project(frame, { horizonMs: 20_000, maxRows: 25 }).rows;
const seal = (param1: string) => ({ id: "7DC", param1 });

it.each(rotations)("preserves $boss's source rows and clock corrections", (scenario) => {
  const { boss, origin, first, repeat, end, anchor } = scenario;
  const parsed = parseTimeline({ path: "aetherfont.txt", source: sourceTimeline });
  expect(parsed.diagnostics).toEqual([]);
  const rows = parsed.rows.filter((row) => row.kind === "event");
  const opening = document.phases.find(({ id }) => id === `${boss}/opening`);
  const rotation = document.phases.find(({ id }) => id === `${boss}/rotation`);
  if (opening === undefined || rotation === undefined) {
    throw new Error("Missing rotation for " + boss);
  }
  scheduleMatches(
    rows.filter(({ atMs }) => atMs > origin && atMs < first),
    opening,
    origin,
  );
  const repeatRows = rows.filter(({ atMs }) => atMs >= first && atMs < end);
  for (const row of repeatRows) {
    if (
      ((row.atMs === first && boss !== "octomammoth") || row.atMs === repeat) &&
      row.signal?.fields.id?.includes(anchor) === true
    ) {
      row.signal = undefined;
    }
  }
  scheduleMatches(repeatRows, rotation, first);
});

it.each(rotations)("replays $boss's initial transition window", (scenario) => {
  const { boss, arena, actor, anchor, origin, first, earlier, nextId, delay } = scenario;
  const effect = { id: anchor, source: actor };
  const opening = advance(fresh, 0, "SystemLogMessage", seal(arena));
  const firstAt = first - origin;
  expect(advance(fresh, firstAt, "Ability", effect).running).toBe(false);
  for (const at of [(earlier ?? origin + 1000) - origin, firstAt - 2501]) {
    expect(advance(opening, at, "Ability", effect).phaseId).toBe(`${boss}/opening`);
  }
  const projectedNext = {
    eventId: `${boss}/rotation/${nextId}`,
    remainingMs: delay,
  };
  expect(upcoming(advance(opening, firstAt - 2500, "Ability", effect))).toContainEqual(
    expect.objectContaining(projectedNext),
  );
  expect(advance(opening, firstAt - 1).phaseId).toBe(`${boss}/opening`);
  const rotation = advance(opening, firstAt);
  expect(rotation.phaseId).toBe(`${boss}/rotation`);
  expect(upcoming(advance(rotation, firstAt + 2499, "Ability", effect))).toContainEqual(
    expect.objectContaining(projectedNext),
  );
  expect(upcoming(advance(rotation, firstAt + 2500, "Ability", effect))).toEqual(
    upcoming(advance(rotation, firstAt + 2500)),
  );
});

it.each(rotations)("replays $boss's repeating effect window", (scenario) => {
  const { boss, arena, actor, anchor, origin, first, repeat, nextId, tailId, delay } = scenario;
  const effect = { id: anchor, source: actor };
  const opening = advance(fresh, 0, "SystemLogMessage", seal(arena));
  const rotation = advance(opening, first - origin);
  const repeatAt = repeat - origin;
  for (const observedAt of [repeatAt - 30_000, repeatAt + 100, repeatAt + 29_999]) {
    expect(upcoming(advance(rotation, observedAt, "Ability", effect))).toContainEqual(
      expect.objectContaining({ eventId: `${boss}/rotation/${nextId}`, remainingMs: delay }),
    );
  }
  for (const observedAt of [repeatAt - 30_001, repeatAt + 30_000]) {
    const outside = advance(rotation, observedAt, "Ability", effect);
    expect(outside.scopes.map(({ id }) => id)).toEqual(rotation.scopes.map(({ id }) => id));
  }
  const projectedTail = {
    eventId: `${boss}/rotation/${tailId}`,
    remainingMs: delay - 100,
  };
  expect(upcoming(advance(rotation, repeatAt + 100))).toContainEqual(
    expect.objectContaining(projectedTail),
  );
  expect(
    upcoming(advance(rotation, repeatAt + 100, "Ability", { id: anchor, source: "Other" })),
  ).toContainEqual(expect.objectContaining(projectedTail));
});

it.each([206_300, 208_400])(
  "corrects Octomammoth's first rotation from Breathstroke at %ims",
  (atMs) => {
    const opening = advance(fresh, 0, "SystemLogMessage", seal("10CF"));
    const clock = advance(opening, atMs, "Ability", { id: "86F7", source: "Octomammoth" });
    expect(clock.phaseId).toBe("octomammoth/rotation");
    expect(upcoming(clock)).toContainEqual(
      expect.objectContaining({
        eventId: "octomammoth/rotation/saline-spit-12136",
        remainingMs: 5300,
      }),
    );
  },
);

it("realigns Octomammoth's first rotation when Clearout follows an early Breathstroke", () => {
  const opening = advance(fresh, 0, "SystemLogMessage", seal("10CF"));
  const breathstroke = advance(opening, 206_300, "Ability", {
    id: "86F7",
    source: "Octomammoth",
  });
  const clearout = advance(breathstroke, 207_100, "Ability", {
    id: "8244",
    source: "Mammoth Tentacle",
  });
  expect(upcoming(clearout)).toContainEqual(
    expect.objectContaining({
      eventId: "octomammoth/rotation/saline-spit-12136",
      remainingMs: 5300,
    }),
  );
});

const player = { id: "10000001", name: "Player" };
const ally = { id: "10000002", name: "Ally" };
const arkas = { id: "40000001", name: "Arkas" };
const lyngbakr = { id: "40000002", name: "Lyngbakr" };
const octomammoth = { id: "40000003", name: "Octomammoth" };

function start(logLanguage = "en") {
  const driver = encounterDriver(registration, "aetherfont", logLanguage);
  driver.next(combatInput.zone(1, 0, "466"));
  driver.next({ kind: "playerSnapshot", elapsedMs: 1, playerId: player.id, job: jobIds.WHM });
  driver.log(10, "260 104:0:0:0:0");
  driver.log(20, "260 104:0:1:0:1");
  return driver;
}

it("keeps independent warnings when repeating openers arrive without a seal", () => {
  const run = start();
  expect(run.log(5000, combatInput.cast("823A", lyngbakr)).alerts).toMatchObject([
    { messageKey: "global.aoe" },
  ]);
  run.log(10000, combatInput.action("823A", lyngbakr));
  expect(run.log(15000, combatInput.cast("824C", octomammoth)).alerts).toMatchObject([
    { messageKey: "global.aoe" },
  ]);
  run.log(20000, combatInput.action("824C", octomammoth));
  run.log(25000, combatInput.action("8254", arkas));
  expect(run.upcoming()).toEqual([]);
});

it.each([
  { line: combatInput.cast("872D", arkas), eventId: "battle-cry-5100", delay: 5000 },
  { line: combatInput.action("872D", arkas), eventId: "lightning-leap-5213", delay: 11_300 },
  {
    line: combatInput.action("872D", arkas, { targetIndex: 0, targetCount: 4 }),
    eventId: "lightning-leap-5213",
    delay: 11_300,
  },
])("recovers the source clock on Arkas's unique opening Battle Cry", ({ line, eventId, delay }) => {
  const run = start();
  expect(run.log(5000, line).structured?.frame.phaseId).toBe("arkas/opening");
  expect(run.upcoming()).toContainEqual(
    expect.objectContaining({
      id: `arkas/opening/${eventId}`,
      remainingMs: delay,
    }),
  );
  expect(run.failures).toEqual([]);
});

it("recovers Arkas's initial clock when only a later effect row survives", () => {
  const run = start();
  const laterTarget = combatInput.action("872D", arkas, { targetIndex: 1, targetCount: 4 });
  expect(run.log(5000, laterTarget).structured?.frame.phaseId).toBe("arkas/opening");
  expect(run.upcoming()).toContainEqual(
    expect.objectContaining({ id: "arkas/opening/lightning-leap-5213", remainingMs: 11300 }),
  );
});

it("can move from a stale Lyngbakr clock on the unique Battle Cry", () => {
  const run = start();
  run.log(100, "SystemLogMessage 29:80000001:7DC:0:10CD:F");
  run.tick(300000);
  const result = run.log(301000, combatInput.action("872D", arkas));
  expect(result.structured?.frame.phaseId).toBe("arkas/opening");
  expect(run.upcoming()).toContainEqual(
    expect.objectContaining({ id: "arkas/opening/lightning-leap-5213", remainingMs: 11300 }),
  );
});

it.each([20_000, 90_000])("anchors a new seal at %i without the preceding wipe or exit", (atMs) => {
  const run = start();
  const arenaSeal = "SystemLogMessage 29:80000001:7DC:0:10CD:F";
  run.log(100, arenaSeal);
  expect(run.log(atMs, arenaSeal).structured?.frame.phaseId).toBe("lyngbakr/opening");
  expect(run.upcoming()).toContainEqual(
    expect.objectContaining({ id: "lyngbakr/opening/upsweep-1113", remainingMs: 11_300 }),
  );
  run.log(atMs + 100, "260 104:0:0:0:0");
  expect(run.upcoming()).toEqual([]);
});

it.each([true, false])("warns once for Electrify with first target present=%s", (firstPresent) => {
  const run = start();
  if (firstPresent) {
    run.log(1000, combatInput.action("8256", arkas));
  }
  const laterTarget = combatInput.action("8256", arkas, { targetIndex: 2, targetCount: 4 });
  run.log(1001, laterTarget);
  run.log(1002, laterTarget);
  expect(run.alerts).toMatchObject([
    { messageKey: "global.getOut", severity: "alert", dueMs: firstPresent ? 1000 : 1001 },
  ]);
  expect(run.log(18000, laterTarget).alerts).toMatchObject([{ messageKey: "global.getOut" }]);
});

it("matches localized Arkas and distinguishes the source's cast and target variants", () => {
  const run = start("ko");
  const localizedArkas = { ...arkas, name: "아르카스" };
  expect(run.log(1000, combatInput.cast("8254", localizedArkas)).alerts).toMatchObject([
    { messageKey: "aoeGetMiddle", severity: "alert" },
  ]);
  expect(run.log(2000, combatInput.cast("823D", lyngbakr)).alerts).toMatchObject([
    { messageKey: "global.spread", durationMs: 8000 },
  ]);
  expect(run.log(3000, combatInput.cast("8684", octomammoth, ally)).alerts).toEqual([]);
  expect(run.log(4000, combatInput.cast("8684", octomammoth, player)).alerts).toMatchObject([
    { messageKey: "global.spread" },
  ]);
  expect(run.failures).toEqual([]);
});

it("renders the source's frequency sizes in both languages", async () => {
  const locale = await content.createI18n("en", registration.catalogs);
  expect(
    content.translateTimeline(locale, "Explosive Frequency (big)", { language: "en" }),
  ).toMatchObject({
    text: "Explosive Frequency (big)",
  });
  expect(
    content.translateTimeline(locale, "Explosive Frequency (big)", { language: "ko" }),
  ).toMatchObject({
    text: "공진 대작렬 (큰)",
  });
  expect(
    content.translateTimeline(locale, "Resonant Frequency (small)", { language: "ko" }),
  ).toMatchObject({
    text: "공진 작렬 (작은)",
  });
});
