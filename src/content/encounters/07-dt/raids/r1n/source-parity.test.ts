import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/r1n.txt?raw";
import { authoredSignal } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authored);
const parsed = parseTimeline({ path: "r1n.txt", source });
const rows = parsed.rows.filter((row) => row.kind === "event");
const offsetSignature = (signal: Parameters<typeof authoredSignal>[0], offset = 0) => ({
  ...authoredSignal(signal),
  atMs: (signal.atMs ?? 0) + offset,
});
const sourceSync = (row: (typeof rows)[number]) => ({
  ...row.signal,
  atMs: row.atMs,
  beforeMs: row.beforeMs,
  afterMs: row.afterMs,
});

it("preserves every authored source row, duration and sync after rotating the loop seam", () => {
  expect(parsed.diagnostics).toEqual([]);
  const expected = rows
    .filter((row) => row.visible && row.jump === undefined)
    .map((row) => ({
      name: row.name,
      atMs: row.atMs,
      durationMs: row.durationMs,
      syncs: row.signal === undefined ? [] : [sourceSync(row)],
    }));
  const actual = timelinePlan.definitions(document).map((event) => {
    const offset = event.id.includes("/loop/") ? 270200 : 0;
    return {
      name: event.name,
      atMs: event.atMs + offset,
      durationMs: event.durationMs,
      syncs: event.syncs.map((sync) => offsetSignature(sync, offset)),
    };
  });
  expect(actual).toEqual(expected);
  const terminal = rows.find((row) => row.atMs === 492200);
  expect(terminal?.signal).toEqual(rows.find((row) => row.atMs === 272800)?.signal);
  expect(terminal?.jump).toEqual({ kind: "forcejump", target: "loop" });
});

it("preserves the hidden synchronization rows independently of visible rows", () => {
  const actual = document.phases.flatMap((phase) =>
    phase.syncs
      .map(({ signal }) => offsetSignature(signal))
      .concat(
        phase.loops.flatMap((loop) =>
          loop.syncs.map(({ signal }) => offsetSignature(signal, 270200)),
        ),
      ),
  );
  expect(actual).toEqual(
    rows.filter((row) => !row.visible && row.jump === undefined).map(sourceSync),
  );
});
