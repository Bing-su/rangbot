import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/r9n.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { authoredSignal } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime as runtime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authored);
const parsed = parseTimeline({ path: "r9n.txt", source });
const rows = parsed.rows.filter((row) => row.kind === "event");
const start = () =>
  advance(runtime.create(document), 0, "InCombat", { inGameCombat: "1", isGameEntering: "1" });

const offsets = new Map([
  ["coffinmaker", 110700],
  ["return", 294100],
  ["final-cycle", 483000],
]);

it("preserves every visible source row, duration and synchronization window", () => {
  expect(parsed.diagnostics).toEqual([]);
  expect(
    timelinePlan.definitions(document).map((event) => {
      const offset = offsets.get(event.id.split("/")[1] ?? "") ?? 0;
      return {
        name: event.name,
        atMs: event.atMs + offset,
        durationMs: event.durationMs,
        syncs: event.syncs.map((signal) => ({
          ...authoredSignal(signal),
          atMs: (signal.atMs ?? 0) + offset,
        })),
      };
    }),
  ).toEqual(
    rows
      .filter((row) => row.visible && row.jump === undefined)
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

const signal = (
  frame: ReturnType<typeof runtime.create>,
  atMs: number,
  kind: string,
  id: string,
  actor = "Vamp Fatale",
) => advance(frame, atMs, kind, { id, source: actor });
const remaining = (frame: ReturnType<typeof runtime.create>, suffix: string) =>
  runtime
    .project(frame, { horizonMs: 30000, maxRows: 60 })
    .rows.find(({ eventId }) => eventId.endsWith(suffix))?.remainingMs;

it("forecasts the Coffinmaker loop and exits at the observed Screech", () => {
  const opening = start();
  expect(signal(opening, 55000, "StartsUsing", "B333").phaseId).toBe("fight/opening");
  const approaching = advance(opening, 120700);
  expect(remaining(approaching, "coffinfiller-1152")).toBe(5500);
  const nominal = advance(approaching, 121700);
  expect(remaining(nominal, "coffinfiller-1152")).toBe(4500);
  const loop = signal(nominal, 122100, "StartsUsing", "B338", "Coffinmaker");
  expect(loop.phaseId).toBe("fight/coffinmaker");
  expect(remaining(loop, "coffinfiller-1152")).toBe(4500);
  const returned = signal(loop, 127000, "StartsUsing", "B333");
  expect(returned.phaseId).toBe("fight/return");
  expect(remaining(returned, "sadistic-screech-3000")).toBe(5900);
});

it("forecasts the final cycle repeat and corrects on its center move", () => {
  const returned = signal(start(), 127000, "StartsUsing", "B333");
  const approaching = advance(returned, 501100);
  expect(remaining(approaching, "half-moon-4911")).toBe(9100);
  const nominal = advance(approaching, 502100);
  expect(remaining(nominal, "half-moon-4911")).toBe(8100);
  const repeated = signal(nominal, 502400, "Ability", "B332");
  expect(repeated.phaseId).toBe("fight/final-cycle");
  expect(remaining(repeated, "half-moon-4911")).toBe(8100);
});

it.each([
  ["B35B", "opening", "middle-551", 5200],
  ["B342", "return", "pulping-pulse-3393", 6000],
] as const)("recovers directly on %s", (id, step, next, delay) => {
  const frame = signal(runtime.create(document), 1000, "Ability", id);
  expect(frame.phaseId).toBe(`fight/${step}`);
  expect(remaining(frame, next)).toBe(delay);
});
