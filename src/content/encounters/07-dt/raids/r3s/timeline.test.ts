import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/r3s.txt?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime as runtime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authored);
const parsed = parseTimeline({ path: "r3s.txt", source });
const sourceRows = parsed.rows.filter((row) => row.kind === "event");
function signature(signal: ReturnType<typeof timelinePlan.definitions>[number]["syncs"][number]) {
  return {
    kind: signal.kind,
    atMs: signal.atMs,
    beforeMs: signal.beforeMs,
    afterMs: signal.afterMs,
    fields: Object.fromEntries(
      Object.entries(signal.fields).map(([key, field]) => [key, field.values]),
    ),
  };
}
it("preserves all source events, durations and sync windows", () => {
  expect(parsed.diagnostics).toEqual([]);
  expect(
    timelinePlan.definitions(document).map((event) => ({
      name: event.name,
      atMs: event.atMs,
      durationMs: event.durationMs,
      syncs: event.syncs.map(signature),
    })),
  ).toEqual(
    sourceRows
      .filter((row) => row.visible)
      .map((row) => ({
        name: row.name,
        atMs: row.atMs,
        durationMs: row.durationMs,
        syncs:
          row.signal === undefined
            ? []
            : [{ ...row.signal, atMs: row.atMs, beforeMs: row.beforeMs, afterMs: row.afterMs }],
      })),
  );
  const hidden = sourceRows.filter(
    (row) => !row.visible && row.signal !== undefined && row.jump === undefined,
  );
  expect(document.phases[0]?.syncs.map((sync) => signature(sync.signal))).toEqual(
    hidden.map((row) => ({
      kind: row.signal?.kind,
      fields: row.signal?.fields,
      atMs: row.atMs,
      beforeMs: row.beforeMs,
      afterMs: row.afterMs,
    })),
  );
});
it.each([
  ["9407", 109300],
  ["9427", 370800],
] as const)("recovers at distinct Doping %s without replaying past rows", (id, resumeAtMs) => {
  const frame = runtime.step(runtime.create(document), {
    kind: "advance",
    atMs: 10000,
    signals: [{ kind: "Ability", fields: { id, source: "Brute Bomber" } }],
  });
  expect(frame.clocks.some((clock) => clock.originMs === 10000 - resumeAtMs)).toBe(true);
  const rows = runtime.project(frame, { horizonMs: 700000, maxRows: 200 }).rows;
  expect(rows.every((row) => row.remainingMs >= 0)).toBe(true);
  expect(rows.at(-1)?.remainingMs).toBe(675200 - resumeAtMs);
  const duplicate = runtime.step(frame, {
    kind: "advance",
    atMs: 10001,
    signals: [{ kind: "Ability", fields: { id, source: "Brute Bomber" } }],
  });
  expect(duplicate.serial).toBe(frame.serial);
});
it.each(["9425", "9423", "93E7", "93FB", "93F4"])("does not cold-start on recurring %s", (id) => {
  const frame = runtime.step(runtime.create(document), {
    kind: "advance",
    atMs: 10000,
    signals: [{ kind: "Ability", fields: { id, source: "Brute Bomber" } }],
  });
  expect(frame.running).toBe(false);
});
it("forecasts the enrage without further observations", () => {
  const frame = runtime.step(runtime.create(document), {
    kind: "advance",
    atMs: 0,
    signals: [{ kind: "InCombat", fields: { inGameCombat: "1", isGameEntering: "1" } }],
  });
  const projected = runtime.project(frame, { horizonMs: 700000, maxRows: 200 });
  expect(projected.truncated).toBe(false);
  expect(projected.rows.at(-1)?.remainingMs).toBe(675200);
});
