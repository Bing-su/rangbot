import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import sourceTimeline from "$project/tests/fixtures/cactbot/r9s.txt?raw";
import { registration } from "$project/tests/helpers/r9s";
import { verifyContent } from "$src/engine/authoring/verify-content";
import { content } from "$src/engine/content";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { sortBy } from "es-toolkit/compat";
import { expect, it, vi } from "vite-plus/test";

import authoredTimeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const document = timelineDocument.read(authoredTimeline);
const definitions = timelinePlan.definitions(document);
const byId = new Map(definitions.map((event) => [event.id, event]));
const parsed = parseTimeline({ path: "r9s.txt", source: sourceTimeline });
const sourceRows = parsed.rows.filter((row) => row.kind === "event");
type Frame = ReturnType<typeof timelineRuntime.create>;
const advance = (frame: Frame, atMs: number, kind?: string, fields: Record<string, string> = {}) =>
  timelineRuntime.step(frame, {
    kind: "advance",
    atMs,
    signals: kind === undefined ? [] : [{ kind, fields }],
  });
const started = () =>
  advance(timelineRuntime.create(document), 0, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });
const signature = (signal: (typeof definitions)[number]["syncs"][number]) => ({
  kind: signal.kind,
  atMs: signal.atMs,
  beforeMs: signal.beforeMs,
  afterMs: signal.afterMs,
  fields: Object.fromEntries(
    Object.entries(signal.fields).map(([key, pattern]) => [key, pattern.values]),
  ),
});

it.each([
  ["fight/opening/", 0, 1, 407099],
  ["fight/opening/ultrasonic-order/spread/", 507100, 507101, 515000],
  ["fight/opening/ultrasonic-order/amp/", 607100, 607101, 615000],
  ["fight/second-cell/", 521100, 521100, 523900],
  ["fight/second-cell/ultrasonic-order/spread/", 729400, 729401, 737300],
  ["fight/second-cell/ultrasonic-order/amp/", 829400, 829401, 837300],
  ["fight/ending/", 842400, 838401, 1002300],
] as const)(
  "preserves every actual source row, duration and exact sync in %s",
  (prefix, base, start, end) => {
    expect(parsed.diagnostics).toEqual([]);
    const expected = sourceRows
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
    const owned = definitions.filter(
      (event) => event.id.startsWith(prefix) && !event.id.slice(prefix.length).includes("/"),
    );
    expect(
      owned.map((event) => ({
        name: event.name,
        atMs: event.atMs,
        durationMs: event.durationMs,
        syncs: event.syncs.map(signature),
      })),
    ).toEqual(expected);
  },
);

it("preserves hidden syncs on each actual clock and maps jump selectors to choices", () => {
  expect(definitions).toHaveLength(135);
  expect(sourceRows.filter((row) => row.visible)).toHaveLength(167);
  for (const [stepId, base, start, end] of [
    ["fight/opening", 0, 1, 407099],
    ["fight/opening/ultrasonic-order/spread", 507100, 507101, 515000],
    ["fight/opening/ultrasonic-order/amp", 607100, 607101, 615000],
    ["fight/second-cell", 521100, 521100, 523900],
    ["fight/second-cell/ultrasonic-order/spread", 729400, 729401, 737300],
    ["fight/second-cell/ultrasonic-order/amp", 829400, 829401, 837300],
    ["fight/ending", 842400, 838401, 1002300],
  ] as const) {
    const expected = sourceRows
      .filter(
        (row) =>
          !row.visible &&
          row.signal !== undefined &&
          !row.jump &&
          row.atMs >= start &&
          row.atMs <= end,
      )
      .map((row) => ({
        kind: row.signal?.kind,
        fields: row.signal?.fields,
        atMs: row.atMs - base,
        beforeMs: row.beforeMs,
        afterMs: row.afterMs,
      }));
    expect(
      document.phases
        .find((phase) => phase.id === stepId)
        ?.syncs.map((sync) => signature(sync.signal)),
    ).toEqual(expected);
  }
  expect(definitions.some((event) => event.name.includes("?"))).toBe(false);
});

it.each([
  ["B39C", "B39C"],
  ["B39C", "B39D"],
  ["B39D", "B39C"],
  ["B39D", "B39D"],
])("runs %s / %s through real-time joins to the 602.3-second enrage", (first, second) => {
  let frame = advance(started(), 407100, "Ability", { id: first, source: "Vamp Fatale" });
  expect(frame.phaseId).toContain(`ultrasonic-order/${first === "B39C" ? "spread" : "amp"}`);
  frame = advance(frame, 421100);
  expect(frame.phaseId).toBe("fight/second-cell");
  frame = advance(frame, 429400, "Ability", { id: second, source: "Vamp Fatale" });
  expect(frame.phaseId).toContain(`ultrasonic-order/${second === "B39C" ? "spread" : "amp"}`);
  frame = advance(frame, 442400);
  expect(frame.phaseId).toBe("fight/ending");
  const projected = timelineRuntime.project(frame, { horizonMs: 200000, maxRows: 200 });
  expect(projected.rows.at(-1)?.remainingMs).toBe(159900);
  frame = advance(frame, 602300);
  expect(frame.cues.at(-1)?.dueMs).toBe(602300);
  expect(byId.get(frame.cues.at(-1)?.eventId ?? "")?.name).toBe("Finale Fatale (Enrage)");
  expect(frame.diagnostics).toEqual([]);
});

it("replaces source preview copies with two independent alternative lanes per choice", () => {
  const first = timelineRuntime.project(advance(started(), 400000), {
    horizonMs: 18000,
    maxRows: 100,
  });
  expect(first.alternatives).toHaveLength(2);
  expect(
    first.alternatives.map((option) => option.rows.map((row) => byId.get(row.eventId)?.name)),
  ).toEqual([
    [
      "Ultrasonic Spread (Healer)",
      "Ultrasonic Spread (DPS)",
      "Ultrasonic Spread (Tank)",
      "Ultrasonic Amp",
    ],
    [
      "Ultrasonic Amp",
      "Ultrasonic Spread (Healer)",
      "Ultrasonic Spread (DPS)",
      "Ultrasonic Spread (Tank)",
    ],
  ]);
  const missing = advance(started(), 421100);
  expect(missing.phaseId).toBe("fight/second-cell");
  expect(missing.diagnostics).toEqual([]);
  const second = timelineRuntime.project(missing, { horizonMs: 22000, maxRows: 100 });
  expect(second.alternatives).toHaveLength(2);
  expect(advance(missing, 442400).phaseId).toBe("fight/ending");
});

it("uses the source late join and broad Undead Deathmatch recovery windows", () => {
  const late = advance(advance(started(), 429400), 439400, "StartsUsing", {
    id: "B373",
    source: "Vamp Fatale",
  });
  expect(late.phaseId).toBe("fight/pulping-cast");
  expect(
    timelineRuntime.project(late, { horizonMs: 10000, maxRows: 100 }).rows[0]?.remainingMs,
  ).toBe(4000);
  const recovered = advance(started(), 450400, "Ability", { id: "B3A0", source: "Vamp Fatale" });
  expect(
    timelineRuntime
      .project(recovered, { horizonMs: 10000, maxRows: 100 })
      .rows.find((row) => byId.get(row.eventId)?.name === "Bloody Bondage")?.remainingMs,
  ).toBe(1200);
});

it("wipes all clocks, selections and projected alternatives before the next pull", () => {
  const selected = advance(started(), 407100, "Ability", { id: "B39C", source: "Vamp Fatale" });
  const wiped = advance(selected, 408000, "ActorControl", { command: "4000000F" });
  expect(timelineRuntime.project(wiped, { horizonMs: 600000, maxRows: 200 }).rows).toEqual([]);
  expect(
    advance(wiped, 410000, "InCombat", { inGameCombat: "1", isGameEntering: "1" }).phaseId,
  ).toBe("fight/opening");
});

it("validates all messages and timeline names in both catalogs", async () => {
  expect(verifyContent.inspectTimeline(registration.encounter, registration.catalogs)).toEqual({
    en: [],
    ko: [],
  });
  expect(await verifyContent.inspect(registration.encounter, registration.catalogs)).toEqual({
    en: [],
    ko: [],
  });
});

it.each([
  ["--middle--", "--중앙--"],
  ["--targetable--", "--타겟 가능--"],
  ["--untargetable--", "--타겟 불가능--"],
  ["Ultrasonic Spread (Healer)", "확산 음파 (힐러)"],
] as const)("renders the source Korean common replacement for %s", async (name, expected) => {
  const locale = await content.createI18n("ko", registration.catalogs);
  expect(content.translateTimeline(locale, name).text).toBe(expected);
});

it.each([
  ["spread", "spread"],
  ["spread", "amp"],
  ["amp", "spread"],
  ["amp", "amp"],
])("emits exactly the 127 source occurrences for %s / %s", (first, second) => {
  const routes = [
    { prefix: "fight/opening/", base: 0 },
    { prefix: `fight/opening/ultrasonic-order/${first}/`, base: 407100 },
    { prefix: "fight/second-cell/", base: 421100 },
    { prefix: `fight/second-cell/ultrasonic-order/${second}/`, base: 429400 },
    { prefix: "fight/ending/", base: 442400 },
  ];
  const expected = routes.flatMap(({ prefix, base }) =>
    definitions
      .filter(
        (event) => event.id.startsWith(prefix) && !event.id.slice(prefix.length).includes("/"),
      )
      .map((event) => ({ eventId: event.id, dueMs: event.atMs + base })),
  );
  expect(expected).toHaveLength(127);
  const times = sortBy([
    ...new Set([...expected.map((event) => event.dueMs), 407100, 421100, 429400, 442400]),
  ]);
  const actual: typeof expected = [];
  let frame = started();
  for (const at of times) {
    const route = at === 407100 ? first : second;
    frame =
      at === 407100 || at === 429400
        ? advance(frame, at, "Ability", {
            id: route === "spread" ? "B39C" : "B39D",
            source: "Vamp Fatale",
          })
        : advance(frame, at);
    actual.push(...frame.cues.map((cue) => ({ eventId: cue.eventId, dueMs: cue.dueMs })));
  }
  const ordered = (rows: typeof actual) => sortBy(rows, ["dueMs", "eventId"]);
  expect(ordered(actual)).toEqual(ordered(expected));
  expect(frame.diagnostics).toEqual([]);
});

it.each([417400, 417499])("retains the first order's final Amp sync at %s", (atMs) => {
  const selected = advance(started(), 407100, "Ability", { id: "B39C", source: "Vamp Fatale" });
  const corrected = advance(selected, atMs, "Ability", { id: "B39F", source: "Vamp Fatale" });
  const next = timelineRuntime
    .project(corrected, { horizonMs: 10000, maxRows: 100 })
    .rows.find((row) => byId.get(row.eventId)?.name === "Hell in a Cell");
  expect(next?.remainingMs).toBe(6100);
  expect(corrected.diagnostics).toEqual([]);
});

it.each([
  ["B39D", "B39C", 438700, 5900],
  ["B39D", "B39C", 438999, 5900],
  ["B39C", "B39D", 438999, 5900],
  ["B39C", "B39F", 439799, 5100],
] as const)("retains the second %s order's late %s sync at %s", (order, id, atMs, remainingMs) => {
  const selected = advance(started(), 429400, "Ability", { id: order, source: "Vamp Fatale" });
  const corrected = advance(selected, atMs, "Ability", { id, source: "Vamp Fatale" });
  const next = timelineRuntime
    .project(corrected, { horizonMs: 10000, maxRows: 100 })
    .rows.find((row) => byId.get(row.eventId)?.name === "Pulping Pulse");
  expect(next?.remainingMs).toBe(remainingMs);
  expect(corrected.diagnostics).toEqual([]);
});

it.each([
  [407100, "B39C", "B39F", 417500, "Hell in a Cell", 3600],
  [429400, "B39D", "B39C", 439000, "Pulping Pulse", 3400],
  [429400, "B39C", "B39F", 439800, "Pulping Pulse", 2600],
] as const)(
  "keeps the source's exclusive window end for order %s / %s / %s",
  (selectedAt, order, id, atMs, name, remainingMs) => {
    const selected = advance(started(), selectedAt, "Ability", {
      id: order,
      source: "Vamp Fatale",
    });
    const outside = advance(selected, atMs, "Ability", { id, source: "Vamp Fatale" });
    const next = timelineRuntime
      .project(outside, { horizonMs: 10000, maxRows: 100 })
      .rows.find((row) => byId.get(row.eventId)?.name === name);
    expect(next?.remainingMs).toBe(remainingMs);
  },
);

it.each([undefined, "B39C", "B39D"])(
  "retains observed cast recovery and ignores duplicate cast lines after %s",
  (order) => {
    const selected = advance(started(), 429400, order === undefined ? undefined : "Ability", {
      id: order ?? "",
      source: "Vamp Fatale",
    });
    const cast = advance(selected, 439400, "StartsUsing", { id: "B373", source: "Vamp Fatale" });
    expect(cast.phaseId).toBe("fight/pulping-cast");
    const duplicate = advance(cast, 439800, "StartsUsing", { id: "B373", source: "Vamp Fatale" });
    const next = timelineRuntime
      .project(duplicate, { horizonMs: 10000, maxRows: 100 })
      .rows.find((row) => byId.get(row.eventId)?.name === "Pulping Pulse");
    expect(next?.remainingMs).toBe(3600);
    const ending = advance(duplicate, 443400);
    expect(ending.phaseId).toBe("fight/ending");
    expect(
      ending.cues.filter((cue) => cue.eventId === "fight/ending/pulping-pulse-1"),
    ).toHaveLength(1);
    expect(ending.diagnostics).toEqual([]);
  },
);

it.each([418600, 421100, 423599])(
  "accepts the observed first join throughout the source Hell in a Cell window at %s",
  (atMs) => {
    const selected = advance(started(), 407100, "Ability", { id: "B39C", source: "Vamp Fatale" });
    const entered = advance(selected, atMs, "Ability", { id: "B395", source: "Vamp Fatale" });
    expect(entered.phaseId).toBe("fight/second-cell");
    const next = timelineRuntime
      .project(entered, { horizonMs: 10000, maxRows: 100 })
      .rows.find((row) => byId.get(row.eventId)?.name === "--cell x4--");
    expect(next?.remainingMs).toBe(2800);
    expect(
      entered.cues.filter((cue) => cue.eventId === "fight/second-cell/hell-in-a-cell"),
    ).toHaveLength(1);
  },
);
