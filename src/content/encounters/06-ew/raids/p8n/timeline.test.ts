import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p8n.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);
const parsed = parseTimeline({ path: "p8n.txt", source });

it.each([
  ["first-reflections/opening", 0, 163300],
  ["first-reflections/opening/reflection/quadruped", 168500, 463300],
  ["first-reflections/opening/reflection/gorgon", 468500, 643700],
  ["second-reflections/torches", 643700, 806500],
  ["second-reflections/torches/reflection/quadruped", 811700, 851700],
  ["second-reflections/sunforge/reflection/quadruped", 811700, 851700],
  ["second-reflections/quadruped-first", 851700, 1106500],
  ["second-reflections/torches/reflection/gorgon", 1111700, 1135600],
  ["second-reflections/sunforge/reflection/gorgon", 1111700, 1135600],
  ["second-reflections/gorgon-first", 1135600, 1317900],
  ["second-reflections/sunforge", 1317900, Infinity],
] as const)("preserves the %s rows on their local clock", (id, origin, end) => {
  expect(parsed.diagnostics).toEqual([]);
  const step = document.phases.find((phase) => phase.id === id);
  if (step === undefined) {
    throw new Error(`Missing P8N step ${id}`);
  }
  const syncs = new Set<string>();
  const rows = parsed.rows
    .filter((row) => row.kind === "event")
    .filter((row) => row.atMs >= origin && row.atMs < end && row.jump?.target !== 0)
    .filter((row) => {
      if (row.name.endsWith("?") || (id.includes("/reflection/") && row.atMs === origin)) {
        return false;
      }
      if (row.visible || row.signal === undefined) {
        return true;
      }
      const sync = JSON.stringify([row.atMs, row.signal, row.beforeMs, row.afterMs]);
      const first = !syncs.has(sync);
      syncs.add(sync);
      return first;
    })
    .flatMap((row) =>
      (origin > 0 && row.atMs === origin) || row.jump !== undefined
        ? [{ ...row, signal: undefined }]
        : [row],
    );
  scheduleMatches(rows, step, origin);
});

function observe(frame: ReturnType<typeof timelineRuntime.create>, atMs: number, id: string) {
  return advance(frame, atMs, "Ability", { id, source: "Hephaistos" });
}

function expectReflectionOptions(frame: ReturnType<typeof timelineRuntime.create>) {
  const projection = timelineRuntime.project(frame, { horizonMs: 100000, maxRows: 100 });
  expect(projection.rows.some(({ eventId }) => eventId.includes("/reflection/"))).toBe(false);
  expect(projection.alternatives.map(({ optionId }) => optionId)).toEqual([
    `${frame.phaseId}/reflection/quadruped`,
    `${frame.phaseId}/reflection/gorgon`,
  ]);
  expect(projection.alternatives[0]?.rows[0]?.eventId).toContain("quadrupedal-crush");
  expect(projection.alternatives[1]?.rows[0]?.eventId).toContain("into-the-shadows");
  expect(projection.alternatives.flatMap(({ rows }) => rows)).toEqual(
    expect.arrayContaining([expect.objectContaining({ route: "unresolved" })]),
  );
}

it.each([
  ["794B", "794B", 248700, 522900],
  ["794B", "794C", 248700, 522900],
  ["794C", "794B", 243700, 517900],
  ["794C", "794C", 243700, 517900],
] as const)(
  "merges orders %s / %s through Torches and Sunforge, then repeats",
  (firstId, secondId, torchAt, sunforgeAt) => {
    const pull = advance(timelineRuntime.create(document), 0, "InCombat", {
      inGameCombat: "1",
      isGameEntering: "1",
    });
    expectReflectionOptions(pull);
    const first = observe(pull, 68500, firstId);
    const firstOption = firstId === "794B" ? "quadruped" : "gorgon";
    expect(first.phaseId).toBe(`first-reflections/opening/reflection/${firstOption}`);
    expect(timelineRuntime.project(first, { horizonMs: 12000, maxRows: 10 }).alternatives).toEqual(
      [],
    );
    const torches = observe(first, torchAt, "78F7");
    expect(torches.phaseId).toBe("second-reflections/torches");
    expect(timelineRuntime.project(torches, { horizonMs: 15000, maxRows: 10 }).rows).toContainEqual(
      expect.objectContaining({
        eventId: "second-reflections/torches/torch-flame-6577",
        remainingMs: 14000,
      }),
    );
    expectReflectionOptions(torches);
    const secondOption = secondId === "794B" ? "quadruped" : "gorgon";
    const second = observe(torches, torchAt + 68000, secondId);
    expect(second.phaseId).toBe(`second-reflections/torches/reflection/${secondOption}`);
    const sunforge = observe(second, sunforgeAt, "78ED");
    expect(sunforge.phaseId).toBe("second-reflections/sunforge");
    expect(timelineRuntime.project(sunforge, { horizonMs: 2000, maxRows: 10 }).rows).toContainEqual(
      expect.objectContaining({
        eventId: "second-reflections/sunforge/scorching-fang-sun-s-pinion-13189",
        remainingMs: 1000,
      }),
    );
    expectReflectionOptions(sunforge);
    const repeat = observe(sunforge, sunforgeAt + 48100, firstId);
    expect(repeat.phaseId).toBe(`second-reflections/sunforge/reflection/${firstOption}`);
  },
);

it("leaves the reflection order unresolved when neither transformation is observed", () => {
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });
  const afterWindow = advance(pull, 118500);
  expect(afterWindow.phaseId).toBe("first-reflections/opening");
  const projection = timelineRuntime.project(afterWindow, { horizonMs: 30000, maxRows: 10 });
  expect(projection.rows).toEqual([]);
  expect(projection.alternatives.map(({ state }) => state)).toEqual(["unresolved", "unresolved"]);
});
