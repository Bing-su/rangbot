import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/r6n.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { authoredSignal } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime as runtime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authored);
const parsed = parseTimeline({ path: "r6n.txt", source });
const rows = parsed.rows.filter((row) => row.kind === "event");
const offsetSignature = (signal: Parameters<typeof authoredSignal>[0], offset = 0) => ({
  ...authoredSignal(signal),
  atMs: (signal.atMs ?? 0) + offset,
});
const start = () =>
  advance(runtime.create(document), 0, "InCombat", { inGameCombat: "1", isGameEntering: "1" });

it("preserves every visible source row, duration and synchronization window", () => {
  expect(parsed.diagnostics).toEqual([]);
  expect(
    timelinePlan.definitions(document).map((event) => {
      let offset = 0;
      if (event.id.startsWith("fight/desert/")) {
        offset = 122800;
      }
      if (event.id.startsWith("fight/river/")) {
        offset = 308100;
      }
      return {
        name: event.name,
        atMs: event.atMs + offset,
        durationMs: event.durationMs,
        syncs: event.syncs.map((sync) => offsetSignature(sync, offset)),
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
  expect(document.phases[0]?.syncs.map((sync) => offsetSignature(sync.signal))).toEqual(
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
const sugarscape = (
  frame: ReturnType<typeof runtime.create>,
  atMs: number,
  kind: string,
  id: string,
) => advance(frame, atMs, kind, { id, source: "Sugar Riot" });
const forecast = (frame: ReturnType<typeof runtime.create>) =>
  runtime
    .project(frame, { horizonMs: 30000, maxRows: 40 })
    .rows.map(({ eventId, remainingMs }) => ({
      eventId,
      remainingMs,
    }));

it.each([
  ["A668", 123500, "desert", 20400],
  ["A663", 308100, "river", 22100],
] as const)("recovers at %s with the same future as a full pull", (id, atMs, step, nextMs) => {
  const full = sugarscape(start(), atMs, "Ability", id);
  const recovered = sugarscape(runtime.create(document), atMs, "Ability", id);
  expect(recovered.phaseId).toBe(`fight/${step}`);
  expect(forecast(recovered)).toEqual(forecast(full));
  expect(forecast(recovered).find(({ remainingMs }) => remainingMs > 0)?.remainingMs).toBe(nextMs);
});

it("restarts the river clock on the observed repeat and clears it on wipe", () => {
  const river = advance(start(), 308100);
  const repeated = sugarscape(river, 491000, "Ability", "A663");
  expect(repeated.phaseId).toBe("fight/river");
  expect(forecast(repeated).find(({ remainingMs }) => remainingMs > 0)?.remainingMs).toBe(22100);
  const wiped = advance(repeated, 492000, "ActorControl", { command: "4000000F" });
  expect(forecast(wiped)).toEqual([]);
});

it("forecasts the river repeat and lets the late desert cast select its source branch", () => {
  const river = advance(start(), 308100);
  expect(sugarscape(river, 320000, "StartsUsing", "A668").phaseId).toBe("fight/river");
  const approaching = advance(river, 489700);
  expect(
    forecast(approaching).find(({ eventId }) => eventId.endsWith("sugarscape-3081")),
  ).toMatchObject({
    remainingMs: 800,
  });
  const repeated = advance(approaching, 490500);
  expect(repeated.phaseId).toBe("fight/river");
  expect(forecast(repeated).find(({ remainingMs }) => remainingMs > 0)?.remainingMs).toBe(22100);
  expect(sugarscape(repeated, 491000, "StartsUsing", "A668").phaseId).toBe("fight/river");
  const desert = sugarscape(river, 489800, "StartsUsing", "A668");
  expect(desert.phaseId).toBe("fight/desert");
  expect(forecast(desert)[0]).toMatchObject({
    eventId: "fight/desert/sugarscape-1235",
    remainingMs: 700,
  });
});
