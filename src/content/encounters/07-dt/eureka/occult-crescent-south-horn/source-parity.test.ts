import { type TimelineEvent, parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/occult_crescent_south_horn.txt?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const { phases } = timelineDocument.read(authored);
const sections = Object.fromEntries(
  source
    .split(/^### /m)
    .slice(1)
    .map((section) => {
      const endOfTitle = section.indexOf("\n");
      return [section.slice(0, endOfTitle), section.slice(endOfTitle + 1)];
    }),
);
const fieldEncounters = [
  ["Calamity Bound", "calamity-bound", "oc-calamity-bound-"],
  ["Company of Stone", "company-of-stone"],
  ["Crawling Death", "crawling-death"],
  ["Cursed Concern", "cursed-concern"],
  ["Eternal Watch", "eternal-watch", "oc-eternal-watch-"],
  ["Flame Of Dusk", "flame-of-dusk", "oc-flame-of-dusk-"],
  ["From Times Bygone", "from-times-bygone", "oc-from-times-bygone-"],
  ["Noise Complaint", "noise-complaint", "oc-noise-complaint-"],
  ["On The Hunt", "on-the-hunt"],
  ["Scourge Of The Mind", "scourge-of-the-mind"],
  ["Shark Attack", "shark-attack"],
  ["The Black Regiment", "the-black-regiment"],
  ["The Unbridled", "the-unbridled"],
  ["Trial By Claw", "trial-by-claw"],
  ["With Extreme Prejudice", "with-extreme-prejudice", "oc-extreme-prejudice-"],
] satisfies [title: string, id: string, prefix?: string][];

function readSource(title: string) {
  return parseTimeline({
    path: title,
    source: 'hideall "--sync--"\n' + sections[title],
  });
}

function readStep(id: string, step: string) {
  const phase = phases.find((candidate) => candidate.id === id + "/" + step);
  if (phase === undefined) {
    throw new Error("Missing step " + id + "/" + step);
  }
  return phase;
}

it.each(fieldEncounters.map(([title, id]) => ({ title, id })))(
  "keeps the CE and opening syncs in $title",
  ({ title, id }) => {
    const { diagnostics, rows } = readSource(title);
    expect(diagnostics).toEqual([]);
    const events = rows.filter((row): row is TimelineEvent => row.kind === "event");
    const [activation, pull, firstObservation] = events;
    if (
      activation?.signal === undefined ||
      pull === undefined ||
      firstObservation?.signal === undefined
    ) {
      throw new Error("Missing source openings for " + title);
    }
    const waiting = readStep(id, "waiting");
    const [director] = waiting.enter;
    expect(director).toMatchObject({
      kind: "ActorControl",
      fields: {
        command: { values: ["80000014"] },
        data0: { values: ["0*" + activation.signal.fields.data0?.[0]] },
      },
    });
    expect(waiting.events).toEqual([]);

    const [inCombat, recovery] = readStep(id, "opening").enter;
    expect(inCombat?.fields.isGameEntering?.values).toEqual(["1"]);
    expect(recovery).toMatchObject({
      kind: firstObservation.signal.kind,
      resumeAtMs: firstObservation.atMs - pull.atMs,
    });
    expect(recovery?.fields.id?.values ?? recovery?.fields.name?.values).toEqual(
      firstObservation.signal.fields.id ?? firstObservation.signal.fields.name,
    );

    const firstLabel = rows.find((row) => row.kind === "label");
    expect(
      readStep(id, "opening").events.map(({ name, atMs, durationMs }) => [name, atMs, durationMs]),
    ).toEqual(
      events
        .slice(3)
        .filter((row) => row.visible && (firstLabel === undefined || row.atMs < firstLabel.atMs))
        .map(({ name, atMs, durationMs }) => [name, atMs - pull.atMs, durationMs]),
    );
  },
);

const specialSteps = new Map([
  ["oc-noise-compliant-crossingl-end", "crossing1-end"],
  ["stoneswell", "stone-swell"],
  ["loop", "rotation"],
]);

it.each(fieldEncounters.filter(([, , prefix]) => prefix !== undefined))(
  "keeps every source branch signal and window in %s",
  (title, id, prefix = "") => {
    const { rows } = readSource(title);
    const step = (label: string) => {
      const local = label.replace(prefix, "");
      return specialSteps.get(label) ?? specialSteps.get(local) ?? local;
    };
    const opening = rows.filter((row) => row.kind === "event")[1];
    if (opening === undefined) {
      throw new Error("Missing source pull for " + title);
    }
    let from = "opening";
    let origin = opening.atMs;
    const missing: string[] = [];
    for (const row of rows) {
      if (row.kind === "label") {
        from = step(row.name);
        origin = row.atMs;
      } else if (row.kind === "event" && row.jump !== undefined && row.signal !== undefined) {
        const destination = readStep(id, step(String(row.jump.target)));
        const sourceSignal = row.signal;
        const present = destination.enter.some(
          (signal) =>
            signal.from === id + "/" + from &&
            signal.kind === sourceSignal.kind &&
            signal.beforeMs === row.beforeMs &&
            signal.afterMs === row.afterMs &&
            signal.atMs === row.atMs - origin &&
            signal.fields.id?.values.join() === sourceSignal.fields.id?.join(),
        );
        if (!present) {
          missing.push(row.original);
        }
      }
    }
    expect(missing).toEqual([]);
  },
);

it.each([
  ["Demon Tablet", "demon-tablet"],
  ["Dead Stars", "dead-stars"],
  ["Pronged Passage (Bridges)", "pronged-passage"],
  ["Marble Dragon", "marble-dragon"],
  ["Magitaur", "magitaur"],
])("keeps the source room seal and the first display time in %s", (title, id) => {
  const { diagnostics, rows } = readSource(title);
  expect(diagnostics).toEqual([]);
  const { enter, events } = readStep(id, "opening");
  const seal = rows.find((row) => row.kind === "event");
  const first = rows.find((row) => row.kind === "event" && row.visible);
  if (seal?.signal === undefined || first?.kind !== "event") {
    throw new Error("Missing source start in " + title);
  }
  expect(enter[0]).toMatchObject({
    kind: seal.signal.kind,
    fields: { id: { values: ["7DC"] }, param1: { values: seal.signal.fields.param1 } },
  });
  expect(events[0]).toMatchObject({
    name: first.name,
    atMs: first.atMs - seal.atMs,
    durationMs: first.durationMs,
  });
});
