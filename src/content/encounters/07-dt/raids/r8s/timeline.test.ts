import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/r8s.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { authoredSignal } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime as runtime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authored);
const parsed = parseTimeline({ path: "r8s.txt", source });
const rows = parsed.rows.filter((row) => row.kind === "event");
const start = () =>
  advance(runtime.create(document), 0, "InCombat", { inGameCombat: "1", isGameEntering: "1" });

function absoluteSync(signal: Parameters<typeof authoredSignal>[0], offset: number) {
  return { ...authoredSignal(signal), atMs: (signal.atMs ?? 0) + offset };
}

it("preserves every visible source row, duration and synchronization window", () => {
  expect(parsed.diagnostics).toEqual([]);
  expect(
    timelinePlan.definitions(document).map((event) => {
      const offset = event.id.startsWith("fight/platforms/") ? 606000 : 0;
      return {
        name: event.name,
        atMs: event.atMs + offset,
        durationMs: event.durationMs,
        syncs: event.syncs.map((signal) => absoluteSync(signal, offset)),
      };
    }),
  ).toEqual(
    rows
      .filter((row) => row.visible && row.atMs !== 605000)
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
});

it("preserves hidden syncs except A82D, which owns the phase transition", () => {
  expect(
    document.phases.flatMap((phase) => {
      const offset = phase.id === "fight/platforms" ? 606000 : 0;
      return phase.syncs.map((sync) => absoluteSync(sync.signal, offset));
    }),
  ).toEqual(
    rows
      .filter(
        (row) =>
          !row.visible && row.signal !== undefined && row.jump === undefined && row.atMs !== 606000,
      )
      .map((row) => ({
        kind: row.signal?.kind,
        fields: row.signal?.fields,
        atMs: row.atMs,
        beforeMs: row.beforeMs,
        afterMs: row.afterMs,
      })),
  );
});

it("starts phase two on A82D at the observed time, with the same forecast after recovery", () => {
  const fields = { id: "A82D", source: "Howling Blade" };
  const full = advance(start(), 498000, "Ability", fields);
  const recovered = advance(runtime.create(document), 498000, "Ability", fields);
  const forecast = (frame: typeof full) =>
    runtime
      .project(frame, { horizonMs: 80000, maxRows: 100 })
      .rows.map(({ eventId, remainingMs }) => ({ eventId, remainingMs }));
  expect(full.phaseId).toBe("fight/platforms");
  expect(forecast(full)).toEqual(forecast(recovered));
  expect(
    forecast(full).find(({ eventId }) => eventId.endsWith("quake-iii-6623"))?.remainingMs,
  ).toBe(56300);
});

it("recovers the post-adds schedule from the source map signal before Ravenous Saber", () => {
  const fields = { flags: "00080004", location: "01" };
  const full = advance(start(), 300000, "MapEffect", fields);
  const recovered = advance(runtime.create(document), 300000, "MapEffect", fields);
  const forecast = (frame: typeof full) =>
    runtime
      .project(frame, { horizonMs: 20000, maxRows: 20 })
      .rows.map(({ eventId, remainingMs }) => ({ eventId, remainingMs }));
  expect(forecast(recovered)).toEqual(forecast(full));
  expect(
    forecast(recovered).find(({ eventId }) => eventId.endsWith("ravenous-saber-1-3568"))
      ?.remainingMs,
  ).toBe(13000);
});
