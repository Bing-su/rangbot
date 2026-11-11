import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import sourceTimeline from "$project/tests/fixtures/cactbot/r10s.txt?raw";
import { registration } from "$project/tests/helpers/r10s";
import { verifyContent } from "$src/engine/authoring/verify-content";
import { content } from "$src/engine/content";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authoredTimeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authoredTimeline);
const definitions = timelinePlan.definitions(document);
const parsed = parseTimeline({ path: "r10s.txt", source: sourceTimeline });
const sourceRows = parsed.rows.filter((row) => row.kind === "event");
type Frame = ReturnType<typeof timelineRuntime.create>;
const advance = (frame: Frame, atMs: number, kind?: string, fields: Record<string, string> = {}) =>
  timelineRuntime.step(frame, {
    kind: "advance",
    atMs,
    signals: kind === undefined ? [] : [{ kind, fields }],
  });
const started = () =>
  advance(timelineRuntime.create(document), 0, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });
const signature = (signal: (typeof definitions)[number]["syncs"][number]) => ({
  kind: signal.kind,
  atMs: signal.atMs,
  beforeMs: signal.beforeMs,
  afterMs: signal.afterMs,
  fields: Object.fromEntries(
    Object.entries(signal.fields).map(([key, pattern]) => [key, pattern.values]),
  ),
});

it("preserves all 149 visible source rows, including durations and exact sync conditions", () => {
  expect(parsed.diagnostics).toEqual([]);
  const expected = sourceRows
    .filter((row) => row.visible)
    .map((row) => ({
      name: row.name,
      atMs: row.atMs,
      durationMs: row.durationMs,
      syncs:
        row.signal === undefined
          ? []
          : [{ ...row.signal, atMs: row.atMs, beforeMs: row.beforeMs, afterMs: row.afterMs }],
    }));
  expect(expected).toHaveLength(149);
  expect(
    definitions.map((event) => ({
      name: event.name,
      atMs: event.atMs,
      durationMs: event.durationMs,
      syncs: event.syncs.map(signature),
    })),
  ).toEqual(expected);
});

it("retains all 16 hidden source anchors without turning commented examples into syncs", () => {
  const expected = sourceRows
    .filter(
      (row) =>
        !row.visible &&
        row.signal !== undefined &&
        row.jump === undefined &&
        row.signal.kind !== "InCombat",
    )
    .map((row) =>
      Object.assign({}, row.signal, {
        atMs: row.atMs,
        beforeMs: row.beforeMs,
        afterMs: row.afterMs,
      }),
    );
  expect(expected).toHaveLength(16);
  expect(
    document.phases.flatMap((phase) => phase.syncs.map((sync) => signature(sync.signal))),
  ).toEqual(expected);
});

it("runs the whole fixed schedule to enrage without virtual waiting", () => {
  const frame = advance(started(), 596400);
  expect(frame.cues).toHaveLength(149);
  expect(new Set(frame.cues.map((cue) => cue.eventId)).size).toBe(149);
  expect(frame.cues.at(-1)).toMatchObject({ dueMs: 596400 });
  expect(definitions.find((event) => event.id === frame.cues.at(-1)?.eventId)?.name).toBe(
    "Over the Falls (enrage)",
  );
  expect(frame.diagnostics).toEqual([]);
});

it("corrects later predictions using the observed Spectacular anchor", () => {
  const corrected = advance(started(), 161900, "Ability", { id: "B5D9", source: "Red Hot" });
  const next = timelineRuntime
    .project(corrected, { horizonMs: 10000, maxRows: 100 })
    .rows.find(
      (row) =>
        definitions.find((event) => event.id === row.eventId)?.name === "Xtreme Spectacular (line)",
    );
  expect(next?.remainingMs).toBe(7800);
  expect(corrected.diagnostics).toEqual([]);
});

it("clears the schedule on wipe and starts at zero on the next pull", () => {
  const midway = advance(started(), 300000);
  const wiped = advance(midway, 300100, "ActorControl", { command: "4000000F" });
  expect(timelineRuntime.project(wiped, { horizonMs: 600000, maxRows: 200 }).rows).toEqual([]);
  const next = advance(wiped, 310000, "InCombat", { inGameCombat: "1", isGameEntering: "1" });
  expect(
    timelineRuntime.project(next, { horizonMs: 20000, maxRows: 100 }).rows[0]?.remainingMs,
  ).toBe(14600);
});

it("validates every timeline name and message in both catalogs", async () => {
  expect(verifyContent.inspectTimeline(registration.encounter, registration.catalogs)).toEqual({
    en: [],
    ko: [],
  });
  expect(await verifyContent.inspect(registration.encounter, registration.catalogs)).toEqual({
    en: [],
    ko: [],
  });
});

it.each([
  ["--north--", "--북쪽--", 1],
  ["--west--", "--서쪽--", 1],
  ["--targetable--", "--타겟 가능--", 6],
  ["--untargetable--", "--타겟 불가능--", 5],
] as const)(
  "renders the source common translation for %s in every occurrence",
  async (name, expected, count) => {
    const locale = await content.createI18n("ko", registration.catalogs);
    const rows = definitions.filter((event) => event.name === name);
    expect(rows).toHaveLength(count);
    for (const row of rows) {
      expect(content.translateTimeline(locale, row.name).text).toBe(expected);
      expect(content.translateTimeline(locale, row.name, { language: "en" }).text).toBe(name);
    }
  },
);
