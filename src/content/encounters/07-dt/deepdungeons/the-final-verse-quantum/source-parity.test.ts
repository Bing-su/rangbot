import { type TimelineEvent, parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/the_final_verse_quantum.txt?raw";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it, vi } from "vite-plus/test";
import { z } from "zod";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const parsed = parseTimeline({ path: "the_final_verse_quantum.txt", source });
const { phases } = timelineDocument.read(authored);
const events = parsed.rows.filter((row): row is TimelineEvent => row.kind === "event");
const names = ["ball-first", "chains-first", "ball-second", "chains-second"] as const;
const blade = (first: number) => names.map((name, index) => [name, first + index * 50000] as const);
const drain = (first: number) =>
  [
    ["drain-dark", first],
    ["drain-light", first + 50000],
  ] as const;

const chapters = [
  { phase: "opening", origin: 0, end: 56300, choice: "blade", routes: blade(100000) },
  { phase: "spinelash-one", origin: 302200, end: 472800, choice: "blade", routes: blade(500000) },
  { phase: "spinelash-two", origin: 702100, end: 768400, choice: "drain", routes: drain(800000) },
  { phase: "drain-one", origin: 901100, end: 972000, choice: "blade", routes: blade(1050000) },
  {
    phase: "spinelash-three",
    origin: 1252200,
    end: 1323700,
    choice: "drain",
    routes: drain(1350000),
  },
  { phase: "drain-two", origin: 1451100, end: 1477200, choice: "blade", routes: blade(1550000) },
] as const;

function findPhase(id: string) {
  const phase = phases.find((entry) => entry.id === id);
  if (phase === undefined) {
    throw new Error("Missing schedule " + id);
  }
  return phase;
}

it.each(chapters)(
  "preserves the source schedule and branch selector in $phase",
  ({ phase, origin, end, routes, choice }) => {
    expect(parsed.diagnostics).toEqual([]);
    const main = findPhase(phase + "/main");
    const firstRoute = routes[0][1];
    const mainRows = events.filter(
      (row) => row.atMs > origin && row.atMs < firstRoute && row.atMs !== end,
    );
    scheduleMatches(
      mainRows,
      { ...main, events: main.events.filter(({ visible }) => visible) },
      origin,
    );
    expect(
      routes.map(([route]) => {
        const anchor = findPhase(phase + "/main/" + choice + "/" + route).enter[0];
        return [anchor?.fields.id?.values[0], anchor?.atMs, anchor?.beforeMs, anchor?.afterMs];
      }),
    ).toEqual(
      events
        .filter((row) => row.atMs === end)
        .map((row) => [row.signal?.fields.id?.[0], row.atMs - origin, row.beforeMs, row.afterMs]),
    );
  },
);

const destinations = {
  "spinelash-1": "spinelash-one",
  "spinelash-2": "spinelash-two",
  "spinelash-3": "spinelash-three",
  "after-drain-1": "drain-one",
  "after-drain-2": "drain-two",
  enrage: "enrage",
} as const;

const routeSchedules = chapters.flatMap(({ phase, choice, routes }) =>
  routes.map(([route, origin]) => ({ id: phase + "/main/" + choice + "/" + route, origin })),
);

it.each(routeSchedules)("preserves route rows and handoff timing for $id", ({ id, origin }) => {
  const nextLabel = parsed.rows.find((row) => row.kind === "label" && row.atMs > origin);
  if (nextLabel === undefined || nextLabel.kind !== "label") {
    throw new Error("Missing route boundary " + id);
  }
  const rows = events.filter((row) => row.atMs > origin && row.atMs < nextLabel.atMs);
  const last = rows.pop();
  const handoff = z.string().safeParse(last?.jump?.target);
  if (last?.jump?.kind !== "forcejump" || !handoff.success) {
    throw new Error("Missing route handoff " + id);
  }
  scheduleMatches([...rows, { ...last, signal: undefined }], findPhase(id), origin);
  const anchor = handoff.data;
  const destination = Object.entries(destinations).find(
    ([sourceName]) => anchor === sourceName || anchor === sourceName + "-late",
  );
  if (destination === undefined) {
    throw new Error("Unknown destination " + anchor);
  }
  const [, chapter] = destination;
  const landing = findPhase(chapter + (anchor.endsWith("-late") ? "/main" : "/early"));
  expect(landing.after).toContainEqual({ from: id, atMs: last.atMs - origin });
  const jump = landing.enter.find(({ from }) => from === id);
  expect([jump?.atMs, jump?.beforeMs, jump?.afterMs, jump?.kind, jump?.fields.id?.values]).toEqual([
    last.atMs - origin,
    last.beforeMs,
    last.afterMs,
    last.signal?.kind,
    last.signal?.fields.id,
  ]);
});

it.each(Object.entries(destinations))(
  "retains the early and late offset at %s",
  (label, chapter) => {
    const early = parsed.rows.find((row) => row.kind === "label" && row.name === label);
    const late = parsed.rows.find((row) => row.kind === "label" && row.name === label + "-late");
    if (early?.kind !== "label" || late?.kind !== "label") {
      throw new Error("Missing source variant " + label);
    }
    expect(findPhase(chapter + "/main").after).toContainEqual({
      from: chapter + "/early",
      atMs: late.atMs - early.atMs,
    });
  },
);

it("retains both enrage rows", () => {
  const enrage = findPhase("enrage/main");
  expect(enrage.events).toHaveLength(2);
  scheduleMatches(
    events.filter((row) => row.atMs > 1752200),
    enrage,
    1752200,
  );
});
