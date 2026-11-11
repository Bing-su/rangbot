import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/r4s.txt?raw";
import { registry } from "$src/content/registry";
import { session } from "$src/engine/session/session";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime as runtime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authored);
const parsed = parseTimeline({ path: "r4s.txt", source });
const rows = parsed.rows.filter((row) => row.kind === "event");
function signature(signal: ReturnType<typeof timelinePlan.definitions>[number]["syncs"][number]) {
  return {
    kind: signal.kind,
    atMs: signal.atMs,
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

it("preserves every visible source row, duration and synchronization window", () => {
  expect(parsed.diagnostics).toEqual([]);
  expect(
    timelinePlan.definitions(document).map((event) => ({
      name: event.name,
      atMs: event.atMs,
      durationMs: event.durationMs,
      syncs: event.syncs.map(signature),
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
  expect(document.phases[0]?.syncs.map((sync) => signature(sync.signal))).toEqual(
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
  ["Ability", "98D3", 313700, "fulminous-field-1-3239", 10200],
  ["StartsUsing", "95F2", 403100, "cross-tail-switch-x10-4081", 5000],
] as const)(
  "recovers from %s %s and projects the same future as full-start",
  (kind, id, offset, nextId, delay) => {
    const fields = { id, source: "Wicked Thunder" };
    const recovered = advance(runtime.create(document), offset, kind, fields);
    const full = advance(start(), offset, kind, fields);
    const projection = runtime.project(recovered, { horizonMs: 500000, maxRows: 200 });
    expect(projection.rows.find((row) => row.eventId.endsWith(`/${nextId}`))?.remainingMs).toBe(
      delay,
    );
    const forecast = (frame: typeof recovered) =>
      runtime
        .project(frame, { horizonMs: 500000, maxRows: 200 })
        .rows.filter((row) => row.remainingMs > 0)
        .map(({ eventId, remainingMs, durationMs }) => ({ eventId, remainingMs, durationMs }));
    expect(forecast(recovered)).toEqual(forecast(full));
    expect(advance(recovered, offset + 1, kind, fields).serial).toBe(recovered.serial);
  },
);
it.each(["95EF", "95C5", "95D6", "962F", "9614"])(
  "does not guess a cold-start origin from %s",
  (id) => {
    expect(
      advance(runtime.create(document), 1000, "Ability", { id, source: "Wicked Thunder" }).running,
    ).toBe(false);
  },
);
it.each(["Wicked Thunder", "위키드 선더"])(
  "recovers with literal localized boss name %s",
  (sourceName) => {
    const entry = registry.find(({ id }) => id === "dt-raid-r4s");
    if (entry === undefined) {
      throw new Error("Missing R4S");
    }
    const timeline = session.create(entry.encounter).encounter.timeline;
    if (timeline === undefined) {
      throw new Error("Missing R4S timeline");
    }
    const frame = advance(runtime.create(timelineDocument.read(timeline)), 1000, "StartsUsing", {
      id: "95F2",
      source: sourceName,
    });
    expect(runtime.project(frame, { horizonMs: 6000, maxRows: 20 }).rows.at(-1)?.remainingMs).toBe(
      5000,
    );
  },
);
it("projects through enrage and clears forecasts on wipe", () => {
  const frame = start();
  const projection = runtime.project(frame, { horizonMs: 810000, maxRows: 200 });
  expect(projection.truncated).toBe(false);
  expect(projection.rows.at(-1)?.remainingMs).toBe(804500);
  const wiped = advance(frame, 1000, "ActorControl", { command: "4000000F" });
  expect(runtime.project(wiped, { horizonMs: 810000, maxRows: 200 }).rows).toEqual([]);
  const restarted = advance(wiped, 2000, "InCombat", { inGameCombat: "1", isGameEntering: "1" });
  expect(runtime.project(restarted, { horizonMs: 20000, maxRows: 20 }).rows[0]?.remainingMs).toBe(
    15600,
  );
});
