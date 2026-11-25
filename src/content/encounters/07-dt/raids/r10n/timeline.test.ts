import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/r10n.txt?raw";
import { authoredSignal } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authored);
const parsed = parseTimeline({ path: "r10n.txt", source });
const rows = parsed.rows.filter((row) => row.kind === "event");
const sourceSync = (row: (typeof rows)[number]) => ({
  ...row.signal,
  atMs: row.atMs,
  beforeMs: row.beforeMs,
  afterMs: row.afterMs,
});
const offsetSignature = (signal: Parameters<typeof authoredSignal>[0], offset = 0) => ({
  ...authoredSignal(signal),
  atMs: (signal.atMs ?? 0) + offset,
});

it("preserves every visible source row, duration and active sync", () => {
  expect(parsed.diagnostics).toEqual([]);
  const actual = timelinePlan.definitions(document).map((event) => {
    const offset = event.id.includes("/loop/") ? 424200 : 0;
    return {
      name: event.name,
      atMs: event.atMs + offset,
      durationMs: event.durationMs,
      syncs: event.syncs.map((sync) => offsetSignature(sync, offset)),
    };
  });
  expect(actual).toEqual(
    rows
      .filter((row) => row.visible)
      .map((row) => ({
        // The source changes capitalization in its final loop; authored labels use the opening spelling.
        name: row.name.replace("Alley-Oop ", "Alley-oop "),
        atMs: row.atMs,
        durationMs: row.durationMs,
        syncs: row.signal === undefined ? [] : [sourceSync(row)],
      })),
  );
});

it("keeps hidden syncs and repeats the terminal cast at its source-relative time", () => {
  expect(
    document.phases.flatMap((phase) => phase.syncs.map(({ signal }) => authoredSignal(signal))),
  ).toEqual(rows.filter((row) => !row.visible && row.jump === undefined).map(sourceSync));
  const terminal = rows.find((row) => row.atMs === 579300);
  expect(terminal?.jump).toEqual({ kind: "forcejump", target: "loop" });
  const loop = document.phases[0]?.loops[0];
  expect(loop).toMatchObject({ startMs: 424200, everyMs: 152500 });
  expect(loop?.syncs.map(({ signal }) => offsetSignature(signal, 576700))).toEqual([
    terminal === undefined ? undefined : sourceSync(terminal),
  ]);
});
