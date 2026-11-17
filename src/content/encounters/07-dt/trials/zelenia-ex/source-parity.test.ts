import { type TimelineEvent, parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import upstream from "$project/tests/fixtures/cactbot/zelenia-ex.txt?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const parsed = parseTimeline({ path: "zelenia-ex.txt", source: upstream });
const rows = parsed.rows.filter((row) => row.kind === "event");
const document = timelineDocument.read(authored);
const definitions = timelinePlan.definitions(document);

type Sync = (typeof definitions)[number]["syncs"][number];

function signature(sync: Sync) {
  return {
    kind: sync.kind,
    atMs: sync.atMs,
    beforeMs: sync.beforeMs,
    afterMs: sync.afterMs,
    fields: Object.fromEntries(
      Object.entries(sync.fields).map(([key, field]) => [key, field.values]),
    ),
  };
}

function sourceSync(row: TimelineEvent, base: number) {
  if (row.signal === undefined) {
    return [];
  }
  return [
    {
      ...row.signal,
      fields: Object.fromEntries(
        Object.entries(row.signal.fields).map(([key, values]) => [
          key,
          key === "id" ? values.flatMap((value) => value.split("|")) : values,
        ]),
      ),
      atMs: row.atMs - base,
      beforeMs: row.beforeMs,
      afterMs: row.afterMs,
    },
  ];
}

it("preserves the fixed schedule and sync windows", () => {
  expect(parsed.diagnostics).toEqual([]);
  expect(definitions.filter((event) => event.visible)).toHaveLength(123);
  const source = rows;
  expect(source.find(({ name }) => name === "--Reset--")?.signal).toMatchObject({
    kind: "ActorControl",
    fields: { command: ["4000000F"] },
  });
  const base = 0;
  const owner = "fight/main";
  const phase = document.phases.find((candidate) => candidate.id === owner);
  if (phase === undefined) {
    throw new Error("Missing step " + owner);
  }
  expect(
    phase.events.map((event) => ({
      name: event.name,
      atMs: event.atMs,
      durationMs: event.durationMs,
      syncs: event.syncs.map(signature),
    })),
  ).toEqual(
    source
      .filter((row) => row.visible)
      .map((row) => ({
        name: row.name,
        atMs: row.atMs - base,
        durationMs: row.durationMs,
        syncs: sourceSync(row, base),
      })),
  );
  expect(phase.syncs.map(({ signal }) => signature(signal))).toEqual(
    source
      .filter((row) => !row.visible && row.signal?.kind !== "ActorControl")
      .flatMap((row) => sourceSync(row, base)),
  );
});
