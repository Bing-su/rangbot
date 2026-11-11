import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/r3n.txt?raw";
import { registry } from "$src/content/registry";
import { session } from "$src/engine/session/session";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime as runtime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authored);
const registration = registry.find(({ id }) => id === "dt-raid-r3n");
if (registration === undefined) {
  throw new Error("Missing R3N registration");
}
const parsed = parseTimeline({ path: "r3n.txt", source });
const rows = parsed.rows.filter((row) => row.kind === "event");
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

it("preserves source events, duration bars and exact synchronization without activating commented signals", () => {
  expect(parsed.diagnostics).toEqual([]);
  const expected = rows
    .filter((row) => row.visible && row.atMs < 434800)
    .map((row) => ({
      name: row.name,
      atMs: row.atMs,
      durationMs: row.durationMs,
      syncs:
        row.signal === undefined
          ? []
          : [
              {
                kind: row.signal.kind,
                fields: row.signal.fields,
                atMs: row.atMs,
                beforeMs: row.beforeMs,
                afterMs: row.afterMs,
              },
            ],
    }));
  expect(
    timelinePlan.definitions(document).map((event) => {
      const offset = event.id.includes("/loop/") ? 252600 : 0;
      return {
        name: event.name,
        atMs: event.atMs + offset,
        durationMs: event.durationMs,
        syncs: event.syncs.map((signal) => ({
          kind: signal.kind,
          atMs: (signal.atMs ?? 0) + offset,
          beforeMs: signal.beforeMs,
          afterMs: signal.afterMs,
          fields: Object.fromEntries(
            Object.entries(signal.fields).map(([key, value]) => [key, value.values]),
          ),
        })),
      };
    }),
  ).toEqual(expected);
  expect(rows.find((row) => row.atMs === 434800)?.signal).toEqual(
    rows.find((row) => row.atMs === 255200)?.signal,
  );
});
it.each(["Brute Bomber", "브루트 봄버"])("corrects the hidden opening sync for %s", (name) => {
  const timeline = session.create(registration.encounter).encounter.timeline;
  if (timeline === undefined) {
    throw new Error("Missing compiled R3N timeline");
  }
  const opening = advance(runtime.create(timelineDocument.read(timeline)), 0, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });
  const frame = advance(opening, 13500, "StartsUsing", { id: "93D6", source: name });
  const projection = runtime.project(frame, { horizonMs: 15000, maxRows: 20 });
  expect(
    projection.rows.find((row) => row.eventId.endsWith("/brutal-impact-x4-177"))?.remainingMs,
  ).toBe(4700);
  expect(projection.rows.some((row) => row.eventId.includes("/sync-"))).toBe(false);
});
it.each([
  [-2501, 9501],
  [-2500, 7000],
  [0, 7000],
  [2499, 7000],
  [2500, 4500],
])("keeps the loop head's closed lower/open upper window at %s ms", (shift, remainingMs) => {
  const frame = advance(start(), 434800 + shift, "Ability", { id: "93AB", source: "Brute Bomber" });
  const projection = runtime.project(frame, { horizonMs: 20000, maxRows: 100 });
  expect(frame.timelineError).toBeUndefined();
  expect(
    projection.rows.find((row) => row.eventId.endsWith("/infernal-spin-cast-2622"))?.remainingMs,
  ).toBe(remainingMs);
  expect(new Set(projection.rows.map((row) => row.occurrenceId)).size).toBe(projection.rows.length);
});
it("projects repeated Infernal Spin and clears the schedule on a wipe", () => {
  const projection = runtime.project(start(), { horizonMs: 650000, maxRows: 200 });
  expect(projection.truncated).toBe(false);
  expect(
    projection.rows
      .filter((row) => row.eventId.endsWith("/infernal-spin-cast-2622"))
      .map((row) => row.remainingMs),
  ).toEqual([262200, 441800, 621400]);
  const wiped = advance(start(), 300000, "ActorControl", { command: "4000000F" });
  expect(runtime.project(wiped, { horizonMs: 20000, maxRows: 20 }).rows).toEqual([]);
  const restarted = advance(wiped, 301000, "InCombat", { inGameCombat: "1", isGameEntering: "1" });
  expect(runtime.project(restarted, { horizonMs: 20000, maxRows: 20 }).rows[0]?.remainingMs).toBe(
    17700,
  );
});

it("recovers at Doping without replaying earlier cues or restarting active execution", () => {
  const fields = { id: "93BE", source: "Brute Bomber" };
  const recovered = advance(runtime.create(document), 10000, "Ability", fields);
  const rowsAfter = runtime.project(recovered, { horizonMs: 45000, maxRows: 100 }).rows;
  expect(
    rowsAfter.find((row) => row.eventId.endsWith("/lariat-combo-cast-2037"))?.remainingMs,
  ).toBe(38000);
  expect(rowsAfter.some((row) => row.eventId.endsWith("/brutal-impact-x4-177"))).toBe(false);
  expect(advance(recovered, 10001, "Ability", fields).serial).toBe(recovered.serial);
  const active = advance(start(), 300000);
  const repeated = advance(active, 300001, "Ability", fields);
  expect(repeated.serial).toBe(active.serial);
  expect(repeated.clocks).toEqual(active.clocks);
});
it.each(["93D6", "93B2", "93B6", "9B42", "9ADC"])(
  "does not infer a position from recurring ability %s",
  (id) => {
    expect(
      advance(runtime.create(document), 10000, "Ability", { id, source: "Brute Bomber" }).running,
    ).toBe(false);
  },
);
