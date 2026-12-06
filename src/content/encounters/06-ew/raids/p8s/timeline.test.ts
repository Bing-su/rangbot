import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p8s.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authored);
const combat = { inGameCombat: "1", isGameEntering: "1" };
const boss = "Hephaistos";

it("retains both full door-boss paths and the final boss schedule between their anchors", () => {
  const parsed = parseTimeline({ path: "p8s.txt", source });
  expect(parsed.diagnostics).toEqual([]);
  const events = parsed.rows
    .filter((row) => row.kind === "event")
    .filter((row) => row.jump === undefined);
  const sections = [
    { id: "door/opening", start: 0, end: 63900 },
    { id: "door/opening/reflection/snake-first", start: 163900, end: 600000 },
    { id: "door/opening/reflection/beast-first", start: 1163900, end: 1600000 },
    { id: "final/main", start: 5000000, end: Infinity },
  ];
  for (const { id, start, end } of sections) {
    const phase = document.phases.find((candidate) => candidate.id === id);
    if (phase === undefined) {
      throw new Error(`Missing Hephaistos phase ${id}`);
    }
    const rows = events.filter(({ atMs }) => atMs >= start && atMs < end);
    if (start === 0) {
      const reflection = events.find(
        ({ atMs, name }) => atMs === 63900 && name === "Reforged Reflection",
      );
      if (reflection === undefined) {
        throw new Error("Missing opening reflection forecast");
      }
      rows.push(reflection);
    }
    const [head, ...tail] = rows;
    const expected =
      start > 0 && head?.atMs === start ? [{ ...head, signal: undefined }, ...tail] : rows;
    scheduleMatches(expected, phase, start);
  }
});

it.each([
  { id: "794B", path: "beast-first", first: "footprint-11703", remainingMs: 6400 },
  { id: "794C", path: "snake-first", first: "snaking-kick-1712", remainingMs: 7300 },
])("uses the observed $path branch", ({ id, path, first, remainingMs }) => {
  const frame = advance(timelineRuntime.create(document), 1000, "Ability", {
    id: "7947",
    source: boss,
  });
  expect(frame.phaseId).toBe("door/opening");
  const branch = advance(frame, 64900, "Ability", { id, source: boss });
  expect(branch.phaseId).toBe(`door/opening/reflection/${path}`);
  const projected = timelineRuntime.project(branch, { horizonMs: 10000, maxRows: 10 });
  expect(projected.rows).toContainEqual(
    expect.objectContaining({
      eventId: `door/opening/reflection/${path}/${first}`,
      remainingMs,
    }),
  );
});

it("starts a checkpoint pull from Aioniopyr without showing the door boss", () => {
  const stage = advance(timelineRuntime.create(document), 1000, "InCombat", combat);
  expect(stage.phaseId).toBe("stage/pull");
  const final = advance(stage, 12000, "StartsUsing", { id: "79DF", source: boss });
  expect(final.phaseId).toBe("final/main");
  const projected = timelineRuntime.project(final, { horizonMs: 10000, maxRows: 10 });
  expect(projected.rows).toContainEqual(
    expect.objectContaining({ eventId: "final/main/aioniopyr-50160", remainingMs: 5000 }),
  );
});

it("does not confuse a late Aioniopyr with opening, and can join on the unique Limitless Desolation", () => {
  const waiting = timelineRuntime.create(document);
  expect(
    advance(waiting, 20000, "StartsUsing", { id: "79DF", source: boss }).phaseId,
  ).toBeUndefined();
  const final = advance(waiting, 25000, "Ability", { id: "75ED", source: boss });
  expect(final.phaseId).toBe("final/main");
  const projected = timelineRuntime.project(final, { horizonMs: 30000, maxRows: 30 });
  expect(projected.rows).toContainEqual(
    expect.objectContaining({ eventId: "final/main/aioniopyr-52132", remainingMs: 27900 }),
  );
});
