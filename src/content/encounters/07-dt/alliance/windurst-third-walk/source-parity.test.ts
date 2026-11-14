import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import sourceTimeline from "$project/tests/fixtures/cactbot/windurst-third-walk.txt?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect, it, vi } from "vite-plus/test";

import authoredTimeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authoredTimeline);
const definitions = timelinePlan.definitions(document);
const parsed = parseTimeline({ path: "windurst-third-walk.txt", source: sourceTimeline });
const rows = parsed.rows.filter((row) => row.kind === "event");
const sections = [
  ["shantotto", 1000000, 195900, 136300],
  ["alexander", 2000000, 279100, 145300],
  ["promathia", 3000000, 324300, 148700],
  ["king", 4000000, 339400, 157000],
] as const;

it.each(sections)("preserves source rows in %s", (boss, base, loopStart, period) => {
  const source = rows.filter(
    (row) =>
      row.visible &&
      row.atMs >= base &&
      row.atMs < base + 1000000 &&
      row.atMs !== 2426800 &&
      row.atMs !== 4498900,
  );
  // The row after Shantotto's jump is the next execution of the earlier Aero Dynamics.
  const aero = rows.find((row) => row.atMs === 1188400);
  if (boss === "shantotto" && aero !== undefined) {
    source.push({ ...aero, atMs: aero.atMs + period });
  }
  const expected = source.map((row) => ({
    name: row.name,
    atMs: row.atMs - base,
    durationMs: row.durationMs,
    syncs:
      row.signal === undefined
        ? []
        : [
            {
              ...row.signal,
              atMs: row.atMs - base,
              beforeMs: row.beforeMs >= base ? row.beforeMs - base : row.beforeMs,
              afterMs: row.afterMs,
            },
          ],
  }));
  expect(
    definitions
      .filter((event) => event.id.startsWith(`${boss}/`))
      .map((event) => {
        const offset = event.id.includes("/loop/") ? loopStart : 0;
        return {
          name: event.name,
          atMs: event.atMs + offset,
          durationMs: event.durationMs,
          syncs: event.syncs.map((signal) => ({
            kind: signal.kind,
            atMs: (signal.atMs ?? 0) + offset,
            beforeMs: signal.beforeMs,
            afterMs: signal.afterMs,
            fields: Object.fromEntries(
              Object.entries(signal.fields).map(([key, value]) => [key, value.values]),
            ),
          })),
        };
      }),
  ).toEqual(expected);
});

it.each(sections)("preserves hidden synchronization in %s", (boss, base, loopStart, period) => {
  const phase = document.phases.find((entry) => entry.id === `${boss}/arena`);
  const expected = rows
    .filter(
      (row) =>
        !row.visible &&
        row.signal !== undefined &&
        row.signal.kind !== "SystemLogMessage" &&
        row.atMs >= base &&
        row.atMs < base + 1000000,
    )
    .map((row) => ({
      kind: row.signal?.kind,
      fields: row.signal?.fields,
      atMs: row.atMs - base,
      beforeMs: row.beforeMs,
      afterMs: row.afterMs,
    }));
  const signals = [
    ...(phase?.syncs ?? []).map(({ signal }) => ({ signal, offset: 0 })),
    ...(phase?.loops[0]?.syncs ?? []).map(({ signal }) => ({ signal, offset: loopStart })),
  ];
  expect(
    signals.map(({ signal, offset }) => ({
      kind: signal.kind,
      fields: Object.fromEntries(
        Object.entries(signal.fields).map(([key, value]) => [key, value.values]),
      ),
      atMs: (signal.atMs ?? 0) + offset,
      beforeMs: signal.beforeMs,
      afterMs: signal.afterMs,
    })),
  ).toEqual(expected);
  expect(phase?.loops[0]?.everyMs).toBe(period);
  const label = parsed.rows.find((row) => row.kind === "label" && row.name === `${boss}-loop`);
  const jump = rows.find((row) => row.jump?.target === `${boss}-loop`);
  expect(label?.kind === "label" ? (jump?.atMs ?? 0) - label.atMs : undefined).toBe(period);
});

it("accounts for all source rows and the rotated loop boundary aliases", () => {
  expect(parsed.diagnostics).toEqual([]);
  expect(rows.filter((row) => row.visible)).toHaveLength(250);
  expect(definitions).toHaveLength(249);
  for (const [boundary, first] of [
    [2426800, 2281600],
    [4498900, 4342000],
  ]) {
    const ending = rows.find((row) => row.atMs === boundary);
    const opening = rows.find((row) => row.atMs === first);
    expect(ending?.signal).toEqual(opening?.signal);
    expect(ending?.name).toBe(opening?.name);
  }
});
