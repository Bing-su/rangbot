import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/r8n.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { authoredSignal } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime as runtime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authored);
const parsed = parseTimeline({ path: "r8n.txt", source });
const rows = parsed.rows.filter((row) => row.kind === "event");
const sourceSync = (row: (typeof rows)[number]) => ({
  ...row.signal,
  atMs: row.atMs,
  beforeMs: row.beforeMs,
  afterMs: row.afterMs,
});
const offsetSignature = (signal: Parameters<typeof authoredSignal>[0], offset: number) => ({
  ...authoredSignal(signal),
  atMs: (signal.atMs ?? 0) + offset,
});
const start = () =>
  advance(runtime.create(document), 0, "InCombat", { inGameCombat: "1", isGameEntering: "1" });

it("preserves every visible source row, duration and synchronization window", () => {
  expect(parsed.diagnostics).toEqual([]);
  expect(
    timelinePlan.definitions(document).map((event) => {
      const offset = event.id.startsWith("fight/post-adds/") ? 281700 : 0;
      return {
        name: event.name,
        atMs: event.atMs + offset,
        durationMs: event.durationMs,
        syncs: event.syncs.map((signal) => offsetSignature(signal, offset)),
      };
    }),
  ).toEqual(
    rows
      .filter((row) => row.visible && row.jump === undefined)
      .map((row) => ({
        name: row.name,
        atMs: row.atMs,
        durationMs: row.durationMs,
        syncs: row.signal === undefined ? [] : [sourceSync(row)],
      })),
  );
});

it("preserves hidden source syncs in both timeline sections", () => {
  const actual = document.phases.flatMap((phase) =>
    phase.syncs.map(({ signal }) =>
      offsetSignature(signal, phase.id === "fight/post-adds" ? 281700 : 0),
    ),
  );
  expect(actual).toEqual(
    rows.filter((row) => !row.visible && row.jump === undefined).map(sourceSync),
  );
});

it.each([
  ["Ability", "A37C", 156000, "tactical-pack-1560", 0],
  ["StartsUsing", "A743", 253400, "ravenous-saber-1-2568", 3400],
] as const)(
  "recovers on %s %s with the same forecast as a full pull",
  (kind, id, atMs, next, delay) => {
    const fields = { id, source: "Howling Blade" };
    const full = advance(start(), atMs, kind, fields);
    const recovered = advance(runtime.create(document), atMs, kind, fields);
    const project = (frame: typeof full) =>
      runtime
        .project(frame, { horizonMs: 30000, maxRows: 100 })
        .rows.map(({ eventId, remainingMs }) => ({ eventId, remainingMs }));
    expect(project(recovered)).toEqual(project(full));
    expect(project(recovered).find(({ eventId }) => eventId.endsWith(next))?.remainingMs).toBe(
      delay,
    );
  },
);

it("forecasts the post-adds cycle and corrects on Wolves' Reign", () => {
  const initial = advance(start(), 281700);
  const project = (frame: typeof initial) =>
    runtime.project(frame, { horizonMs: 10000, maxRows: 30 }).rows;
  const approaching = advance(initial, 486700);
  expect(
    project(approaching).find(({ eventId }) => eventId.endsWith("wolves-reign-circles-2831"))
      ?.remainingMs,
  ).toBe(2400);
  const nominal = advance(approaching, 487700);
  expect(
    project(nominal).find(({ eventId }) => eventId.endsWith("wolves-reign-circles-2831"))
      ?.remainingMs,
  ).toBe(1400);
  const repeated = advance(nominal, 488000, "Ability", {
    id: "A910",
    source: "Howling Blade",
  });
  expect(
    project(repeated).find(({ eventId }) => eventId.endsWith("wolves-reign-circles-2831"))
      ?.remainingMs,
  ).toBe(1400);
});
