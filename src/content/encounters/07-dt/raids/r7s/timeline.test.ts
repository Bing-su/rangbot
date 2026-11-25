import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/r7s.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { authoredSignal } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime as runtime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authored);
const parsed = parseTimeline({ path: "r7s.txt", source });
const rows = parsed.rows.filter((row) => row.kind === "event");
const start = () =>
  advance(runtime.create(document), 0, "InCombat", { inGameCombat: "1", isGameEntering: "1" });

it("preserves every visible source row, duration and synchronization window", () => {
  expect(parsed.diagnostics).toEqual([]);
  expect(
    timelinePlan.definitions(document).map((event) => ({
      name: event.name,
      atMs: event.atMs,
      durationMs: event.durationMs,
      syncs: event.syncs.map(authoredSignal),
    })),
  ).toEqual(
    rows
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
  expect(document.phases[0]?.syncs.map((sync) => authoredSignal(sync.signal))).toEqual(
    rows
      .filter((row) => !row.visible && row.signal !== undefined && row.jump === undefined)
      .map((row) => ({
        kind: row.signal?.kind,
        fields: row.signal?.fields,
        atMs: row.atMs,
        beforeMs: row.beforeMs,
        afterMs: row.afterMs,
      })),
  );
});
it.each([
  ["A57C", 148000, "grappling-ivy-1586", 10600],
  ["A59E", 352100, "stoneringer-2-stoneringers-3953", 43200],
  ["A5B0", 476500, "spore-sac-cast-4816", 5100],
  ["A90A", 579600, "strange-seeds-seeds-drop-5857", 6100],
] as const)("recovers at %s with the same future as a full pull", (id, atMs, next, delay) => {
  const fields = { id, source: "Brute Abombinator" };
  const full = advance(start(), atMs, "Ability", fields);
  const recovered = advance(runtime.create(document), atMs, "Ability", fields);
  const project = (frame: typeof recovered) =>
    runtime.project(frame, { horizonMs: 240000, maxRows: 200 }).rows;
  expect(project(recovered).map(({ eventId, remainingMs }) => ({ eventId, remainingMs }))).toEqual(
    project(full).map(({ eventId, remainingMs }) => ({ eventId, remainingMs })),
  );
  expect(project(recovered).find(({ eventId }) => eventId.endsWith(next))?.remainingMs).toBe(delay);
});
