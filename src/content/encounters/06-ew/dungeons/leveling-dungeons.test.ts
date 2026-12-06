import { type TimelineEvent, parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import babilSource from "$project/tests/fixtures/cactbot/the_tower_of_babil.txt?raw";
import vanaspatiSource from "$project/tests/fixtures/cactbot/vanaspati.txt?raw";
import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { registry } from "$src/content/registry";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import babilTimeline from "./the-tower-of-babil/timeline.kdl?raw";
import vanaspatiTimeline from "./vanaspati/timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const babilDocument = timelineDocument.read(babilTimeline);
const vanaspatiDocument = timelineDocument.read(vanaspatiTimeline);
const babil = () => timelineRuntime.create(babilDocument);
const vanaspati = () => timelineRuntime.create(vanaspatiDocument);
const project = (frame: ReturnType<typeof babil>, horizonMs: number) =>
  timelineRuntime.project(frame, { horizonMs, maxRows: 30 });
const seal = (frame: ReturnType<typeof babil>, atMs: number, param1: string) =>
  advance(frame, atMs, "SystemLogMessage", { id: "7DC", param1 });
const player = { id: "10000001", name: "Player" };
const barnabas = { id: "40000001", name: "Barnabas" };
const marker = (id: string, target: typeof player) =>
  `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;

function enter(id: string, zoneId: string, arena: string) {
  const entry = registry.find((item) => item.id === id);
  if (entry === undefined) {
    throw new Error(`Missing dungeon registration: ${id}`);
  }
  const driver = encounterDriver(entry, id);
  driver.next({ kind: "zoneSnapshot", zoneId, elapsedMs: 0 });
  driver.log(1, "ChangePrimaryPlayer 02:10000001:Player");
  driver.log(10, "260 104:0:0:0:0");
  driver.log(20, "260 104:0:1:0:1");
  driver.log(100, `SystemLogMessage 29:80000001:7DC:0:${arena}:F`);
  return driver;
}

it.each([
  {
    dungeon: "Babil",
    create: babil,
    first: "101C",
    second: "101D",
    third: "101E",
    phases: ["barnabas/opening", "lugae/opening", "anima/opening"],
  },
  {
    dungeon: "Vanaspati",
    create: vanaspati,
    first: "FAC",
    second: "FAD",
    third: "FAE",
    phases: ["snatcher/opening", "wrecker/opening", "svarbhanu/opening"],
  },
])("switches $dungeon boss clocks at seals and retries after unseal", (scenario) => {
  const first = seal(scenario.create(), 1000, scenario.first);
  expect(first.phaseId).toBe(scenario.phases[0]);
  const second = seal(first, 12000, scenario.second);
  expect(second.phaseId).toBe(scenario.phases[1]);
  const wipe = advance(second, 19000, "SystemLogMessage", { id: "7DE" });
  expect(project(wipe, 30000).rows).toEqual([]);
  expect(seal(wipe, 22000, scenario.second).phaseId).toBe(scenario.phases[1]);
  expect(seal(second, 19000, scenario.third).phaseId).toBe(scenario.phases[2]);
});

it.each([
  ["6246", 33800, "scrapline", 51500],
  ["6245", 36400, "pound", 49400],
] as const)("selects Barnabas's %s route and converges at Thundercall", (id, atMs, route, join) => {
  const first = seal(babil(), 0, "101C");
  const before = advance(first, 32000);
  expect(project(before, 35000).alternatives).toHaveLength(2);
  const selected = advance(before, atMs, "StartsUsing", { id, source: barnabas.name });
  expect(selected.phaseId).toBe(`barnabas/polarity/order/${route}`);
  const thundercall = project(selected, 60000).rows.filter(({ eventId }) =>
    eventId.includes("/thundercall-"),
  );
  expect(thundercall).toMatchObject([
    { eventId: "barnabas/thundercall/thundercall-4000", remainingMs: join },
  ]);
  const common = advance(selected, atMs + join, "Ability", { id: "62ED", source: barnabas.name });
  expect(common.phaseId).toBe("barnabas/thundercall");
  expect(project(common, 7000).rows).toContainEqual(
    expect.objectContaining({
      remainingMs: 6500,
      eventId: "barnabas/thundercall/rolling-scrapline-4065",
    }),
  );
});

it("enters Barnabas's common schedule after both polarity casts are missed", () => {
  const opened = seal(babil(), 0, "101C");
  const common = advance(opened, 85300, "Ability", { id: "62ED", source: barnabas.name });
  expect(common.phaseId).toBe("barnabas/thundercall");
  expect(advance(babil(), 85300, "Ability", { id: "62ED", source: barnabas.name }).running).toBe(
    false,
  );
});

it("retains Barnabas's source timing and late selector window after Thundercall", () => {
  const opened = seal(babil(), 0, "101C");
  const selected = advance(opened, 33800, "StartsUsing", { id: "6246", source: barnabas.name });
  const common = advance(selected, 85300, "Ability", { id: "62ED", source: barnabas.name });
  const alternatives = project(common, 70000).alternatives;
  expect(alternatives.map(({ atMs }) => atMs)).toEqual([131800, 134400]);
  expect(
    advance(common, 135300, "StartsUsing", { id: "6246", source: barnabas.name }).phaseId,
  ).toBe("barnabas/polarity/order/scrapline");
});

it("keeps the pad choice unresolved when only the opening's second Chakram arrives", () => {
  const opened = seal(babil(), 0, "101D");
  const second = advance(opened, 48300, "Ability", { id: "62F3", source: "Lugae" });
  expect(second.phaseId).toBe("lugae/opening");
  expect(project(second, 10000).rows).toEqual([]);
  expect(advance(second, 106700, "Ability", { id: "62F5", source: "Lugae" }).phaseId).toBe(
    "lugae/downpour",
  );
});

it("keeps the predicted Mighty Blow after only the second Chakram following Downpour", () => {
  const opened = seal(babil(), 0, "101D");
  const downpour = advance(opened, 40300, "Ability", { id: "62F5", source: "Lugae" });
  const second = advance(downpour, 117200, "Ability", { id: "62F3", source: "Lugae" });
  expect(second.phaseId).toBe("lugae/opening/pads/downpour");
  expect(project(second, 10000).rows).toContainEqual(
    expect.objectContaining({
      eventId: "lugae/opening/pads/downpour/mighty-blow-13463",
      remainingMs: 2500,
    }),
  );
});

it.each([
  ["62F3", 39800, "chakram", "magitek-chakram-12000", "62F5", 66900, "downpour"],
  ["62F5", 40300, "downpour", "downpour-12669", "62F3", 68400, "chakram"],
] as const)(
  "selects Lugae's %s opening and follows the other pad at the next observation",
  (id, atMs, route, firstEvent, nextId, duration, nextRoute) => {
    const opened = seal(babil(), 0, "101D");
    const routeId = `lugae/opening/pads/${route}`;
    const alternatives = project(opened, 50000).alternatives;
    expect(alternatives.find(({ optionId }) => optionId === routeId)?.rows[0]).toMatchObject({
      eventId: `${routeId}/${firstEvent}`,
      remainingMs: atMs,
    });
    const option = advance(opened, atMs, "Ability", { id, source: "Lugae" });
    expect(option.phaseId).toBe(routeId);
    const next = advance(option, atMs + duration, "Ability", { id: nextId, source: "Lugae" });
    expect(next.phaseId).toBe(`lugae/${nextRoute}`);
  },
);

it("recovers Anima's return from an active opening after missing Imperatum", () => {
  const opened = seal(babil(), 0, "101E");
  const returned = advance(opened, 205800, "Ability", { id: "5D40", source: "Anima" });
  expect(returned.phaseId).toBe("anima/return");
  expect(project(returned, 12000).rows).toContainEqual(
    expect.objectContaining({ eventId: "anima/return/targetable-22162", remainingMs: 10400 }),
  );
});

it("recovers inside Anima's alternate dimension from 5D79 if Imperatum is missed", () => {
  const opened = seal(babil(), 0, "101E");
  const entered = advance(opened, 85000, "Ability", { id: "5D79", source: "Anima" });
  expect(entered.phaseId).toBe("anima/imperatum");
  expect(project(entered, 20000).rows).toContainEqual(
    expect.objectContaining({ eventId: "anima/imperatum/targetable-21015", remainingMs: 16500 }),
  );
});

it("resumes the return schedule from observed Oblivion when its follow-up is missed", () => {
  const opened = seal(babil(), 0, "101E");
  const entered = advance(opened, 82500, "Ability", { id: "6309", source: "Anima" });
  const oblivion = advance(entered, 199100, "Ability", { id: "630F", source: "Anima" });
  const returned = advance(oblivion, 205800);
  expect(returned.phaseId).toBe("anima/return");
  expect(project(returned, 12000).rows).toContainEqual(
    expect.objectContaining({ eventId: "anima/return/targetable-22162", remainingMs: 10400 }),
  );
});

it("corrects the scheduled return once when the follow-up to Oblivion arrives late", () => {
  const opened = seal(babil(), 0, "101E");
  const oblivion = advance(opened, 199100, "Ability", { id: "630F", source: "Anima" });
  const returned = advance(oblivion, 206800, "Ability", { id: "5D40", source: "Anima" });
  const repeated = advance(returned, 206900, "Ability", { id: "5D40", source: "Anima" });
  expect(repeated.phaseId).toBe("anima/return");
  expect(project(repeated, 12000).rows).toContainEqual(
    expect.objectContaining({ eventId: "anima/return/targetable-22162", remainingMs: 10300 }),
  );
});

it.each([
  ["6238", "Terminus Snatcher"],
  ["6241", "Terminus Wrecker"],
  ["6252", "Svarbhanu"],
])(
  "keeps the %s raidwide warning without guessing a boss clock after a missed seal",
  (id, name) => {
    const entry = registry.find(({ id: encounterId }) => encounterId === "ew-dungeon-vanaspati");
    if (entry === undefined) {
      throw new Error("Missing Vanaspati registration");
    }
    const driver = encounterDriver(entry, "vanaspati");
    driver.next({ kind: "zoneSnapshot", zoneId: "3CA", elapsedMs: 0 });
    expect(driver.log(7100, combatInput.cast(id, { id: "40000001", name })).alerts).toMatchObject([
      { messageKey: "global.aoe" },
    ]);
    expect(driver.upcoming()).toEqual([]);
  },
);

it.each([
  ["FAC", "snatcher", "6238", "Terminus Snatcher", 72100, 149300, "lost-hope-804", 8300],
  ["FAD", "wrecker", "6241", "Terminus Wrecker", 80700, 162400, "unholy-water-10910", 10300],
  ["FAE", "svarbhanu", "6252", "Svarbhanu", 136200, 187700, "chaotic-pulse-21434", 7200],
] as const)(
  "starts and reanchors Vanaspati's %s rotation at the source clock",
  (arena, boss, id, source, first, repeat, nextEvent, nextDelay) => {
    const opened = seal(vanaspati(), 0, arena);
    const rotation = advance(opened, first, "Ability", { id, source });
    expect(rotation.phaseId).toBe(`${boss}/rotation`);
    const next = advance(rotation, repeat + 1000, "Ability", { id, source });
    expect(project(next, 12000).rows).toContainEqual(
      expect.objectContaining({ eventId: `${boss}/rotation/${nextEvent}`, remainingMs: nextDelay }),
    );
  },
);

type ScheduleBounds = readonly [
  step: string,
  start: number,
  end: number,
  origin: number,
  controls?: readonly number[],
];

const babilRows: readonly ScheduleBounds[] = [
  ["barnabas/opening", 5700, 33800, 0],
  ["barnabas/polarity/order/scrapline", 200000, 244800, 193300],
  ["barnabas/polarity/order/pound", 300000, 342700, 293300],
  ["barnabas/thundercall", 400000, 446500, 400000, [400000]],
  ["lugae/opening", 1009700, 1039800, 1000000],
  ["lugae/opening/pads/chakram", 1200000, 1266900, 1200000, [1200000]],
  ["lugae/chakram", 1200000, 1266900, 1200000, [1200000]],
  ["lugae/opening/pads/downpour", 1266900, 2000000, 1266900, [1266900, 1335300]],
  ["lugae/downpour", 1266900, 2000000, 1266900, [1266900, 1335300]],
  ["anima/opening", 2009800, 2082600, 2000000, [2082500]],
  ["anima/imperatum", 2082500, 2205800, 2082500, [2082500]],
  ["anima/return", 2216200, 2249800, 2205800],
  ["anima/rotation", 2249800, Infinity, 2249800, [2249800, 2368600]],
];
const vanaspatiRows: readonly ScheduleBounds[] = [
  ["snatcher/opening", 7100, 72100, 0],
  ["snatcher/rotation", 72100, 1000000, 72100, [72100, 149300]],
  ["wrecker/opening", 1006200, 1080700, 1000000],
  ["wrecker/rotation", 1080700, 2000000, 1080700, [1080700, 1162400]],
  ["svarbhanu/opening", 2005100, 2136200, 2000000],
  ["svarbhanu/rotation", 2136200, Infinity, 2136200, [2136200, 2187700]],
];

it.each([
  {
    fixture: "the_tower_of_babil.txt",
    source: babilSource,
    document: babilDocument,
    bounds: babilRows,
  },
  {
    fixture: "vanaspati.txt",
    source: vanaspatiSource,
    document: vanaspatiDocument,
    bounds: vanaspatiRows,
  },
])("preserves scheduled rows from $fixture", ({ fixture, source, document, bounds }) => {
  const parsed = parseTimeline({ path: fixture, source });
  expect(parsed.diagnostics).toEqual([]);
  const events = parsed.rows.filter((row) => row.kind === "event");
  for (const [id, start, end, origin, controls = []] of bounds) {
    const phase = document.phases.find((candidate) => candidate.id === id);
    if (phase === undefined) {
      throw new Error(`Missing timeline step: ${id}`);
    }
    const rows: TimelineEvent[] = [];
    for (const row of events) {
      if (row.atMs < start || row.atMs >= end) {
        continue;
      }
      const signal =
        row.signal?.fields.id?.[0] === "623[34]"
          ? { ...row.signal, fields: { ...row.signal.fields, id: ["6233", "6234"] } }
          : row.signal;
      const beforeMs = row.beforeMs >= origin && origin !== 0 ? row.atMs - origin : row.beforeMs;
      rows.push({ ...row, signal: controls.includes(row.atMs) ? undefined : signal, beforeMs });
    }
    scheduleMatches(rows, phase, origin);
  }
});

it("forecasts a single Downpour and continues its schedule if the effect is missed", () => {
  const opened = seal(babil(), 0, "101D");
  const chakram = advance(opened, 39800, "Ability", { id: "62F3", source: "Lugae" });
  const downpour = project(chakram, 80000).rows.filter(({ eventId }) =>
    eventId.includes("/downpour-"),
  );
  expect(downpour).toMatchObject([
    { eventId: "lugae/downpour/downpour-12669", remainingMs: 66900 },
  ]);
  expect(advance(chakram, 106700).phaseId).toBe("lugae/downpour");
});

it("recovers a repeated Downpour after the opening pad choice expires", () => {
  const opened = seal(babil(), 0, "101D");
  expect(advance(opened, 60000).phaseId).toBe("lugae/opening");
  const recovered = advance(opened, 106700, "Ability", { id: "62F5", source: "Lugae" });
  expect(recovered.phaseId).toBe("lugae/downpour");
  expect(project(recovered, 10000).rows).toContainEqual(
    expect.objectContaining({ eventId: "lugae/downpour/magitek-missile-12744", remainingMs: 7500 }),
  );
});

it("calls Lugae's purple pad once from later effect rows and accepts the next action", () => {
  const driver = enter("ew-dungeon-the-tower-of-babil", "3C9", "101D");
  const lugae = { id: "40000002", name: "Lugae" };
  driver.log(39900, combatInput.action("62F3", lugae, { targetIndex: 1, targetCount: 4 }));
  driver.log(39901, combatInput.action("62F3", lugae, { targetIndex: 2, targetCount: 4 }));
  driver.log(48400, combatInput.action("62F3", lugae));
  driver.log(174700, combatInput.action("62F3", lugae));
  expect(driver.alerts.map(({ messageKey, dueMs }) => [messageKey, dueMs])).toEqual([
    ["shrink", 39900],
    ["shrink", 174700],
  ]);
  expect(driver.failures).toEqual([]);
});

it.each([
  {
    name: "normal",
    omit: [],
    expected: [
      ["scraplineClose", 34300],
      ["poundFar", 66000],
    ],
  },
  { name: "first cast missed", omit: ["first-cast"], expected: [["poundFar", 66000]] },
  { name: "second marker missed", omit: ["second-marker"], expected: [["scraplineClose", 34300]] },
  { name: "both missing", omit: ["first-cast", "second-marker"], expected: [] },
])("consumes Barnabas's polarity between Scrapline and Pound with $name", (scenario) => {
  const driver = enter("ew-dungeon-the-tower-of-babil", "3C9", "101C");
  const logs = [
    [33500, marker("00A2", player)],
    [33800, combatInput.cast("6246", barnabas), "first-cast"],
    [34000, marker("0123", barnabas)],
    [65300, marker("00A2", player), "second-marker"],
    [65500, combatInput.cast("6245", barnabas)],
  ] satisfies readonly [number, string, string?][];
  for (const [atMs, line, observed] of logs) {
    if (observed === undefined || !scenario.omit.includes(observed)) {
      driver.log(atMs, line);
    }
  }
  driver.tick(66000);
  expect(driver.alerts.map(({ messageKey, dueMs }) => [messageKey, dueMs])).toEqual(
    scenario.expected,
  );
  const withheld = driver.records
    .flatMap(({ trace }) => trace)
    .filter(
      ({ ruleId, stage, reason }) =>
        ruleId === "dynamic-polarity" && stage === "resolve" && reason !== "committed",
    );
  expect(withheld.map(({ reason }) => reason)).toEqual(
    scenario.omit.includes("second-marker") ? ["insufficientEvidence"] : [],
  );
  expect(driver.failures).toEqual([]);
});

it("warns for Wrecker's knockback five seconds before the cast ends and clears it on unseal", () => {
  const driver = enter("ew-dungeon-vanaspati", "3CA", "FAD");
  const knockback =
    "StartsCasting 14:40000001:Terminus Wrecker:623C:Aether Spray:E0000000::9.40:0:0:0:0";
  driver.log(1000, knockback);
  expect(driver.tick(5399).alerts).toEqual([]);
  expect(driver.tick(5400).alerts).toMatchObject([{ messageKey: "global.knockback", dueMs: 5400 }]);
  driver.log(70000, knockback);
  driver.log(71000, "SystemLogMessage 29:80000001:7DE:0:0:0");
  expect(driver.tick(74400).alerts).toEqual([]);
  expect(driver.failures).toEqual([]);
});
