import { type TimelineEvent, parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import upstream from "$project/tests/fixtures/cactbot/lapis_manalis.txt?raw";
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

const entry = registry.find(({ id }) => id === "ew-dungeon-lapis-manalis");
if (entry === undefined) {
  throw new Error("Missing Lapis Manalis registration");
}
const registration = entry;
vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(timeline);
const fresh = timelineRuntime.create(document);
const upcoming = (frame: typeof fresh) =>
  timelineRuntime.project(frame, { horizonMs: 20_000, maxRows: 25 }).rows;

const schedules = [
  { step: "albion/opening", start: 0, end: 90_200 },
  { step: "albion/rotation", start: 90_200, end: 1_000_000, omit: [90_200, 175_800] },
  { step: "galatea-magna/opening", start: 1_000_000, end: 1_174_300 },
  {
    step: "galatea-magna/rotation",
    start: 1_174_300,
    end: 2_000_000,
    omit: [1_174_300, 1_256_000],
  },
  { step: "cagnazzo/opening", start: 2_000_000, end: 2_500_000 },
  { step: "cagnazzo/surge", start: 2_500_000, end: 2_574_300 },
  { step: "cagnazzo/rotation", start: 2_574_300, end: Infinity, omit: [2_574_300, 2_686_600] },
];

it.each(schedules)(
  "preserves the source schedule for $step",
  ({ end, start: origin, step, omit }) => {
    const parsed = parseTimeline({ path: "lapis_manalis.txt", source: upstream });
    expect(parsed.diagnostics).toEqual([]);
    const rows = parsed.rows.filter(
      (row): row is TimelineEvent =>
        row.kind === "event" &&
        row.atMs >= origin &&
        row.atMs < end &&
        row.signal?.kind !== "SystemLogMessage" &&
        row.signal?.kind !== "GameLog",
    );
    const phase = document.phases.find(({ id }) => id === step);
    if (phase === undefined) {
      throw new Error("Missing Lapis Manalis step " + step);
    }
    for (const row of rows) {
      if (omit?.includes(row.atMs) === true) {
        row.signal = undefined;
      }
    }
    scheduleMatches(rows, phase, origin);
  },
);

const rotations = [
  {
    boss: "albion",
    arena: "10B2",
    actor: "Albion",
    ability: "7A84",
    first: 90200,
    repeat: 175800,
    nextId: "call-of-the-mountain-1033",
    tailId: "call-of-the-mountain-1889",
    delay: 13100,
  },
  {
    boss: "galatea-magna",
    arena: "10B3",
    actor: "Galatea Magna",
    ability: "7A9A",
    earlier: 103100,
    first: 174300,
    repeat: 256000,
    nextId: "soul-nebula-11823",
    tailId: "soul-nebula-12640",
    delay: 8000,
  },
  {
    boss: "cagnazzo",
    arena: "10B4",
    actor: "Cagnazzo",
    ability: "7FB4",
    earlier: 60900,
    first: 274300,
    repeat: 386600,
    nextId: "hydraulic-ram-25762",
    tailId: "hydraulic-ram-26885",
    delay: 1900,
  },
];

function rotationPredecessor(opening: typeof fresh, boss: string) {
  return boss === "cagnazzo"
    ? advance(opening, 213000, "Ability", { id: "79A1", source: "Cagnazzo" })
    : opening;
}

it.each(rotations)("replays $boss's guarded opening transition", (item) => {
  const { boss, arena, actor, ability, first, earlier, nextId, delay } = item;
  const opening = advance(fresh, 0, "SystemLogMessage", { id: "7DC", param1: arena });
  const fields = { id: ability, source: actor };
  expect(advance(fresh, first, "Ability", fields).running).toBe(false);
  expect(advance(opening, earlier ?? 1000, "Ability", fields).phaseId).toBe(`${boss}/opening`);

  const predecessor = rotationPredecessor(opening, boss);
  expect(advance(predecessor, first - 2501, "Ability", fields).phaseId).toBe(predecessor.phaseId);
  expect(advance(predecessor, first - 1).phaseId).toBe(predecessor.phaseId);
  const projected = { eventId: `${boss}/rotation/${nextId}`, remainingMs: delay };
  expect(upcoming(advance(predecessor, first - 2500, "Ability", fields))).toContainEqual(
    expect.objectContaining(projected),
  );
  const rotation = advance(predecessor, first);
  expect(rotation.phaseId).toBe(`${boss}/rotation`);
  expect(upcoming(advance(rotation, first + 2499, "Ability", fields))).toContainEqual(
    expect.objectContaining(projected),
  );
  expect(upcoming(advance(rotation, first + 2500, "Ability", fields))).toEqual(
    upcoming(advance(rotation, first + 2500)),
  );
});

it.each(rotations)("replays $boss's repeat under observed or omitted effects", (item) => {
  const { boss, arena, actor, ability, first, repeat, nextId, tailId, delay } = item;
  const opening = advance(fresh, 0, "SystemLogMessage", { id: "7DC", param1: arena });
  const rotation = advance(rotationPredecessor(opening, boss), first);
  const fields = { id: ability, source: actor };
  for (const at of [repeat - 30000, repeat, repeat + 29999]) {
    expect(upcoming(advance(rotation, at, "Ability", fields))).toContainEqual(
      expect.objectContaining({ eventId: `${boss}/rotation/${nextId}`, remainingMs: delay }),
    );
  }
  for (const at of [repeat - 30001, repeat + 30000]) {
    expect(advance(rotation, at, "Ability", fields).scopes.map(({ id }) => id)).toEqual(
      rotation.scopes.map(({ id }) => id),
    );
  }
  const tail = { eventId: `${boss}/rotation/${tailId}`, remainingMs: delay - 100 };
  expect(upcoming(advance(rotation, repeat + 100))).toContainEqual(expect.objectContaining(tail));
  expect(
    upcoming(advance(rotation, repeat + 100, "Ability", { id: ability, source: "Other" })),
  ).toContainEqual(expect.objectContaining(tail));
});

it.each(rotations)("reanchors $boss on a new seal from either prior step", (item) => {
  const { boss, arena, first, repeat } = item;
  const arenaSeal = { id: "7DC", param1: arena };
  const opening = advance(fresh, 0, "SystemLogMessage", arenaSeal);
  const rotation = advance(rotationPredecessor(opening, boss), first);
  for (const frame of [opening, rotation]) {
    const retryAt = frame === opening ? 10000 : repeat + 2000;
    const retry = advance(frame, retryAt, "SystemLogMessage", arenaSeal);
    expect(retry.phaseId).toBe(`${boss}/opening`);
    expect(retry.scopes.map(({ id }) => id)).not.toEqual(frame.scopes.map(({ id }) => id));
  }
});

const player = { id: "10000001", name: "Player" };
const ally = { id: "10000002", name: "Ally" };
const albion = { id: "40000001", name: "Albion" };
const galatea = { id: "40000002", name: "Galatea Magna" };
const cagnazzo = { id: "40000003", name: "Cagnazzo" };
const environment = { id: "E0000000", name: "" };
const cagnazzoSeal = "SystemLogMessage 29:80000001:7DC:0:10B4:F";
const galateaSeal = "SystemLogMessage 29:80000001:7DC:0:10B3:F";

function start(logLanguage = "en", job: number = jobIds.WHM) {
  const run = encounterDriver(registration, "lapis", logLanguage);
  run.next(combatInput.zone(1, 0, "449"));
  run.next({ kind: "playerSnapshot", elapsedMs: 1, playerId: player.id, job });
  run.log(10, "260 104:0:0:0:0");
  run.log(20, "260 104:0:1:0:1");
  return run;
}

it.each([
  ["en", "ChatLog 00:0044:Cagnazzo:No more games!"],
  ["ko", "ChatLog 00:0044:카냐초:내 진짜 실력을…… 받아라!!"],
])(
  "anchors the %s Tsunami lead to observed dialogue after a variable add phase",
  (locale, line) => {
    const run = start(locale);
    run.log(100, cagnazzoSeal);
    run.tick(150000);
    expect(run.upcoming()).toEqual([]);
    expect(run.log(211000, line).structured?.frame.phaseId).toBe("cagnazzo/surge");
    expect(run.upcoming()).toContainEqual(
      expect.objectContaining({ id: "cagnazzo/surge/tsunami-25130", remainingMs: 13000 }),
    );
    expect(run.tick(218999).alerts).toEqual([]);
    expect(run.tick(219000).alerts).toMatchObject([
      { messageKey: "global.bigAoe", speechKey: "global.bigAoe", severity: "info", dueMs: 219000 },
    ]);
    expect(run.failures).toEqual([]);
  },
);

it("retains the add-phase boundary when the phase signals are absent", () => {
  const run = start();
  run.log(100, cagnazzoSeal);
  run.log(102600, combatInput.action("799C", cagnazzo));
  run.log(180000, "ChatLog 00:0839:Cagnazzo:No more games!");
  run.log(200000, "ChatLog 00:0044:Cagnazzo:No more games?");
  expect(run.log(460000, combatInput.cast("7986", cagnazzo)).alerts).toMatchObject([
    { messageKey: "global.aoe" },
  ]);
  run.log(470000, combatInput.action("7FB4", cagnazzo));
  expect(run.session.structured?.frame.phaseId).toBe("cagnazzo/opening");
  expect(run.upcoming()).toEqual([]);
  expect(run.alerts.map(({ messageKey }) => messageKey)).toEqual(["global.aoe"]);
});

it.each(["no seal", "cagnazzo seal", "stale galatea"])(
  "resumes from the later Tsunami target row with %s and no dialogue",
  (setup) => {
    const run = start();
    if (setup === "cagnazzo seal") {
      run.log(100, cagnazzoSeal);
    }
    if (setup === "stale galatea") {
      run.log(100, galateaSeal);
    }
    const effect = combatInput.action("79A1", cagnazzo, {
      actionSequence: "1234",
      targetIndex: 1,
      targetCount: 4,
    });
    const result = run.log(200000, effect);
    expect(result.structured?.frame.phaseId).toBe("cagnazzo/surge");
    expect(result.alerts).toEqual([]);
    expect(run.upcoming()).toContainEqual(
      expect.objectContaining({ id: "cagnazzo/surge/targetable-25169", remainingMs: 3900 }),
    );
    run.log(
      201000,
      combatInput.action("79A1", cagnazzo, {
        actionSequence: "1234",
        targetIndex: 2,
        targetCount: 4,
      }),
    );
    expect(run.upcoming()).toContainEqual(
      expect.objectContaining({ id: "cagnazzo/surge/targetable-25169", remainingMs: 2900 }),
    );
    expect(run.failures).toEqual([]);
  },
);

it.each([true, false])("warns once for Tenebrism with first target present=%s", (firstPresent) => {
  const run = start();
  if (firstPresent) {
    run.log(1000, combatInput.action("7A96", galatea));
  }
  const row = combatInput.action("7A96", galatea, { targetIndex: 2, targetCount: 4 });
  run.log(1001, row);
  run.log(1002, row);
  expect(run.alerts).toMatchObject([
    { messageKey: "getTowers", severity: "alert", dueMs: firstPresent ? 1000 : 1001 },
  ]);
  expect(run.log(77800, row).alerts).toMatchObject([{ messageKey: "getTowers" }]);
});

it("only announces the observed stampede lane and preserves cast direction and target", () => {
  const run = start();
  expect(run.log(1000, "257 101:800375A9:00020001:20:F3:0000").alerts).toEqual([]);
  expect(run.log(1200, "257 101:800375A9:00020001:22:F3:0000").alerts).toMatchObject([
    {
      messageKey: "stampede",
      severity: "info",
      durationMs: 8000,
      values: { side: "west", row: "middleNorth" },
    },
  ]);
  expect(run.log(1300, "257 101:800375A9:00020001:27:F3:0000").alerts).toMatchObject([
    { messageKey: "stampede", values: { side: "east", row: "middleSouth" } },
  ]);
  expect(run.log(2000, combatInput.cast("802D", albion)).alerts).toMatchObject([
    { messageKey: "global.goLeft" },
  ]);
  expect(run.log(3000, combatInput.cast("802E", albion)).alerts).toMatchObject([
    { messageKey: "global.goRight" },
  ]);
  expect(run.log(4000, combatInput.cast("7A83", albion, ally)).alerts).toEqual([]);
  expect(run.log(5000, combatInput.cast("7A83", albion, player)).alerts).toMatchObject([
    { messageKey: "global.spread" },
  ]);
});

it("renders directional alternatives and stampede lanes in both languages", async () => {
  const locale = await content.createI18n("en", registration.catalogs);
  expect(
    content.translateTimeline(locale, "Left Slam/Right Slam", { language: "en" }),
  ).toMatchObject({
    text: "Left/Right Slam",
  });
  expect(
    content.translateTimeline(locale, "Waxing Cycle/Waning Cycle", { language: "ko" }),
  ).toMatchObject({
    text: "연속 회전베기/회전 연속베기",
  });
  const values = { side: "west", row: "middleNorth" };
  expect(content.translate(locale, "stampede", { values, language: "en" })).toMatchObject({
    text: "Stampede from West (Middle-North Row)",
  });
  expect(content.translate(locale, "stampede", { values, language: "ko" })).toMatchObject({
    text: "서쪽에서 돌진 (중앙-북쪽 줄)",
  });
});

it("keeps cleanse capability and receipt-relative gaze and tide timings", () => {
  const run = start();
  expect(run.log(1000, combatInput.gain("D24", galatea, ally)).alerts).toMatchObject([
    { messageKey: "global.esunaPlayer", severity: "alert", values: { player: "Ally" } },
  ]);
  const tank = start("en", jobIds.PLD);
  expect(tank.log(1000, combatInput.gain("D24", galatea, ally)).alerts).toEqual([]);
  run.log(2000, combatInput.gain("DB7", galatea, ally, "00", 15));
  run.log(2001, combatInput.gain("DB7", galatea, player, "00", 15));
  run.log(3000, combatInput.gain("D01", environment, ally, "00", 15));
  run.log(3001, combatInput.gain("D01", environment, player, "00", 15));
  run.log(3002, combatInput.gain("D00", environment, ally, "00", 15));
  expect(run.tick(13000).alerts).toEqual([]);
  expect(run.tick(13001).alerts).toMatchObject([{ messageKey: "global.spread", dueMs: 13001 }]);
  expect(run.tick(13002).alerts).toMatchObject([
    { messageKey: "global.stackOnPlayer", dueMs: 13002, values: { player: "Ally" } },
  ]);
  expect(run.tick(13999).alerts).toEqual([]);
  expect(run.tick(14000).alerts).toMatchObject([{ messageKey: "global.lookAway", dueMs: 14000 }]);
  expect(run.tick(14001).alerts).toEqual([]);
});

it("warns five seconds before the knockback cast completes", () => {
  const run = start();
  const cast = combatInput.cast("7992", cagnazzo).replace(":1.50:", ":8.00:");
  expect(run.log(1000, cast).alerts).toEqual([]);
  expect(run.tick(3999).alerts).toEqual([]);
  expect(run.tick(4000).alerts).toMatchObject([{ messageKey: "global.knockback", dueMs: 4000 }]);
  expect(run.log(5000, combatInput.cast("7993", cagnazzo)).alerts).toEqual([]);
});

it.each([
  ["combat exit", "260 104:0:0:0:0"],
  ["wipe", "SystemLogMessage 29:80000001:7DE:0:10B3:F"],
  ["fresh seal after missed wipe and exit", galateaSeal],
])("cancels pending gaze and tide advice on %s", (_name, line) => {
  const run = start();
  run.log(100, galateaSeal);
  run.log(2000, combatInput.gain("DB7", galatea, ally, "00", 15));
  run.log(2001, combatInput.gain("D01", environment, player, "00", 15));
  run.log(9000, line);
  expect(run.tick(16000).alerts).toEqual([]);
  expect(run.failures).toEqual([]);
});
