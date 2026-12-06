import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import ktisisSource from "$project/tests/fixtures/cactbot/ktisis_hyperboreia.txt?raw";
import aitiascopeSource from "$project/tests/fixtures/cactbot/the_aitiascope.txt?raw";
import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import ktisisTimeline from "./ktisis-hyperboreia/timeline.kdl?raw";
import aitiascopeTimeline from "./the-aitiascope/timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const ktisis = timelineDocument.read(ktisisTimeline);
const aitiascope = timelineDocument.read(aitiascopeTimeline);
const seal = (document: typeof ktisis, param1: string) =>
  advance(timelineRuntime.create(document), 0, "SystemLogMessage", { id: "7DC", param1 });
const project = (frame: ReturnType<typeof seal>, horizonMs: number) =>
  timelineRuntime.project(frame, { horizonMs, maxRows: 30 });
const effect = (frame: ReturnType<typeof seal>, atMs: number, id: string, source: string) =>
  advance(frame, atMs, "Ability", { id, source });
const ladon = { id: "40000001", name: "Ladon Lord" };
const amon = "Amon the Undying";

it.each([
  {
    document: ktisis,
    arena: "EB6",
    boss: "lyssa",
    abilityId: "631F",
    source: "Ice Pillar",
    firstMs: 132500,
    repeatMs: 208600,
    nextDelayMs: 1300,
    observedId: "heavy-smash-1338",
    missedId: "heavy-smash-2099",
  },
  {
    document: ktisis,
    arena: "EB7",
    boss: "ladon",
    abilityId: "6484",
    source: ladon.name,
    firstMs: 74400,
    repeatMs: 158800,
    nextDelayMs: 3000,
    observedId: "pyric-sphere-10774",
    missedId: "pyric-sphere-11618",
  },
  {
    document: ktisis,
    arena: "EB8",
    boss: "hermes",
    abilityId: "6522",
    source: "Hermes",
    firstMs: 46600,
    repeatMs: 204900,
    nextDelayMs: 8100,
    observedId: "cosmic-kiss-20547",
    missedId: "cosmic-kiss-22130",
  },
  {
    document: aitiascope,
    arena: "F98",
    boss: "livia",
    abilityId: "644B",
    source: "Livia the Undeterred",
    firstMs: 79000,
    repeatMs: 240000,
    nextDelayMs: 4900,
    observedId: "ignis-amoris-10839",
    missedId: "ignis-amoris-12449",
  },
  {
    document: aitiascope,
    arena: "F99",
    boss: "rhitahtyn",
    abilityId: "6458",
    source: "Rhitahtyn the Unshakable",
    firstMs: 105600,
    repeatMs: 210100,
    nextDelayMs: 6300,
    observedId: "vexillatio-21119",
    missedId: "vexillatio-22164",
  },
])("preserves $boss's rotation timing with an observed or missed restart", (scenario) => {
  const { boss, firstMs, repeatMs, abilityId, source, nextDelayMs } = scenario;
  const opened = seal(scenario.document, scenario.arena);
  expect(advance(opened, firstMs - 1).phaseId).toBe(`${boss}/opening`);
  expect(effect(opened, firstMs - 10, abilityId, "Other actor").phaseId).toBe(`${boss}/opening`);
  expect(advance(opened, firstMs).phaseId).toBe(`${boss}/rotation`);

  const rotation = effect(opened, firstMs, abilityId, source);
  const lateByMs = 100;
  const observed = effect(rotation, repeatMs + lateByMs, abilityId, source);
  expect(project(observed, 10000).rows).toContainEqual(
    expect.objectContaining({
      eventId: `${boss}/rotation/${scenario.observedId}`,
      remainingMs: nextDelayMs,
    }),
  );
  const missed = advance(rotation, repeatMs + lateByMs);
  expect(project(missed, 10000).rows).toContainEqual(
    expect.objectContaining({
      eventId: `${boss}/rotation/${scenario.missedId}`,
      remainingMs: nextDelayMs - lateByMs,
    }),
  );
});

it("uses the later movement as Rhitahtyn's rotation anchor", () => {
  const opened = seal(aitiascope, "F99");
  const early = effect(opened, 65700, "6458", "Rhitahtyn the Unshakable");
  expect(early.phaseId).toBe("rhitahtyn/opening");
  const rotation = effect(early, 105600, "6458", "Rhitahtyn the Unshakable");
  const movement = effect(rotation, 150600, "6458", "Rhitahtyn the Unshakable");
  expect(project(movement, 10000).rows).toContainEqual(
    expect.objectContaining({
      eventId: "rhitahtyn/rotation/shrapnel-shell-21558",
      remainingMs: 5200,
    }),
  );
});

it("closes Rhitahtyn's repeat window before the later movement to the center", () => {
  const source = "Rhitahtyn the Unshakable";
  const opened = seal(aitiascope, "F99");
  const rotation = effect(opened, 105600, "6458", source);

  const lastRepeat = effect(rotation, 235099, "6458", source);
  expect(project(lastRepeat, 10000).rows).toContainEqual(
    expect.objectContaining({ eventId: "rhitahtyn/rotation/vexillatio-21119", remainingMs: 6300 }),
  );
  const closed = effect(rotation, 235100, "6458", source);
  expect(project(closed, 10000).rows).toEqual([
    expect.objectContaining({
      eventId: "rhitahtyn/rotation/shield-skewer-22367",
      remainingMs: 1600,
    }),
    expect.objectContaining({ eventId: "rhitahtyn/rotation/middle-22398", remainingMs: 4700 }),
  ]);

  const center = effect(rotation, 239800, "6458", source);
  expect(project(center, 10000).rows).toEqual([
    expect.objectContaining({ eventId: "rhitahtyn/rotation/middle-22398", remainingMs: 0 }),
  ]);
});

it.each([
  ["645D", "strophe", 3000],
  ["645A", "thundaga", 5000],
] as const)(
  "selects Amon's %s order, joins at Eruption and lets the next cast choose again",
  (id, route, firstDelay) => {
    const opened = seal(aitiascope, "F9A");
    expect(advance(opened, 109000, "StartsUsing", { id, source: amon }).phaseId).toBe(
      "amon/opening",
    );
    const preview = project(advance(opened, 111000), 15000).alternatives;
    expect(preview.map(({ atMs, rows }) => [atMs, rows[0]?.remainingMs])).toEqual([
      [119200, 11200],
      [119200, 13200],
    ]);
    const selected = advance(opened, 119200, "StartsUsing", { id, source: amon });
    expect(selected.phaseId).toBe(`amon/order/pattern/${route}`);
    expect(project(selected, 6000).rows[0]?.remainingMs).toBe(firstDelay);
    expect(advance(selected, 206299).phaseId).toBe(selected.phaseId);
    expect(advance(selected, 206300).phaseId).toBe("amon/eruption");
    const common = effect(selected, 206300, "6085", amon);
    const nextId = id === "645D" ? "645A" : "645D";
    const next = advance(common, 267300, "StartsUsing", { id: nextId, source: amon });
    expect(next.phaseId).toBe(
      id === "645D" ? "amon/order/pattern/thundaga" : "amon/order/pattern/strophe",
    );
  },
);

it("withholds Amon's order and recovers from either shared Eruption observation", () => {
  const opened = seal(aitiascope, "F9A");
  expect(effect(opened, 93000, "6468", amon).phaseId).toBe("amon/opening");
  const missed = advance(opened, 180000);
  const forecast = project(missed, 90000);
  expect(missed.phaseId).toBe("amon/order");
  expect(forecast.rows).toEqual([]);
  expect(forecast.alternatives.map(({ state }) => state)).toEqual(["unresolved", "unresolved"]);
  expect(effect(missed, 206300, "6085", "Other actor").phaseId).toBe("amon/order");
  expect(effect(missed, 206300, "6085", amon).phaseId).toBe("amon/eruption");
  const recovered = effect(missed, 210300, "6468", amon);
  expect(recovered.phaseId).toBe("amon/eruption");
  expect(project(recovered, 20000).rows).toContainEqual(
    expect.objectContaining({
      eventId: "amon/eruption/left-firaga-forte-right-firaga-forte-42205",
      remainingMs: 10200,
    }),
  );
});

it.each([
  ["645D", 159800],
  ["645A", 162700],
] as const)("rejects Amon's later %s as an opening selector", (id, laterCastMs) => {
  const opened = seal(aitiascope, "F9A");
  expect(advance(opened, 149199, "StartsUsing", { id, source: amon }).phaseId).toContain(
    "amon/order/pattern/",
  );
  expect(advance(opened, 149200, "StartsUsing", { id, source: amon }).phaseId).toBe("amon/order");
  const missed = advance(opened, laterCastMs, "StartsUsing", { id, source: amon });
  expect(missed.phaseId).toBe("amon/order");
  expect(effect(missed, 206300, "6085", amon).phaseId).toBe("amon/eruption");
});

function registration(id: string) {
  const entry = registry.find((candidate) => candidate.id === id);
  if (entry === undefined) {
    throw new Error(`Missing dungeon registration: ${id}`);
  }
  return entry;
}

const ktisisSealCases = [
  {
    arena: "EB6",
    source: "Lyssa",
    castId: "625E",
    hitMs: 10700,
    alert: "global.tankBusterOnYou",
    followUps: [
      { atMs: 70600, abilityId: "625E" },
      { atMs: 132500, abilityId: "631F", source: "Ice Pillar" },
    ],
    rotation: "lyssa/rotation",
  },
  {
    arena: "EB7",
    source: "Ladon Lord",
    castId: "648F",
    hitMs: 10300,
    alert: "global.tankBusterOnYou",
    followUps: [
      { atMs: 45300, abilityId: "6484" },
      { atMs: 74400, abilityId: "6484" },
      { atMs: 146300, abilityId: "648F" },
    ],
    rotation: "ladon/rotation",
  },
  {
    arena: "EB8",
    source: "Hermes",
    castId: "651E",
    hitMs: 13100,
    alert: "global.aoe",
    followUps: [
      { atMs: 46600, abilityId: "6522" },
      { atMs: 105000, abilityId: "651E" },
    ],
    rotation: "hermes/rotation",
  },
];

function replayKtisisOpening(scenario: (typeof ktisisSealCases)[number], arenaSeal?: string) {
  const driver = encounterDriver(registration("ew-dungeon-ktisis-hyperboreia"), "ktisis");
  const player = { id: "10000001", name: "Player" };
  const boss = { id: "40000003", name: scenario.source };
  driver.next({ kind: "zoneSnapshot", zoneId: "3CE", elapsedMs: 0 });
  driver.log(1, "ChangePrimaryPlayer 02:10000001:Player");
  driver.log(10, "260 104:0:0:0:0");
  driver.log(20, "260 104:0:1:0:1");
  const sealAtMs = 100;
  if (arenaSeal !== undefined) {
    driver.log(sealAtMs, `SystemLogMessage 29:80000001:7DC:0:${arenaSeal}:F`);
  }

  const castAtMs = sealAtMs + scenario.hitMs - 1500;
  const cast = driver.log(castAtMs, combatInput.cast(scenario.castId, boss, player));
  const hit = driver.log(sealAtMs + scenario.hitMs, combatInput.action(scenario.castId, boss));
  const followUps = scenario.followUps.map(({ atMs, abilityId, source }) => {
    const actor = source === undefined ? boss : { id: "40000004", name: source };
    return driver.log(sealAtMs + atMs, combatInput.action(abilityId, actor));
  });
  return { driver, castAtMs, cast, hit, followUps };
}

it.each(ktisisSealCases)(
  "keeps $source's cast warning and withholds the forecast without a seal",
  (scenario) => {
    const withoutSeal = replayKtisisOpening(scenario);
    const withSeal = replayKtisisOpening(scenario, scenario.arena);
    for (const { cast, castAtMs, hit, driver } of [withoutSeal, withSeal]) {
      expect(cast.alerts).toMatchObject([{ messageKey: scenario.alert, dueMs: castAtMs }]);
      expect(hit.alerts).toEqual([]);
      expect(driver.failures).toEqual([]);
    }

    for (const frame of [withoutSeal.cast, withoutSeal.hit, ...withoutSeal.followUps]) {
      expect(frame.structured?.frame).toMatchObject({ running: false });
    }
    expect(withoutSeal.followUps.flatMap((frame) => frame.alerts)).toEqual([]);
    expect(withoutSeal.driver.upcoming()).toEqual([]);
    expect(withSeal.driver.session.structured?.frame).toMatchObject({
      running: true,
      phaseId: scenario.rotation,
    });
  },
);

it.each([
  {
    name: "complete",
    missCentering: false,
    missLaterHead: false,
    expected: ["global.awayFromFront", "backRight"],
  },
  {
    name: "missing first centering",
    missCentering: true,
    missLaterHead: false,
    expected: ["backRight"],
  },
  {
    name: "missing one later head",
    missCentering: false,
    missLaterHead: true,
    expected: ["global.awayFromFront"],
  },
  { name: "both observations missing", missCentering: true, missLaterHead: true, expected: [] },
])("resolves Ladon's two breaths using current evidence with $name", (scenario) => {
  const entry = registration("ew-dungeon-ktisis-hyperboreia");
  const driver = encounterDriver(entry, "ktisis");
  driver.next({ kind: "zoneSnapshot", zoneId: "3CE", elapsedMs: 0 });
  driver.log(10, "260 104:0:0:0:0");
  driver.log(20, "260 104:0:1:0:1");
  driver.log(100, "SystemLogMessage 29:80000001:7DC:0:EB7:F");
  driver.log(19400, combatInput.gain("AFC", ladon, ladon));
  if (!scenario.missCentering) {
    driver.log(25600, combatInput.action("6485", ladon, { targetIndex: 1, targetCount: 3 }));
    driver.log(25601, combatInput.action("6485", ladon, { targetIndex: 2, targetCount: 3 }));
  }
  expect(driver.tick(27599).alerts).toEqual([]);
  expect(driver.tick(27600).alerts.map(({ messageKey }) => messageKey)).toEqual(
    scenario.missCentering ? [] : ["global.awayFromFront"],
  );
  // A head status can precede the boundary that moves the clock out of the opening.
  driver.log(45399, combatInput.gain("AFC", ladon, ladon));
  driver.log(51700, combatInput.action("6485", ladon));
  if (!scenario.missLaterHead) {
    // The final head arrives while the call is pending.
    driver.log(52000, combatInput.gain("AFD", ladon, ladon));
  }
  driver.tick(53700);
  expect(driver.alerts.map(({ messageKey }) => messageKey)).toEqual(scenario.expected);
  expect(driver.failures).toEqual([]);
});

it("interprets the shared tank marker as a cleave only after Hermes is observed", () => {
  const entry = registration("ew-dungeon-ktisis-hyperboreia");
  const driver = encounterDriver(entry, "ktisis");
  driver.next({ kind: "zoneSnapshot", zoneId: "3CE", elapsedMs: 0 });
  driver.log(1, "ChangePrimaryPlayer 02:10000001:Player");
  const marker = "TargetIcon 1B:10000001:Player:0000:0000:00DA:0000:0000:0000";
  expect(driver.log(100, marker).alerts).toEqual([]);
  const hermes = { id: "40000003", name: "Hermes" };
  driver.log(200, combatInput.cast("651E", hermes));
  expect(driver.log(300, marker).alerts).toMatchObject([{ messageKey: "global.tankCleaveOnYou" }]);
});

it("recognizes Hermes's shared marker after his arena seals even without Trismegistos", () => {
  const driver = encounterDriver(registration("ew-dungeon-ktisis-hyperboreia"), "ktisis");
  driver.next({ kind: "zoneSnapshot", zoneId: "3CE", elapsedMs: 0 });
  driver.log(1, "ChangePrimaryPlayer 02:10000001:Player");
  const marker = "TargetIcon 1B:10000001:Player:0000:0000:00DA:0000:0000:0000";
  driver.log(100, "SystemLogMessage 29:80000001:7DC:0:EB7:F");
  expect(driver.log(200, marker).alerts).toEqual([]);
  driver.log(1000, "SystemLogMessage 29:80000001:7DC:0:EB8:F");
  expect(driver.log(38900, marker).alerts).toMatchObject([
    { messageKey: "global.tankCleaveOnYou" },
  ]);
});

it("accepts either Dreams of Ice log family and warns only once for one action", () => {
  const entry = registration("ew-dungeon-the-aitiascope");
  const driver = encounterDriver(entry, "aitiascope");
  driver.next({ kind: "zoneSnapshot", zoneId: "3D2", elapsedMs: 0 });
  const ysayle = { id: "40000001", name: "Ysayle's Spirit" };
  driver.log(100, combatInput.action("6C6C", ysayle));
  driver.log(2100, combatInput.action("6C6C", ysayle, { targetIndex: 1, targetCount: 3 }));
  driver.log(2101, combatInput.action("6C6C", ysayle, { targetIndex: 2, targetCount: 3 }));
  expect(driver.alerts.map(({ messageKey, dueMs }) => [messageKey, dueMs])).toEqual([
    ["hideBehindIce", 100],
    ["hideBehindIce", 2100],
  ]);
});

it.each([
  ["Pyric Breath #2", "ew-dungeon-ktisis-hyperboreia", "Pyric Breath #2", "연소 숨결 #2"],
  [
    "Thundaga Forte (proximity)",
    "ew-dungeon-the-aitiascope",
    "Thundaga Forte (proximity)",
    "포르테 선더가 (중앙)",
  ],
  [
    "Left Firaga Forte/Right Firaga Forte",
    "ew-dungeon-the-aitiascope",
    "Left/Right Firaga Forte",
    "왼쪽 포르테 파이가/오른쪽 포르테 파이가",
  ],
  ["Left Firaga Forte", "ew-dungeon-the-aitiascope", "Left Firaga Forte", "왼쪽 포르테 파이가"],
  ["Right Firaga Forte", "ew-dungeon-the-aitiascope", "Right Firaga Forte", "오른쪽 포르테 파이가"],
] as const)("renders %s in both languages", async (label, id, english, korean) => {
  const locale = await content.createI18n("en", registration(id).catalogs);
  expect(content.translateTimeline(locale, label, { language: "en" }).text).toBe(english);
  expect(content.translateTimeline(locale, label, { language: "ko" }).text).toBe(korean);
});

type Schedule = readonly [step: string, start: number, end: number, controls?: readonly number[]];
const ktisisSchedules: readonly Schedule[] = [
  ["lyssa/opening", 0, 132500, [0]],
  ["lyssa/rotation", 132500, 1000000, [132500, 208600]],
  ["ladon/first", 1000000, 1045300, [1000000]],
  ["ladon/opening", 1045300, 1074400, [1045300]],
  ["ladon/rotation", 1074400, 2000000, [1074400, 1158800]],
  ["hermes/opening", 2000000, 2046600, [2000000]],
  ["hermes/rotation", 2046600, Infinity, [2046600, 2204900]],
];
const aitiascopeSchedules: readonly Schedule[] = [
  ["livia/opening", 1000000, 1079000, [1000000]],
  ["livia/rotation", 1079000, 2000000, [1079000, 1240000]],
  ["rhitahtyn/opening", 2000000, 2105600, [2000000]],
  ["rhitahtyn/rotation", 2105600, 3000000, [2105600, 2210100]],
  ["amon/opening", 3000000, 3111001, [3000000, 3111000]],
  ["amon/order/pattern/strophe", 4119200, 4206300, [4119200]],
  ["amon/order/pattern/thundaga", 5119200, 5206300, [5119200]],
  ["amon/eruption", 4206300, 4267300, [4206300]],
  ["amon/eruption", 5206300, 5267300, [5206300]],
];
const literalIds = {
  "644[23]": ["6442", "6443"],
  "646[01]": ["6460", "6461"],
};

it.each([
  {
    fixture: "ktisis_hyperboreia.txt",
    source: ktisisSource,
    document: ktisis,
    schedules: ktisisSchedules,
  },
  {
    fixture: "the_aitiascope.txt",
    source: aitiascopeSource,
    document: aitiascope,
    schedules: aitiascopeSchedules,
  },
])("preserves the scheduled rows of $fixture", ({ fixture, source, document, schedules }) => {
  const parsed = parseTimeline({ path: fixture, source });
  expect(parsed.diagnostics).toEqual([]);
  for (const [step, start, end, controls = []] of schedules) {
    const phase = document.phases.find(({ id }) => id === step);
    if (phase === undefined) {
      throw new Error(`Missing timeline step: ${step}`);
    }
    const rows = [];
    for (const row of parsed.rows) {
      if (row.kind !== "event" || row.atMs < start || row.atMs >= end) {
        continue;
      }
      const scoped = { ...row };
      if (controls.includes(row.atMs)) {
        scoped.signal = undefined;
      }
      const pattern = scoped.signal?.fields.id?.[0];
      if (scoped.signal !== undefined && (pattern === "644[23]" || pattern === "646[01]")) {
        scoped.signal = {
          ...scoped.signal,
          fields: { ...scoped.signal.fields, id: literalIds[pattern] },
        };
      }
      if (scoped.beforeMs > 2500) {
        scoped.beforeMs = Math.min(scoped.beforeMs, row.atMs - start);
      }
      rows.push(scoped);
    }
    scheduleMatches(rows, phase, start);
  }
});
