import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import sourceTimeline from "$project/tests/fixtures/cactbot/stigma_dreamscape.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { authoredSignal, scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import timeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(timeline);
const fresh = timelineRuntime.create(document);
const seal = (frame: typeof fresh, when: number, arena: string) =>
  advance(frame, when, "SystemLogMessage", { id: "7DC", param1: arena });
const scopes = (frame: typeof fresh) => frame.scopes.map(({ id }) => id);
const nextRow = (frame: typeof fresh, eventId: string, remainingMs: number) => {
  expect(timelineRuntime.project(frame, { horizonMs: 20000, maxRows: 30 }).rows).toContainEqual(
    expect.objectContaining({ eventId, remainingMs }),
  );
};
const rotations = [
  {
    boss: "proto-omega",
    arena: "ECF",
    origin: 0,
    rotation: 65600,
    repeat: 120400,
    end: 1_000_000,
    windowMs: 2500,
    signal: { id: "6327", source: "Mark II Guided Missile" },
    next: "electric-slide-730",
    tail: "electric-slide-1278",
    delayMs: 7400,
  },
  {
    boss: "arch-lambda",
    arena: "ED0",
    origin: 1_000_000,
    rotation: 1_080_900,
    repeat: 1_151_000,
    end: 2_000_000,
    windowMs: 30000,
    signal: { id: "63B5", source: "Arch-Lambda" },
    next: "auto-mobile-assault-cannon-10986",
    tail: "auto-mobile-assault-cannon-11687",
    delayMs: 17700,
  },
];

const sourceRows = () => {
  const parsed = parseTimeline({ path: "stigma_dreamscape.txt", source: sourceTimeline });
  expect(parsed.diagnostics).toEqual([]);
  return parsed.rows.filter((row) => row.kind === "event");
};
const step = (id: string) => {
  const found = document.phases.find((phase) => phase.id === id);
  if (found === undefined) {
    throw new Error("Missing Stigma Dreamscape step " + id);
  }
  return found;
};

it.each(rotations)("preserves $boss's source rows, jump and clock syncs", (scenario) => {
  const { boss, origin, rotation, repeat, end } = scenario;
  const rows = sourceRows();
  scheduleMatches(
    rows.filter(({ atMs }) => atMs > origin && atMs < rotation),
    step(`${boss}/opening`),
    origin,
  );
  const looping = step(`${boss}/rotation`);
  const rotationRows = rows.filter(({ atMs }) => atMs >= rotation && atMs < end);
  const anchors = rotationRows
    .filter(({ atMs }) => atMs === rotation || atMs === repeat)
    .map(({ signal, atMs, beforeMs, afterMs }) => {
      if (signal === undefined) {
        throw new Error("Missing source anchor for " + boss);
      }
      return {
        kind: signal.kind,
        fields: signal.fields,
        atMs: atMs - (atMs === rotation ? origin : rotation),
        beforeMs,
        afterMs,
      };
    });
  expect(looping.enter.map(authoredSignal)).toEqual(anchors);
  expect(looping.enter.map(({ from }) => from)).toEqual([`${boss}/opening`, `${boss}/rotation`]);
  expect(looping.after).toEqual([{ from: `${boss}/opening`, atMs: rotation - origin }]);
  for (const row of rotationRows) {
    if (row.atMs === rotation || row.atMs === repeat) {
      row.signal = undefined;
    }
  }
  scheduleMatches(rotationRows, looping, rotation);
});

it("retains Stigma-4's tentative rows and hidden anchors without inferring a repeat", () => {
  const opening = step("stigma-4/opening");
  scheduleMatches(
    sourceRows().filter(({ atMs }) => atMs > 2_000_000),
    opening,
    2_000_000,
  );
  expect(opening.after).toEqual([]);
});

it.each(rotations)("checks $boss's opening, first entry and late clock correction", (scenario) => {
  const { boss, arena, origin, rotation, windowMs, signal, next, delayMs } = scenario;
  const rotationAt = rotation - origin;
  const nextId = `${boss}/rotation/${next}`;
  expect(advance(fresh, rotationAt, "Ability", signal).running).toBe(false);
  const opening = seal(fresh, 0, arena);
  expect(advance(opening, rotationAt - 1, "StartsUsing", signal).phaseId).toBe(`${boss}/opening`);
  expect(
    advance(opening, rotationAt - 1, "Ability", { ...signal, source: "Other Actor" }).phaseId,
  ).toBe(`${boss}/opening`);
  expect(advance(opening, rotationAt - windowMs - 1, "Ability", signal).phaseId).toBe(
    `${boss}/opening`,
  );
  const early = advance(opening, rotationAt - windowMs, "Ability", signal);
  expect(early.phaseId).toBe(`${boss}/rotation`);
  nextRow(early, nextId, delayMs);

  const fallback = advance(opening, rotationAt);
  expect(fallback.phaseId).toBe(`${boss}/rotation`);
  nextRow(fallback, nextId, delayMs);
  const late = advance(fallback, rotationAt + 100, "Ability", signal);
  expect(scopes(late)).toEqual(scopes(fallback));
  nextRow(late, nextId, delayMs);
});

it.each(rotations)("checks $boss's repeat boundaries and missed effect", (scenario) => {
  const { boss, arena, origin, rotation, repeat, windowMs, signal, next, tail, delayMs } = scenario;
  const active = advance(seal(fresh, 0, arena), rotation - origin);
  const repeatAt = repeat - origin;
  for (const when of [repeatAt - windowMs, repeatAt + 100, repeatAt + windowMs - 1]) {
    const restarted = advance(active, when, "Ability", signal);
    expect(scopes(restarted)).not.toEqual(scopes(active));
    nextRow(restarted, `${boss}/rotation/${next}`, delayMs);
  }
  for (const when of [repeatAt - windowMs - 1, repeatAt + windowMs]) {
    expect(scopes(advance(active, when, "Ability", signal))).toEqual(scopes(active));
  }
  const missed = advance(active, repeatAt + 100);
  expect(scopes(missed)).toEqual(scopes(active));
  nextRow(missed, `${boss}/rotation/${tail}`, delayMs - 100);
});

it("distinguishes Arch-Lambda's opening Wheel from its later anchors", () => {
  const opening = seal(fresh, 0, "ED0");
  const wheel = advance(opening, 12000, "Ability", { id: "63B5", source: "Arch-Lambda" });
  expect(wheel.phaseId).toBe("arch-lambda/opening");
  nextRow(wheel, "arch-lambda/opening/auto-mobile-assault-cannon-10284", 17700);
});

it.each([
  ["ECF", 50000, "proto-omega/opening/side-cannons-126", 12600],
  ["ED0", 175000, "arch-lambda/opening/wheel-10107", 10700],
  ["ED2", 300000, "stigma-4/opening/ai-takeover-20100", 10000],
] as const)(
  "restarts arena %s on its new seal with wipe and finish omitted",
  (arena, atMs, id, delay) => {
    const first = seal(fresh, 0, arena);
    const retry = seal(first, atMs, arena);
    expect(scopes(retry)).not.toEqual(scopes(first));
    nextRow(retry, id, delay);
  },
);
