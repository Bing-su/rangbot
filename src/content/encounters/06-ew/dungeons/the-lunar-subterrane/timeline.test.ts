import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import sourceTimeline from "$project/tests/fixtures/cactbot/the_lunar_subterrane.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { authoredSignal, scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import timeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(timeline);
const fresh = timelineRuntime.create(document);
const seal = (frame: typeof fresh, atMs: number, arena: string) =>
  advance(frame, atMs, "SystemLogMessage", { id: "7DC", param1: arena });
const scopes = (frame: typeof fresh) => frame.scopes.map(({ id }) => id);

function expectRow(frame: typeof fresh, eventId: string, remainingMs: number) {
  expect(timelineRuntime.project(frame, { horizonMs: 90000, maxRows: 70 }).rows).toContainEqual(
    expect.objectContaining({ eventId, remainingMs }),
  );
}

const rotations = [
  {
    boss: "dark-elf",
    arena: "1153",
    origin: 1_000_000,
    start: 1_067_200,
    repeat: 1_140_400,
    signal: { id: "87D9", source: "Dark Elf" },
    beforeMs: 36500,
    afterMs: 36500,
    next: ["sorcerous-shroud-10773", 10100] as const,
    lateRow: ["staff-smite-11096", 42400] as const,
  },
  {
    boss: "antlion",
    arena: "1154",
    origin: 2_000_000,
    start: 2_270_000,
    repeat: 2_330_300,
    signal: { id: "8808", source: "Damcyan Antlion" },
    beforeMs: 16200,
    afterMs: 13900,
    next: ["antlion-march-22782", 8200] as const,
    lateRow: ["landslip-22908", 20800] as const,
  },
  {
    boss: "durante",
    arena: "1155",
    origin: 3_000_000,
    start: 3_180_600,
    repeat: 3_303_700,
    signal: { id: "88B3", source: "Durante" },
    beforeMs: 61500,
    afterMs: 61500,
    next: ["north-31857", 5100] as const,
    lateRow: ["antipodal-assault-32484", 67800] as const,
  },
];

function readSourceRows() {
  const parsed = parseTimeline({ path: "the_lunar_subterrane.txt", source: sourceTimeline });
  expect(parsed.diagnostics).toEqual([]);
  const rows = parsed.rows.filter((row) => row.kind === "event");
  for (const sourceRow of rows) {
    if (sourceRow.signal?.fields.id?.[0] === "87D[BC]") {
      sourceRow.signal.fields.id = ["87DB", "87DC"];
    }
  }
  return rows;
}

it.each(rotations)("preserves $boss's source rows and forced jump destination", (scenario) => {
  const { boss, origin, start, repeat, signal, beforeMs, afterMs } = scenario;
  const rows = readSourceRows();
  const openingId = `${boss}/opening`;
  const rotationId = `${boss}/rotation`;
  const opening = document.phases.find(({ id }) => id === openingId);
  const rotation = document.phases.find(({ id }) => id === rotationId);
  if (opening === undefined || rotation === undefined) {
    throw new Error("Missing Lunar Subterrane rotation for " + boss);
  }
  const terminal = rows.find(({ atMs }) => atMs === repeat);
  expect(terminal?.jump).toEqual({ kind: "forcejump", target: start });
  expect(terminal?.signal).toEqual({
    kind: "Ability",
    fields: { id: [signal.id], source: [signal.source] },
  });
  const destination = rows.find(({ atMs }) => atMs === start);
  if (destination !== undefined) {
    destination.signal = undefined;
  }
  scheduleMatches(
    rows.filter(({ atMs }) => atMs > origin && atMs < start),
    opening,
    origin,
  );
  scheduleMatches(
    rows.filter(({ atMs }) => atMs >= start && atMs < repeat),
    rotation,
    start,
  );
  const fields = { id: [signal.id], source: [signal.source] };
  expect(rotation.enter.map(authoredSignal)).toEqual([
    { kind: "Ability", fields, atMs: start - origin, beforeMs: 2500, afterMs: 2500 },
    { kind: "Ability", fields, atMs: repeat - start, beforeMs, afterMs },
  ]);
  expect(rotation.after).toEqual([
    { from: openingId, atMs: start - origin },
    { from: rotationId, atMs: repeat - start },
  ]);
});

it.each(rotations)("enters $boss's rotation on observation or its nominal deadline", (scenario) => {
  const { boss, arena, origin, start, signal, next } = scenario;
  const at = start - origin;
  const opening = seal(fresh, 0, arena);
  expect(advance(fresh, at, "Ability", signal).running).toBe(false);
  expect(advance(opening, at - 2501, "Ability", signal).phaseId).toBe(`${boss}/opening`);
  expect(advance(opening, at - 1, "StartsUsing", signal).phaseId).toBe(`${boss}/opening`);
  expect(advance(opening, at - 1, "Ability", { ...signal, source: "Other" }).phaseId).toBe(
    `${boss}/opening`,
  );
  for (const rotated of [advance(opening, at - 2500, "Ability", signal), advance(opening, at)]) {
    expect(rotated.phaseId).toBe(`${boss}/rotation`);
    expectRow(rotated, `${boss}/rotation/${next[0]}`, next[1]);
  }
});

it.each(rotations)("replays $boss's early, omitted and late repeat observations", (scenario) => {
  const { boss, arena, origin, start, repeat, signal, beforeMs, afterMs, next, lateRow } = scenario;
  const active = advance(seal(fresh, 0, arena), start - origin);
  const turn = repeat - origin;
  expect(scopes(advance(active, turn - beforeMs - 1, "Ability", signal))).toEqual(scopes(active));
  expect(scopes(advance(active, turn - 1, "StartsUsing", signal))).toEqual(scopes(active));
  for (const rotated of [
    advance(active, turn - beforeMs, "Ability", signal),
    advance(active, turn),
  ]) {
    expect(scopes(rotated)).not.toEqual(scopes(active));
    expectRow(rotated, `${boss}/rotation/${next[0]}`, next[1]);
  }
  const forced = advance(active, turn);
  const onEdge = advance(forced, turn + afterMs - 1, "Ability", signal);
  expect(scopes(onEdge)).toEqual(scopes(forced));
  expectRow(onEdge, `${boss}/rotation/${lateRow[0]}`, lateRow[1]);
  const justOutside = advance(forced, turn + afterMs, "Ability", signal);
  expect(scopes(justOutside)).toEqual(scopes(forced));
  expectRow(justOutside, `${boss}/rotation/${lateRow[0]}`, lateRow[1] - afterMs);
});

it("keeps Antlion's last middle reposition in the current rotation", () => {
  const current = advance(seal(fresh, 0, "1154"), 270000);
  const signal = { id: "8808", source: "Damcyan Antlion" };
  const observed = advance(current, 297900, "Ability", signal);
  expect(scopes(observed)).toEqual(scopes(current));
  expectRow(observed, "antlion/rotation/earthen-geyser-23040", 6100);
  const delayed = advance(current, 303000, "Ability", signal);
  expect(scopes(delayed)).toEqual(scopes(current));
  expectRow(delayed, "antlion/rotation/earthen-geyser-23040", 1000);
});

it.each(["87DB", "87DC"])("synchronizes Shadowy Sigil on the literal effect %s", (id) => {
  const opening = seal(fresh, 0, "1153");
  const sync = advance(opening, 28000, "Ability", { id, source: "Dark Elf" });
  expect(sync.phaseId).toBe("dark-elf/opening");
  expectRow(sync, "dark-elf/opening/explosion-10275", 400);
});

it.each([
  ["1153", 45000, "dark-elf/opening/hexing-staves-10090", 9000],
  ["1154", 100000, "antlion/opening/sandblast-20145", 14500],
  ["1155", 350000, "durante/opening/old-magic-30123", 12300],
] as const)(
  "restarts arena %s on a new seal without wipe or finish",
  (arena, atMs, id, remaining) => {
    const first = seal(fresh, 0, arena);
    const retry = seal(first, atMs, arena);
    expect(scopes(retry)).not.toEqual(scopes(first));
    expectRow(retry, id, remaining);
  },
);
