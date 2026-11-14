import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import sourceTimeline from "$project/tests/fixtures/cactbot/jeuno-first-walk.txt?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect, it, vi } from "vite-plus/test";

import authoredTimeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authoredTimeline);
const definitions = timelinePlan.definitions(document);
const parsed = parseTimeline({ path: "jeuno-first-walk.txt", source: sourceTimeline });
const rows = parsed.rows.filter((row) => row.kind === "event");
const sections = [
  ["prishe/arena", 10000000, 10000000, 10217399],
  ["prishe/banishga", 11000000, 11000000, 11157799],
  ["prishe/banish-storm", 12000000, 12000000, 12110199],
  ["prishe/banishga-iv", 13000000, 13000000, 13115699],
  ["fafnir/arena", 20000000, 20000000, 20268699],
  ["fafnir/rotation", 20268700, 20268700, 20440999],
  ["ark-angels/arena", 30000000, 30000000, 30325699],
  ["ark-angels/rotation", 30325700, 30325700, 30577599],
  ["shadow-lord/arena", 40000000, 40000000, 40256699],
  ["shadow-lord/rotation", 40256700, 40256700, 40564099],
] as const;

function signature(signal: (typeof definitions)[number]["syncs"][number]) {
  return {
    kind: signal.kind,
    atMs: signal.atMs,
    beforeMs: signal.beforeMs,
    afterMs: signal.afterMs,
    fields: Object.fromEntries(
      Object.entries(signal.fields).map(([key, pattern]) => [key, pattern.values]),
    ),
  };
}

// Opening recovery windows include the source's virtual boss offset; ordinary windows do not.
function localBefore(beforeMs: number, base: number) {
  return beforeMs >= 10000000 ? beforeMs - base : beforeMs;
}

it.each(sections)("preserves source rows and syncs in %s", (phaseId, base, start, end) => {
  const expected = rows
    .filter((row) => row.visible && row.atMs >= start && row.atMs <= end)
    .map((row) => ({
      name: row.name,
      atMs: row.atMs - base,
      durationMs: row.durationMs,
      syncs:
        row.signal === undefined
          ? []
          : [
              {
                ...row.signal,
                atMs: row.atMs - base,
                beforeMs: localBefore(row.beforeMs, base),
                afterMs: row.afterMs,
              },
            ],
    }));
  const prefix = `${phaseId}/`;
  const owned = definitions.filter(
    (event) => event.id.startsWith(prefix) && !event.id.slice(prefix.length).includes("/"),
  );
  expect(
    owned.map(({ name, atMs, durationMs, syncs }) => ({
      name,
      atMs,
      durationMs,
      syncs: syncs.map(signature),
    })),
  ).toEqual(expected);
  const hidden = rows.filter(
    (row) =>
      !row.visible &&
      row.signal !== undefined &&
      row.signal.kind !== "SystemLogMessage" &&
      row.jump === undefined &&
      row.atMs >= start &&
      row.atMs <= end,
  );
  expect(
    document.phases
      .find((phase) => phase.id === phaseId)
      ?.syncs.map((sync) => signature(sync.signal)),
  ).toEqual(
    hidden.map((row) => ({
      kind: row.signal?.kind,
      fields: row.signal?.fields,
      atMs: row.atMs - base,
      beforeMs: localBefore(row.beforeMs, base),
      afterMs: row.afterMs,
    })),
  );
});

it.each([
  ["fafnir/rotation", 20268700, 20441000],
  ["ark-angels/rotation", 30325700, 30577600],
  ["shadow-lord/rotation", 40256700, 40564100],
] as const)("preserves observed loop correction in %s", (phaseId, base, restart) => {
  const original = rows.find((row) => row.atMs === restart);
  const phase = document.phases.find((entry) => entry.id === phaseId);
  expect(phase?.enter.filter((signal) => signal.from === phaseId).map(signature)).toEqual([
    {
      ...original?.signal,
      atMs: restart - base,
      beforeMs: original?.beforeMs,
      afterMs: original?.afterMs,
    },
  ]);
});

it.each(sections.slice(0, 4))(
  "preserves all three branch selection windows in %s",
  (phaseId, base) => {
    for (const [option, target] of [
      ["banishga", "banishgaBlock"],
      ["banish-storm", "banishStormBlock"],
      ["banishga-iv", "banishgaIVBlock"],
    ]) {
      const original = rows.find(
        (row) => row.atMs >= base && row.atMs < base + 1000000 && row.jump?.target === target,
      );
      const actual = document.phases.find((phase) => phase.id === `${phaseId}/next/${option}`);
      expect(actual?.enter.map(signature)).toEqual([
        {
          ...original?.signal,
          atMs: (original?.atMs ?? 0) - base,
          beforeMs: 20000,
          afterMs: 20000,
        },
      ]);
    }
  },
);

it("accounts for every visible source row and authored row", () => {
  expect(parsed.diagnostics).toEqual([]);
  expect(rows.filter((row) => row.visible)).toHaveLength(344);
  const outside = rows.filter(
    (row) =>
      row.visible && !sections.some(([, , start, end]) => row.atMs >= start && row.atMs <= end),
  );
  expect(outside.filter((row) => row.jump?.kind === "jump")).toHaveLength(12);
  expect(
    outside.filter((row) => row.jump?.kind !== "jump").map((row) => [row.atMs, row.name]),
  ).toEqual([
    [20441000, "Horrid Roar (puddles)"],
    [30577600, "--MR jump--"],
  ]);
  expect(definitions).toHaveLength(342);
});
