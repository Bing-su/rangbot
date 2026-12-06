import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import original from "$project/tests/fixtures/cactbot/the_fell_court_of_troia.txt?raw";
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

const registration = encounter(
  loadEncounterAssets("./encounters/06-ew/dungeons/the-fell-court-of-troia"),
);

const document = timelineDocument.read(timeline);
const parsed = parseTimeline({ path: "the_fell_court_of_troia.txt", source: original });
const rows = parsed.rows.filter((row) => row.kind === "event");
const fresh = timelineRuntime.create(document);
type Frame = typeof fresh;
const seal = (frame: Frame, atMs: number, arena: string) =>
  advance(frame, atMs, "SystemLogMessage", { id: "7DC", param1: arena });
const cast = (frame: Frame, atMs: number, id: string, source: string) =>
  advance(frame, atMs, "StartsUsing", { id, source });
const effect = (frame: Frame, atMs: number, id: string, source: string) =>
  advance(frame, atMs, "Ability", { id, source });
const upcoming = (frame: Frame) =>
  timelineRuntime.project(frame, { horizonMs: 30000, maxRows: 30 }).rows;

function nextEvent(frame: Frame, eventId: string, remainingMs: number) {
  expect(upcoming(frame)).toContainEqual(expect.objectContaining({ eventId, remainingMs }));
}

it.each([
  { step: "dreamers/dark-vision", origin: 1200000, end: 1400000, omit: [1200000] },
  { step: "dreamers/unite-mare", origin: 1600000, end: 1800000, omit: [1600000] },
  { step: "dreamers/nightmare", origin: 1800000, end: 2000000, omit: [1800000] },
  { step: "beatrice/opening", origin: 2000000, end: 2074000, omit: [2000000] },
  { step: "beatrice/rotation", origin: 2074000, end: 3000000, unsync: [2074000, 2164200] },
  { step: "scarmiglione/opening", origin: 3000000, end: 3098400, omit: [3000000] },
  { step: "scarmiglione/adds", origin: 3098400, end: 3206400, unsync: [3098400] },
  { step: "scarmiglione/rotation", origin: 3222700, end: Infinity, unsync: [3222700, 3318900] },
])("preserves the source schedule for $step", ({ step, origin, end, omit = [], unsync = [] }) => {
  expect(parsed.diagnostics).toEqual([]);
  const actual = document.phases.find(({ id }) => id === step);
  if (actual === undefined) {
    throw new Error("Missing schedule for " + step);
  }
  const body = structuredClone(
    rows.filter(({ atMs }) => origin <= atMs && atMs < end && !omit.includes(atMs)),
  );
  for (const row of body) {
    if (unsync.includes(row.atMs)) {
      row.signal = undefined;
    }
    if (row.beforeMs > 2500) {
      row.beforeMs = Math.min(row.beforeMs, row.atMs - origin);
    }
  }
  scheduleMatches(body, actual, origin);
});

const dreamer = "Evil Dreamer";
it("keeps early waves observation-driven when their shared cast has no ordinal", () => {
  const opening = seal(fresh, 0, "1058");
  expect(upcoming(advance(opening, 190000))).toEqual([]);
  const first = cast(opening, 10000, "73B8", dreamer);
  nextEvent(first, "dreamers/dark-vision/dark-vision-12080", 8000);
  const sameWave = cast(first, 10001, "73B8", dreamer);
  nextEvent(sameWave, "dreamers/dark-vision/dark-vision-12080", 7999);
  const second = cast(sameWave, 250000, "73B8", dreamer);
  nextEvent(second, "dreamers/dark-vision/dark-vision-12080", 8000);
  expect(upcoming(second).some(({ eventId }) => eventId.includes("void-gravity"))).toBe(false);
  const gravity = effect(second, 258000, "73BA", dreamer);
  expect(gravity.cues).toEqual(
    expect.arrayContaining([
      expect.objectContaining({
        eventId: "dreamers/dark-vision/reaction/void-gravity/void-gravity-14080",
      }),
    ]),
  );
  const third = cast(opening, 38000, "73BB", dreamer);
  nextEvent(third, "dreamers/unite-mare/unite-mare-16080", 8000);
});

it.each([
  [17000, "unite-mare-18280", 11000],
  [28000, "unite-mare-18390", 11000],
  [39000, "unite-mare-18500", 11000],
  [50000, "endless-nightmare-enrage-18600", 10000],
] as const)(
  "confirms the final wave at a surviving Unite Mare effect %sms from its cast",
  (delay, next, remaining) => {
    const third = cast(fresh, 38000, "73BB", dreamer);
    const pending = cast(third, 65000, "73BE", dreamer);
    expect(pending.phaseId).toBe("dreamers/nightmare-pending");
    expect(upcoming(advance(pending, 65000 + delay))).toEqual([]);
    const confirmed = effect(pending, 65000 + delay, "73B6", dreamer);
    expect(confirmed.phaseId).toBe("dreamers/nightmare");
    nextEvent(confirmed, "dreamers/nightmare/" + next, remaining);
    expect(cast(confirmed, 125000, "73BE", dreamer).phaseId).toBe("dreamers/nightmare");
  },
);

it("keeps an isolated enrage cast uncommitted and ignores out-of-window or wrong-source effects", () => {
  const opening = seal(fresh, 0, "1058");
  const pending = cast(opening, 125000, "73BE", dreamer);
  expect(upcoming(pending)).toEqual([]);
  for (const trial of [
    effect(pending, 139499, "73B6", dreamer),
    effect(pending, 142000, "73B6", "Other Source"),
    effect(pending, 144500, "73B6", dreamer),
  ]) {
    expect(trial.phaseId).toBe("dreamers/nightmare-pending");
    expect(upcoming(trial)).toEqual([]);
  }
});

it("uses Beatrice's Voidshaker only inside the current loop's repeat window", () => {
  const opening = seal(fresh, 0, "1059");
  expect(advance(opening, 73999).phaseId).toBe("beatrice/opening");
  expect(advance(opening, 74000).phaseId).toBe("beatrice/rotation");
  const rotation = effect(opening, 73700, "747E", "Beatrice");
  for (const atMs of [83900, 243899]) {
    nextEvent(
      effect(rotation, atMs, "747E", "Beatrice"),
      "beatrice/rotation/void-nail-20770",
      3000,
    );
  }
  for (const atMs of [83899, 243900]) {
    expect(upcoming(effect(rotation, atMs, "747E", "Beatrice"))).not.toContainEqual(
      expect.objectContaining({ eventId: "beatrice/rotation/void-nail-20770", remainingMs: 3000 }),
    );
  }
  nextEvent(advance(rotation, 163900), "beatrice/rotation/void-nail-21672", 3000);
  const retry = seal(opening, 73999, "1059");
  expect(advance(retry, 74000).phaseId).toBe("beatrice/opening");
  nextEvent(retry, "beatrice/opening/middle-20113", 11300);
  const laterRetry = seal(rotation, 130000, "1059");
  nextEvent(laterRetry, "beatrice/opening/middle-20113", 11300);
});

const scarmiglione = "Scarmiglione";
it("keeps the post-add clock unresolved until a rotation action identifies it", () => {
  const opening = seal(fresh, 0, "105A");
  const movement = effect(opening, 88900, "761D", scarmiglione);
  expect(movement.phaseId).toBe("scarmiglione/opening");
  expect(advance(movement, 98399).phaseId).toBe("scarmiglione/opening");
  const adds = advance(movement, 98400);
  expect(adds.phaseId).toBe("scarmiglione/adds");
  nextEvent(adds, "scarmiglione/adds/nox-31155", 17100);
  expect(upcoming(advance(adds, 206400))).toEqual([]);
  const unknown = effect(adds, 190000, "761D", scarmiglione);
  expect(unknown.phaseId).toBe("scarmiglione/adds");
  expect(upcoming(unknown).some(({ eventId }) => eventId.includes("/rotation/"))).toBe(false);
  const returned = effect(unknown, 200200, "7617", scarmiglione);
  nextEvent(returned, "scarmiglione/rotation/blighted-bedevilment-32372", 14500);
  for (const atMs of [246400, 346399]) {
    nextEvent(
      effect(returned, atMs, "7617", scarmiglione),
      "scarmiglione/rotation/blighted-bedevilment-32372",
      14500,
    );
  }
  nextEvent(advance(returned, 296400), "scarmiglione/rotation/blighted-bedevilment-33334", 14500);

  // Neither the original seal nor the first post-add combat signals are needed for this fixed offset.
  expect(effect(fresh, 200200, "7617", scarmiglione).running).toBe(false);
  for (const start of [fresh, adds]) {
    const recovered = effect(start, 219400, "762D", scarmiglione);
    nextEvent(recovered, "scarmiglione/rotation/void-vortex-32469", 5000);
  }
});

function startDriver(logLanguage = "en") {
  const driver = encounterDriver(registration, "troia", logLanguage);
  driver.next(combatInput.zone(1, 0, "42E"));
  driver.next({ kind: "playerSnapshot", elapsedMs: 1, playerId: "10000001", job: jobIds.WHM });
  driver.log(10, "260 104:0:0:0:0");
  driver.log(20, "260 104:0:1:0:1");
  return driver;
}

it("keeps warnings without the seal and limits repeated gaze calls", () => {
  const driver = startDriver("ko");
  const eyes = { id: "40000001", name: "몽마" };
  const boss = { id: "40000002", name: "베아트리체" };
  const player = { id: "10000001", name: "Player" };
  expect(driver.log(100, combatInput.cast("73B8", eyes)).alerts).toMatchObject([
    { messageKey: "avoidEyeLasers", severity: "info" },
  ]);
  expect(driver.log(101, combatInput.cast("73B8", { ...eyes, id: "40000003" })).alerts).toEqual([]);
  expect(driver.log(150, combatInput.cast("73BA", eyes, player)).alerts).toMatchObject([
    { messageKey: "global.spread", severity: "info" },
  ]);
  expect(driver.log(200, combatInput.cast("7484", boss)).alerts).toMatchObject([
    { messageKey: "lookAwayFromRings", severity: "alert" },
  ]);
  expect(driver.log(4200, combatInput.cast("7484", boss)).alerts).toEqual([]);
  expect(driver.log(10200, combatInput.cast("7484", boss)).alerts).toMatchObject([
    { messageKey: "lookAwayFromRings", severity: "alert" },
  ]);
  expect(driver.failures).toEqual([]);
});

it("keeps Scarmiglione's effect and warned cast IDs distinct", () => {
  const driver = startDriver();
  const boss = { id: "40000003", name: scarmiglione };
  const player = { id: "10000001", name: "Player" };
  for (const abilityId of ["7617", "7636"]) {
    expect(driver.log(100, combatInput.cast(abilityId, boss, player)).alerts).toEqual([]);
  }
  expect(driver.log(200, combatInput.cast("7619", boss, player)).alerts).toMatchObject([
    { messageKey: "global.spread", severity: "info" },
  ]);
  expect(driver.log(300, combatInput.cast("7637", boss, player)).alerts).toMatchObject([
    { messageKey: "global.tankCleaveOnYou", severity: "info" },
  ]);
});

it("renders observed mechanic text in both languages", async () => {
  const locale = await content.createI18n("en", registration.catalogs);
  expect(content.translateTimeline(locale, "Firedamp", { language: "en" }).text).toBe("Firedamp");
  expect(content.translateTimeline(locale, "Firedamp", { language: "ko" }).text).toBe("폭발 가스");
  expect(content.translate(locale, "knockbackIntoWall", { language: "en" }).text).toBe(
    "Knockback Into Wall",
  );
  expect(content.translate(locale, "knockbackIntoWall", { language: "ko" }).text).toBe(
    "벽으로 넉백되기",
  );
});
