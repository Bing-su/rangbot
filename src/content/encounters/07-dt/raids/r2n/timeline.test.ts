import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/r2n.txt?raw";
import { registry } from "$src/content/registry";
import { resolveTimelineTranslations } from "$src/content/timeline-translations";
import { content } from "$src/engine/content";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime as runtime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authored);
const registration = registry.find(({ id }) => id === "dt-raid-r2n");
if (registration === undefined) {
  throw new Error("Missing R2N registration");
}
const parsed = parseTimeline({ path: "r2n.txt", source });
const rows = parsed.rows.filter((row) => row.kind === "event");
const definitions = timelinePlan.definitions(document);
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

it("preserves source rows, durations and synchronization including the terminal loop alias", () => {
  expect(parsed.diagnostics).toEqual([]);
  const expected = rows
    .filter((row) => row.visible && row.atMs < 510200)
    .map((row) => ({
      name: row.name,
      atMs: row.atMs,
      durationMs: row.durationMs,
      syncs:
        row.signal === undefined
          ? []
          : [{ ...row.signal, atMs: row.atMs, beforeMs: row.beforeMs, afterMs: row.afterMs }],
    }));
  expect(
    definitions.map((event) => {
      const offset = event.id.includes("/loop/") ? 297100 : 0;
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
  const head = rows.find((row) => row.atMs === 299700);
  const terminal = rows.find((row) => row.atMs === 510200);
  expect(terminal?.signal).toEqual(head?.signal);
  expect(terminal?.jump).toEqual({ kind: "forcejump", target: "loop" });
});

it.each(["Honey B. Lovely", "허니 B. 러블리"])(
  "keeps hidden cast synchronization for %s without placeholder rows",
  (name) => {
    const translated = timelineDocument.read(
      resolveTimelineTranslations(authored, [
        content.readCatalog(registration.catalogs.en),
        content.readCatalog(registration.catalogs.ko),
      ]),
    );
    const opening = advance(runtime.create(translated), 0, "InCombat", {
      inGameCombat: "1",
      isGameEntering: "1",
    });
    const frame = advance(opening, 6100, "StartsUsing", { id: "9164", source: name });
    const projection = runtime.project(frame, { horizonMs: 10000, maxRows: 20 });
    expect(
      projection.rows.find((row) => row.eventId.endsWith("/call-me-honey-106"))?.remainingMs,
    ).toBe(5000);
    expect(projection.rows.some((row) => row.eventId.includes("/sync-"))).toBe(false);
  },
);

it.each([
  [-2501, 13201],
  [-2500, 10700],
  [0, 10700],
  [2499, 10700],
  [2500, 8200],
])("uses a closed lower and open upper repeat sync window at %s ms", (shift, remainingMs) => {
  const frame = advance(start(), 510200 + shift, "Ability", {
    id: "9163",
    source: "Honey B. Lovely",
  });
  const projection = runtime.project(frame, { horizonMs: 25000, maxRows: 100 });
  expect(frame.timelineError).toBeUndefined();
  expect(projection.truncated).toBe(false);
  expect(
    projection.rows
      .filter((row) => row.eventId.includes("/honey-b-live-"))
      .map((row) => row.remainingMs),
  ).toEqual([remainingMs]);
  expect(new Set(projection.rows.map((row) => row.occurrenceId)).size).toBe(projection.rows.length);
});

it("projects later loops without observations and starts a fresh schedule after a wipe", () => {
  const projection = runtime.project(start(), { horizonMs: 750000, maxRows: 200 });
  expect(
    projection.rows
      .filter((row) => row.eventId.includes("/honey-b-live-"))
      .map((row) => row.remainingMs),
  ).toEqual([70100, 310400, 520900, 731400]);
  const wiped = advance(start(), 400000, "ActorControl", { command: "4000000F" });
  expect(runtime.project(wiped, { horizonMs: 30000, maxRows: 20 }).rows).toEqual([]);
  const restarted = advance(wiped, 410000, "InCombat", { inGameCombat: "1", isGameEntering: "1" });
  expect(runtime.project(restarted, { horizonMs: 20000, maxRows: 20 }).rows[0]?.remainingMs).toBe(
    10600,
  );
});

it.each(["9A7E", "917B", "917D", "9B8D"])(
  "does not guess a position from recurring ability %s",
  (id) => {
    const frame = advance(runtime.create(document), 10000, "Ability", {
      id,
      source: "Honey B. Lovely",
    });
    expect(frame.running).toBe(false);
  },
);

it("recovers at Heartsore without replaying the opening or restarting an active step", () => {
  const fields = { id: "917A", source: "Honey B. Lovely" };
  const recovered = advance(runtime.create(document), 10000, "Ability", fields);
  const projection = runtime.project(recovered, { horizonMs: 15000, maxRows: 20 });
  expect(projection.rows.find((row) => row.eventId.endsWith("/fracture-971"))?.remainingMs).toBe(
    9000,
  );
  expect(projection.rows.some((row) => row.eventId.endsWith("/call-me-honey-106"))).toBe(false);
  expect(advance(recovered, 10001, "Ability", fields).serial).toBe(recovered.serial);
  const active = advance(start(), 200000);
  const repeated = advance(active, 200001, "Ability", fields);
  expect(repeated.serial).toBe(active.serial);
  expect(repeated.clocks).toEqual(active.clocks);
});

it("uses the literal dot in boss names", () => {
  const frame = advance(start(), 6100, "StartsUsing", { id: "9164", source: "Honey BX Lovely" });
  const next = runtime.project(frame, { horizonMs: 10000, maxRows: 20 });
  expect(next.rows.find((row) => row.eventId.endsWith("/call-me-honey-106"))?.remainingMs).toBe(
    4500,
  );
});
