import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/r4n.txt?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime as runtime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";
vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authored);
const parsed = parseTimeline({ path: "r4n.txt", source });
const rows = parsed.rows.filter((row) => row.kind === "event");
function signature(
  signal: ReturnType<typeof timelinePlan.definitions>[number]["syncs"][number],
  offset = 0,
) {
  return {
    kind: signal.kind,
    atMs: (signal.atMs ?? 0) + offset,
    beforeMs: signal.beforeMs,
    afterMs: signal.afterMs,
    fields: Object.fromEntries(
      Object.entries(signal.fields).map(([key, value]) => [key, value.values]),
    ),
  };
}
const advance = (
  frame: ReturnType<typeof runtime.create>,
  atMs: number,
  kind?: string,
  fields: Record<string, string> = {},
) =>
  runtime.step(frame, {
    kind: "advance",
    atMs,
    signals: kind === undefined ? [] : [{ kind, fields }],
  });
const start = () =>
  advance(runtime.create(document), 0, "InCombat", { inGameCombat: "1", isGameEntering: "1" });
it("preserves source event times, duration bars and syncs after rotating the final loop", () => {
  expect(parsed.diagnostics).toEqual([]);
  const represented = rows.filter(
    (row) =>
      row.visible && (row.atMs < 431700 || [1005000, 1026300, 1029300, 1030300].includes(row.atMs)),
  );
  expect(
    timelinePlan.definitions(document).map((event) => {
      let offset = 0;
      if (event.id.startsWith("ending/")) {
        offset = event.id.includes("/loop/") ? 1016000 : 1000000;
      } else if (event.id.includes("/loop/")) {
        offset = 215600;
      }
      return {
        name: event.name,
        atMs: event.atMs + offset,
        durationMs: event.durationMs,
        syncs: event.syncs.map((sync) => signature(sync, offset)),
      };
    }),
  ).toEqual(
    represented.map((row) => ({
      name: row.name,
      atMs: row.atMs,
      durationMs: row.durationMs,
      syncs:
        row.signal === undefined
          ? []
          : [{ ...row.signal, atMs: row.atMs, beforeMs: row.beforeMs, afterMs: row.afterMs }],
    })),
  );
  const phase = document.phases[0];
  expect(phase?.syncs.map((sync) => signature(sync.signal))).toEqual(
    rows
      .filter((row) => !row.visible && !row.jump && row.atMs < 218200)
      .map((row) => ({
        kind: row.signal?.kind,
        fields: row.signal?.fields,
        atMs: row.atMs,
        beforeMs: row.beforeMs,
        afterMs: row.afterMs,
      })),
  );
});
it.each(["92AD", "92B0"])("recovers at the unique Threefold Blast %s", (id) => {
  const frame = advance(runtime.create(document), 10000, "Ability", {
    id,
    source: "Wicked Thunder",
  });
  expect(frame.phaseId).toBe("fight/main");
  expect(
    runtime
      .project(frame, { horizonMs: 30000, maxRows: 100 })
      .rows.find((row) => row.eventId.endsWith("/fourfold-blast-1218"))?.remainingMs,
  ).toBe(20400);
});
it.each([100000, 400000, 700000])(
  "switches to soft enrage at observed HP push %s and removes normal-loop predictions",
  (atMs) => {
    const frame = advance(start(), atMs, "StartsUsing", { id: "92B1", source: "Wicked Thunder" });
    expect(frame.phaseId).toBe("ending/main");
    const projected = runtime.project(frame, { horizonMs: 90000, maxRows: 100 });
    expect(projected.rows.every((row) => row.eventId.startsWith("ending/"))).toBe(true);
    expect(
      projected.rows
        .filter((row) => row.eventId.includes("/wicked-hypercannon-"))
        .map((row) => row.remainingMs),
    ).toEqual([5000, 30300, 55600, 80900]);
    expect(
      projected.rows
        .filter((row) => row.eventId.includes("/thunderslam-"))
        .map((row) => row.remainingMs),
    ).toEqual([26300, 29300, 51600, 54600, 76900, 79900]);
    expect(
      advance(frame, atMs + 1, "StartsUsing", { id: "92B1", source: "Wicked Thunder" }).serial,
    ).toBe(frame.serial);
  },
);
it("cold-recovers directly at the first Hypercannon and clears it on wipe", () => {
  const frame = advance(runtime.create(document), 10000, "StartsUsing", {
    id: "92B1",
    source: "Wicked Thunder",
  });
  expect(frame.phaseId).toBe("ending/main");
  expect(runtime.project(frame, { horizonMs: 10000, maxRows: 20 }).rows[0]?.remainingMs).toBe(5000);
  const wiped = advance(frame, 11000, "ActorControl", { command: "4000000F" });
  expect(runtime.project(wiped, { horizonMs: 10000, maxRows: 20 }).rows).toEqual([]);
});
it.each(["9BBF", "92C7", "92C6", "92B2", "9B56"])(
  "does not infer progress from recurring %s",
  (id) => {
    expect(
      advance(runtime.create(document), 10000, "Ability", { id, source: "Wicked Thunder" }).running,
    ).toBe(false);
  },
);
it.each([
  [-2501, 11701],
  [-2500, 9200],
  [0, 9200],
  [2499, 9200],
  [2500, 6700],
])("keeps the normal-loop head sync across the boundary at %s ms", (shift, remainingMs) => {
  const frame = advance(start(), 431700 + shift, "Ability", {
    id: "9BBF",
    source: "Wicked Thunder",
  });
  expect(
    runtime
      .project(frame, { horizonMs: 15000, maxRows: 30 })
      .rows.find((row) => row.eventId.endsWith("/sidewise-spark-clone-2274"))?.remainingMs,
  ).toBe(remainingMs);
});
it("accepts a late final-loop hit while forecasting the next cannon", () => {
  const ending = advance(runtime.create(document), 0, "StartsUsing", {
    id: "92B1",
    source: "Wicked Thunder",
  });
  const frame = advance(ending, 56000, "Ability", { id: "92B2", source: "Wicked Thunder" });
  expect(
    runtime
      .project(frame, { horizonMs: 30000, maxRows: 30 })
      .rows.filter((row) => row.eventId.includes("/wicked-hypercannon-"))
      .map((row) => row.remainingMs),
  ).toEqual([9700, 25300]);
});
