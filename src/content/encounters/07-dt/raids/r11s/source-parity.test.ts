import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import sourceTimeline from "$project/tests/fixtures/cactbot/r11s.txt?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect, it, vi } from "vite-plus/test";

import authoredTimeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authoredTimeline);
const definitions = timelinePlan.definitions(document);
const parsed = parseTimeline({ path: "r11s.txt", source: sourceTimeline });
const rows = parsed.rows.filter((row) => row.kind === "event");
const sections = [
  ["fight/opening", 0, 1, 15700],
  ["fight/opening/raw-steel/axe", 115700, 115700, 179800],
  ["fight/opening/raw-steel/scythe", 715700, 715700, 779800],
  ["fight/comets-after-axe", 182300, 183900, 183900],
  ["fight/comets-after-scythe", 782300, 783900, 783900],
  ["fight/comets-after-axe/comet-order/comet", 284900, 284900, 317199],
  ["fight/comets-after-axe/comet-order/crushing", 484900, 484900, 517199],
  ["fight/comets-after-scythe/comet-order/comet", 884900, 884900, 917199],
  ["fight/comets-after-scythe/comet-order/crushing", 1084900, 1084900, 1117199],
  ["fight/dance-after-axe", 517200, 517200, 573900],
  ["fight/dance-after-scythe", 1117200, 1117200, 1173900],
  ["fight/charybdistopia-onward", 1173900, 1173900, 1659800],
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
                beforeMs: row.beforeMs,
                afterMs: row.afterMs,
              },
            ],
    }));
  const owned = definitions.filter((event) => {
    const prefix = `${phaseId}/`;
    return (
      event.id.startsWith(prefix) &&
      !event.id.slice(prefix.length).includes("/") &&
      !event.id.endsWith("/comets-second-puddle") &&
      !event.id.endsWith("/comets-third-puddle")
    );
  });
  expect(
    owned.map((event) => ({
      name: event.name,
      atMs: event.atMs,
      durationMs: event.durationMs,
      syncs: event.syncs.map(signature),
    })),
  ).toEqual(expected);
  const hidden = rows.filter(
    (row) =>
      !row.visible &&
      row.signal !== undefined &&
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
      beforeMs: row.beforeMs,
      afterMs: row.afterMs,
    })),
  );
});

it.each([
  ["axe", 184900],
  ["scythe", 784900],
] as const)("keeps the %s pre-branch puddles in both real alternatives", (weapon, base) => {
  const expected = rows
    .filter((row) => row.visible && (row.atMs === base + 1000 || row.atMs === base + 3000))
    .map((row) => ({
      name: row.name,
      atMs: row.atMs - base,
      durationMs: row.durationMs,
      syncs: [],
    }));
  for (const branch of ["comet", "crushing"]) {
    const prefix = `fight/comets-after-${weapon}/comet-order/${branch}/comets-`;
    expect(
      definitions
        .filter((event) => event.id.startsWith(prefix))
        .map((event) => ({
          name: event.name,
          atMs: event.atMs,
          durationMs: event.durationMs,
          syncs: event.syncs,
        })),
    ).toEqual(expected);
  }
});

it("accounts for every authored row and parses the pinned source without diagnostics", () => {
  expect(parsed.diagnostics).toEqual([]);
  const owners = new Set<string>(sections.map(([id]) => id));
  expect(
    definitions.every((event) => owners.has(event.id.slice(0, event.id.lastIndexOf("/")))),
  ).toBe(true);
  expect(definitions).toHaveLength(284);
});

it("excludes only the source preview copies from the actual section comparisons", () => {
  const outside = rows.filter(
    (row) => !sections.some(([, , start, end]) => row.atMs >= start && row.atMs <= end),
  );
  expect(outside.filter((row) => row.visible).map((row) => [row.atMs, row.name])).toEqual([
    [17700, "Raw Steel Trophy (Scythe/Axe)"],
    [24000, "Raw Steel (Axe)?"],
    [25100, "Heavy Hitter (Scythe)/Impact x6 (Axe)"],
    [25100, "Raw Steel x2 (Scythe)?"],
    [33100, "--middle--"],
    [38400, "Trophy Weapons"],
    [185900, "Cometite 2"],
    [187900, "Cometite 3"],
    [189900, "Comet/Crushing Comet?"],
    [192700, "Assault Evolved"],
    [192900, "--jump 1--"],
    [194800, "Weapon 1"],
    [194900, "Assault Evolved 1"],
    [785900, "Cometite 2"],
    [787900, "Cometite 3"],
    [789900, "Comet/Crushing Comet?"],
    [792700, "Assault Evolved"],
    [792900, "--jump 1--"],
    [794800, "Weapon 1"],
    [794900, "Assault Evolved 1"],
  ]);
  expect(
    outside.filter(
      (row) =>
        !row.visible &&
        row.signal !== undefined &&
        row.signal.kind !== "InCombat" &&
        row.jump === undefined,
    ),
  ).toEqual([]);
});
