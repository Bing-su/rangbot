import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/r11n.txt?raw";
import { authoredSignal } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authored);
const parsed = parseTimeline({ path: "r11n.txt", source });
const rows = parsed.rows.filter((row) => row.kind === "event");
const sourceSync = (row: (typeof rows)[number], offset = 0) => ({
  ...row.signal,
  atMs: row.atMs + offset,
  beforeMs: row.beforeMs,
  afterMs: row.afterMs,
});
const sourceEvent = (row: (typeof rows)[number], offset = 0) => ({
  name: row.name,
  atMs: row.atMs + offset,
  durationMs: row.durationMs,
  syncs: row.signal === undefined ? [] : [sourceSync(row, offset)],
});
const offsetSignature = (signal: Parameters<typeof authoredSignal>[0], offset = 0) => ({
  ...authoredSignal(signal),
  atMs: (signal.atMs ?? 0) + offset,
});
// The maintained loop starts between Kick sets, so its tail contains the source's next opening.
const repeatedOpening = rows.filter((row) => row.atMs > 427500 && row.atMs < 451400);

it("preserves source rows, durations and syncs across the rotated loop seam", () => {
  expect(parsed.diagnostics).toEqual([]);
  const actual = timelinePlan.definitions(document).map((event) => {
    const offset = event.id.includes("/loop/") ? 451400 : 0;
    return {
      name: event.name,
      atMs: event.atMs + offset,
      durationMs: event.durationMs,
      syncs: event.syncs.map((sync) => offsetSignature(sync, offset)),
    };
  });
  const expected = rows.filter((row) => row.visible).map((row) => sourceEvent(row));
  expect(actual).toEqual(
    expected.concat(
      repeatedOpening.filter((row) => row.visible).map((row) => sourceEvent(row, 134300)),
    ),
  );
  expect(rows.find((row) => row.atMs === 561800)?.jump).toEqual({
    kind: "forcejump",
    target: "r11n-loop",
  });
  expect(document.phases[0]?.loops[0]).toMatchObject({ startMs: 451400, everyMs: 134300 });
});

it("preserves hidden source syncs and the repeated Kick set's hidden syncs", () => {
  const actual = document.phases.flatMap((phase) =>
    phase.syncs
      .map(({ signal }) => offsetSignature(signal))
      .concat(
        phase.loops.flatMap((loop) =>
          loop.syncs.map(({ signal }) => offsetSignature(signal, 451400)),
        ),
      ),
  );
  const expected = rows
    .filter((row) => !row.visible && row.jump === undefined)
    .map((row) => sourceSync(row));
  expect(actual).toEqual(
    expected.concat(
      repeatedOpening.filter((row) => !row.visible).map((row) => sourceSync(row, 134300)),
    ),
  );
});
