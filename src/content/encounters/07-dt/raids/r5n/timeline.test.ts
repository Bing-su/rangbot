import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/r5n.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime as runtime } from "$src/engine/timeline/timeline-runtime";
import { sortBy } from "es-toolkit/array";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);
const ability = (frame: ReturnType<typeof runtime.create>, atMs: number, id: string) =>
  advance(frame, atMs, "Ability", { id, source: "Dancing Green" });
const project = (frame: ReturnType<typeof runtime.create>) =>
  runtime.project(frame, { horizonMs: 30000, maxRows: 100 });

it("preserves the source rows and durations on each authored route", () => {
  const parsed = parseTimeline({ path: "r5n.txt", source });
  expect(parsed.diagnostics).toEqual([]);
  const sourceRows = parsed.rows.flatMap((row) =>
    row.kind === "event" && row.visible && row.name !== "2-snap Twist/4-snap Twist"
      ? [{ name: row.name, atMs: row.atMs, durationMs: row.durationMs }]
      : [],
  );
  const offsets = [
    ["fight/opening/", 0],
    ["fight/encore/twist/two-snap/", 650000],
    ["fight/encore/twist/four-snap/", 750000],
    ["fight/encore/", 384300],
  ] as const;
  const actual = timelinePlan.definitions(document).map((row) => {
    const offset = offsets.find(([prefix]) => row.id.startsWith(prefix));
    if (offset === undefined) {
      throw new Error(`Unexpected R5N timeline row: ${row.id}`);
    }
    return { name: row.name, atMs: row.atMs + offset[1], durationMs: row.durationMs };
  });
  expect(sortBy(actual, ["atMs"])).toEqual(sourceRows);
});

it.each([
  ["A6FF", "funky-floor-774", 3100],
  ["A719", "middle-2475", 14200],
])("recovers on %s without a pull-start observation", (id, next, remainingMs) => {
  const frame = ability(runtime.create(document), 10000, id);
  expect(frame.phaseId).toBe("fight/opening");
  expect(project(frame).rows.find((row) => row.eventId.endsWith(next))?.remainingMs).toBe(
    remainingMs,
  );
});

it.each([
  ["A6D0", "two-snap", 1600],
  ["A6E1", "four-snap", 1000],
])("selects %s and returns to the encore on the observed center move", (id, route, nextHit) => {
  const start = advance(runtime.create(document), 0, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });
  const encore = ability(start, 384300, "A6C5");
  const preview = runtime.step(encore, { kind: "advance", atMs: 568000, signals: [] });
  expect(project(preview).alternatives).toHaveLength(2);
  const selected = ability(preview, 569100, id);
  expect(selected.phaseId).toBe(`fight/encore/twist/${route}`);
  expect(project(selected).alternatives).toEqual([]);
  expect(project(selected).rows.some((row) => row.remainingMs === nextHit)).toBe(true);
  const waiting = runtime.step(selected, { kind: "advance", atMs: 597000, signals: [] });
  expect(waiting.phaseId).toBe(selected.phaseId);
  const next = ability(waiting, 598000, "A6C5");
  expect(next.phaseId).toBe("fight/encore");
  expect(
    project(next).rows.find((row) => row.eventId.endsWith("ensemble-assemble-3896"))?.remainingMs,
  ).toBe(5300);
  const repeated = ability(next, 782600, id);
  expect(repeated.phaseId).toBe(selected.phaseId);
});
