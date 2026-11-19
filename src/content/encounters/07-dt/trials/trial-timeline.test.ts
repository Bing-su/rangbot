import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import extremeSource from "$project/tests/fixtures/cactbot/arkveld-ex.txt?raw";
import normalSource from "$project/tests/fixtures/cactbot/arkveld.txt?raw";
import byakkoSource from "$project/tests/fixtures/cactbot/byakko-un.txt?raw";
import seiryuSource from "$project/tests/fixtures/cactbot/seiryu-un.txt?raw";
import suzakuSource from "$project/tests/fixtures/cactbot/suzaku-un.txt?raw";
import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect, it, vi } from "vite-plus/test";

import extremeTimeline from "./arkveld-ex/timeline.kdl?raw";
import normalTimeline from "./arkveld/timeline.kdl?raw";
import byakkoTimeline from "./byakko-un/timeline.kdl?raw";
import seiryuTimeline from "./seiryu-un/timeline.kdl?raw";
import suzakuTimeline from "./suzaku-un/timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const arkveldNames = { en: "Guardian Arkveld", ko: "수호룡 알슈베르도" };

const trials = [
  {
    id: "dt-trial-seiryu-un",
    zone: "516",
    source: seiryuSource,
    timeline: seiryuTimeline,
    openingMs: 12500,
    mainClockMs: 400000,
    visibleRows: 99,
    names: { en: "Seiryu", ko: "청룡" },
    recurringAction: "ABBA",
    checkpoints: [
      ["ABC0", "dragon-s-wake-4270", 27000],
      ["ABDB", "jump-5159", 4000],
    ],
  },
  {
    id: "dt-trial-arkveld",
    zone: "514",
    source: normalSource,
    timeline: normalTimeline,
    openingMs: 5600,
    visibleRows: 73,
    names: arkveldNames,
    recurringAction: "AB33",
    checkpoints: [
      ["AB5D", "edge-2061", 14000],
      ["B091", "wyvern-s-weal-2236", 10200],
    ],
  },
  {
    id: "dt-trial-arkveld-ex",
    zone: "51A",
    source: extremeSource,
    timeline: extremeTimeline,
    openingMs: 5000,
    visibleRows: 101,
    names: arkveldNames,
    recurringAction: "AB33",
    checkpoints: [
      ["AB9E", "roar-raidwide-2365", 21400],
      ["AB92", "wyvern-s-weal-3151", 12100],
    ],
  },
  {
    id: "dt-trial-byakko-un",
    zone: "4D7",
    source: byakkoSource,
    timeline: byakkoTimeline,
    openingMs: 10900,
    visibleRows: 111,
    names: { en: "Byakko", ko: "백호" },
    recurringAction: "9BFD",
    checkpoints: [
      ["9C22", "fell-swoop-2651", 15000],
      ["9C1F", "jump-4535", 2000],
    ],
  },
  {
    id: "dt-trial-suzaku-un",
    zone: "4F8",
    source: suzakuSource,
    timeline: suzakuTimeline,
    openingMs: 9500,
    visibleRows: 89,
    names: { en: "Suzaku", ko: "주작" },
    recurringAction: "A807",
    checkpoints: [
      ["A814", "scarlet-hymn-1364", 5100],
      ["A801", "targetable-1782", 5200],
    ],
  },
] as const;

function registered(id: string) {
  const entry = registry.find((candidate) => candidate.id === id);
  if (entry === undefined) {
    throw new Error("Missing " + id);
  }
  return entry;
}

type Sync = ReturnType<typeof timelinePlan.definitions>[number]["syncs"][number];

function signature(sync: Sync, clockOffset = 0) {
  return {
    kind: sync.kind,
    atMs: sync.atMs === undefined ? undefined : sync.atMs + clockOffset,
    beforeMs: sync.beforeMs,
    afterMs: sync.afterMs,
    fields: Object.fromEntries(
      Object.entries(sync.fields).map(([key, field]) => [key, field.values]),
    ),
  };
}

function sourceSync(
  row: Extract<ReturnType<typeof parseTimeline>["rows"][number], { kind: "event" }>,
) {
  if (row.signal === undefined) {
    return [];
  }
  const { kind, fields } = row.signal;
  return [
    {
      kind,
      atMs: row.atMs,
      beforeMs: row.beforeMs,
      afterMs: row.afterMs,
      fields: Object.fromEntries(
        Object.entries(fields).map(([key, values]) => [
          key,
          values.flatMap((value) =>
            /^\([0-9A-F]+(?:\|[0-9A-F]+)+\)$/.test(value) ? value.slice(1, -1).split("|") : [value],
          ),
        ]),
      ),
    },
  ];
}

it.each(trials)("preserves visible rows, durations and sync windows for $id", (trial) => {
  const { id, source, timeline, visibleRows } = trial;
  const mainClockMs = "mainClockMs" in trial ? trial.mainClockMs : 0;
  const document = timelineDocument.read(timeline);
  const parsed = parseTimeline({ path: id, source });
  const rows = parsed.rows.filter((row) => row.kind === "event");
  const visible = timelinePlan.definitions(document);
  expect(parsed.diagnostics).toEqual([]);
  expect(visible).toHaveLength(visibleRows);
  expect(
    visible.map((event) => ({
      name: event.name,
      atMs: event.atMs + (event.id.startsWith("fight/main/") ? mainClockMs : 0),
      durationMs: event.durationMs,
      syncs: event.syncs.map((sync) =>
        signature(sync, event.id.startsWith("fight/main/") ? mainClockMs : 0),
      ),
    })),
  ).toEqual(
    rows
      .filter((row) => row.visible)
      .map((row) => ({
        name: row.name,
        atMs: row.atMs,
        durationMs: row.durationMs,
        syncs: mainClockMs !== 0 && row.atMs === mainClockMs ? [] : sourceSync(row),
      })),
  );
  expect(
    document.phases.flatMap((phase) =>
      phase.syncs.map(({ signal }) =>
        signature(signal, phase.id === "fight/main" ? mainClockMs : 0),
      ),
    ),
  ).toEqual(rows.filter((row) => !row.visible && row.jump === undefined).flatMap(sourceSync));
});

it.each(trials)("starts $id only on a pull and clears the schedule on wipe", (trial) => {
  const { id, zone, openingMs } = trial;
  const run = encounterDriver(registered(id), id);
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: zone });
  run.log(100, "260 104:0:1:0:1");
  expect(run.upcoming()).toEqual([]);
  run.log(200, "260 104:0:0:1:0");
  const started = run.log(300, "260 104:0:1:0:1");
  expect(started.structured?.frame.phaseId).toBe(
    "mainClockMs" in trial ? "fight/opening" : "fight/main",
  );
  expect(run.upcoming()[0]?.remainingMs).toBe(openingMs);
  run.log(400, "Director 21:80000000:4000000F:00:00:00:00");
  expect(run.upcoming()).toEqual([]);
});

it.each([
  { atMs: 1299, inGameCombat: 1, originMs: 1299 },
  { atMs: 1300, inGameCombat: 1, originMs: 300 },
  { atMs: 1299, inGameCombat: 0, originMs: 300 },
])(
  "runs Recollection without forecasts and checks sync at $atMs ms with combat=$inGameCombat",
  ({ atMs, inGameCombat, originMs }) => {
    const run = encounterDriver(registered("dt-trial-zelenia"), "recollection");
    run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4F6" });
    const alreadyInCombat = run.log(100, "260 104:0:1:0:1");
    expect(alreadyInCombat.structured?.frame.running).toBe(false);
    run.log(200, "260 104:0:0:1:0");
    const pull = run.log(300, "260 104:0:1:0:1").structured?.frame;
    expect(pull).toMatchObject({ running: true, phaseId: "fight/main" });
    expect(pull && timelinePlan.definitions(pull.document)).toEqual([]);
    expect(run.upcoming()).toEqual([]);
    const observed = run.log(atMs, `260 104:0:${inGameCombat}:0:${inGameCombat}`).structured?.frame;
    expect(observed?.clocks.find(({ id }) => id !== "fight")?.originMs).toBe(originMs);
    const wipe = run.log(1400, "Director 21:80000000:4000000F:00:00:00:00");
    expect(wipe.structured?.frame.running).toBe(false);
  },
);

const recoveryCases = trials.flatMap(({ id, zone, checkpoints, names, recurringAction }) =>
  checkpoints.flatMap(([action, event, remainingMs]) =>
    (["en", "ko"] as const).map((language) => ({
      id,
      zone,
      action,
      event,
      remainingMs,
      language,
      boss: names[language],
      recurringAction,
    })),
  ),
);

it.each(recoveryCases)(
  "recovers $id from $action in $language",
  ({ id, zone, action, event, remainingMs, language, boss, recurringAction }) => {
    const run = encounterDriver(registered(id), id, language);
    run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: zone });
    run.log(100, combatInput.action(recurringAction, { id: "40000001", name: boss }));
    run.log(200, combatInput.action(action, { id: "40000002", name: "Other" }));
    expect(run.upcoming()).toEqual([]);
    const frame = run.log(1000, combatInput.action(action, { id: "40000001", name: boss }));
    expect(run.upcoming().find((row) => row.id.endsWith("/" + event))?.remainingMs).toBe(
      remainingMs,
    );
    expect(frame.alerts).toEqual([]);
  },
);
