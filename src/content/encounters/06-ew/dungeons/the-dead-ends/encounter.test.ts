import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import sourceTimeline from "$project/tests/fixtures/cactbot/the_dead_ends.txt?raw";
import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

import timeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "ew-dungeon-the-dead-ends");
if (entry === undefined) {
  throw new Error("Missing The Dead Ends registration");
}

const document = timelineDocument.read(timeline);
const player = { id: "10000001", name: "Player" };
const partyMember = { id: "10000002", name: "Other Player" };
const grebuloff = { id: "40000001", name: "Caustic Grebuloff" };
const peacekeeper = { id: "40000002", name: "Peacekeeper" };
const rala = { id: "40000003", name: "Ra-la" };
const seal = (id: string) => `SystemLogMessage 29:80000001:7DC:0:${id}:F`;
const start = (job: number = jobIds.WHM, logLanguage = "en") => {
  const driver = encounterDriver(entry, "dead-ends", logLanguage);
  driver.next(combatInput.zone(1, 0, "3CD"));
  driver.next({ kind: "playerSnapshot", elapsedMs: 1, playerId: player.id, job });
  driver.log(10, "260 104:0:0:0:0");
  driver.log(20, "260 104:0:1:0:1");
  return driver;
};

const rotations = [
  {
    boss: "grebuloff",
    arena: "1008",
    source: grebuloff.name,
    abilityId: "653D",
    arenaMs: 1_000_000,
    rotationMs: 1_050_200,
    repeatMs: 1_150_400,
    endMs: 2_000_000,
    nextId: "certain-solitude-10554",
    tailId: "certain-solitude-11556",
    nextDelayMs: 5200,
  },
  {
    boss: "peacekeeper",
    arena: "1009",
    source: peacekeeper.name,
    abilityId: "654D",
    arenaMs: 2_000_000,
    rotationMs: 2_077_300,
    repeatMs: 2_203_900,
    endMs: 3_000_000,
    nextId: "electromagnetic-repellant-20834",
    tailId: "electromagnetic-repellant-22100",
    nextDelayMs: 6100,
  },
  {
    boss: "ra-la",
    arena: "100A",
    source: rala.name,
    abilityId: "6554",
    arenaMs: 3_000_000,
    rotationMs: 3_149_400,
    repeatMs: 3_250_700,
    endMs: Infinity,
    nextId: "lamellar-light-31564",
    tailId: "lamellar-light-32577",
    nextDelayMs: 7000,
  },
];

it.each(rotations)("preserves $boss's source schedule and synchronization", (scenario) => {
  const { boss, arenaMs, rotationMs, repeatMs, endMs } = scenario;
  const parsed = parseTimeline({ path: "the_dead_ends.txt", source: sourceTimeline });
  expect(parsed.diagnostics).toEqual([]);
  const rows = parsed.rows.filter((row) => row.kind === "event");
  const opening = document.phases.find(({ id }) => id === `${boss}/opening`);
  const rotation = document.phases.find(({ id }) => id === `${boss}/rotation`);
  if (opening === undefined || rotation === undefined) {
    throw new Error("Missing The Dead Ends rotation for " + boss);
  }
  scheduleMatches(
    rows.filter(({ atMs }) => atMs > arenaMs && atMs < rotationMs),
    opening,
    arenaMs,
  );
  const body = rows.filter(({ atMs }) => atMs >= rotationMs && atMs < endMs);
  for (const row of body) {
    if (row.atMs === rotationMs || row.atMs === repeatMs) {
      row.signal = undefined;
    }
  }
  scheduleMatches(body, rotation, rotationMs);
});

const fresh = timelineRuntime.create(document);
const upcoming = (frame: typeof fresh) =>
  timelineRuntime.project(frame, { horizonMs: 20000, maxRows: 25 }).rows;

it.each(rotations)(
  "starts $boss's clock only on the seal and retains its timed rotation",
  (scenario) => {
    const { boss, arena, arenaMs, rotationMs, abilityId, source } = scenario;
    const rotationAtMs = rotationMs - arenaMs;
    expect(advance(fresh, rotationAtMs, "Ability", { id: abilityId, source }).running).toBe(false);
    const opened = advance(fresh, 0, "SystemLogMessage", { id: "7DC", param1: arena });
    expect(opened.phaseId).toBe(`${boss}/opening`);
    expect(
      advance(opened, rotationAtMs - 1, "Ability", { id: abilityId, source: "Other actor" })
        .phaseId,
    ).toBe(`${boss}/opening`);
    expect(advance(opened, rotationAtMs).phaseId).toBe(`${boss}/rotation`);
    const observed = advance(opened, rotationAtMs - 100, "Ability", { id: abilityId, source });
    expect(upcoming(observed)).toContainEqual(
      expect.objectContaining({
        eventId: `${boss}/rotation/${scenario.nextId}`,
        remainingMs: scenario.nextDelayMs,
      }),
    );
  },
);

it.each(rotations)("replays $boss's observed and missed repeats", (scenario) => {
  const { boss, arena, arenaMs, rotationMs, repeatMs, abilityId, source, nextDelayMs } = scenario;
  const opened = advance(fresh, 0, "SystemLogMessage", { id: "7DC", param1: arena });
  const signal = { id: abilityId, source };
  const rotation = advance(opened, rotationMs - arenaMs, "Ability", signal);
  const repeatAtMs = repeatMs - arenaMs;
  for (const atMs of [repeatAtMs - 50001, repeatAtMs + 50000]) {
    const outside = advance(rotation, atMs, "Ability", signal);
    expect(outside.scopes.map(({ id }) => id)).toEqual(rotation.scopes.map(({ id }) => id));
  }
  for (const atMs of [repeatAtMs - 50000, repeatAtMs + 100, repeatAtMs + 49999]) {
    const restarted = advance(rotation, atMs, "Ability", signal);
    expect(upcoming(restarted)).toContainEqual(
      expect.objectContaining({
        eventId: `${boss}/rotation/${scenario.nextId}`,
        remainingMs: nextDelayMs,
      }),
    );
  }
  const missed = advance(rotation, repeatAtMs + 100);
  expect(upcoming(missed)).toContainEqual(
    expect.objectContaining({
      eventId: `${boss}/rotation/${scenario.tailId}`,
      remainingMs: nextDelayMs - 100,
    }),
  );
});

it.each([
  {
    run: "complete",
    opening: true,
    firstCast: true,
    later: true,
    initial: ["global.goLeft"],
    last: "global.goRight",
  },
  {
    run: "first cast omitted",
    opening: true,
    firstCast: false,
    later: true,
    initial: [],
    last: "global.goRight",
  },
  {
    run: "center evidence omitted",
    opening: false,
    firstCast: true,
    later: true,
    initial: ["dodgeCleave"],
    last: "global.goRight",
  },
  {
    run: "edge evidence omitted",
    opening: true,
    firstCast: false,
    later: false,
    initial: [],
    last: "dodgeCleave",
  },
  {
    run: "confirmed center cast and missing Lifesbreath",
    opening: true,
    firstCast: true,
    later: false,
    initial: ["global.goLeft"],
    last: "global.goRight",
  },
  {
    run: "both observations omitted",
    opening: false,
    firstCast: true,
    later: false,
    initial: ["dodgeCleave"],
    last: "dodgeCleave",
  },
])("uses current Loving Embrace evidence with $run", (scenario) => {
  const driver = start();
  driver.log(100, seal("100A"));
  // The earlier Lifesbreath does not identify the later edge cleaves.
  driver.log(67900, combatInput.action("6554", rala));
  if (scenario.opening) {
    driver.log(82100, combatInput.action("6559", rala, { targetIndex: 1, targetCount: 3 }));
  }
  if (scenario.firstCast) {
    driver.log(90300, combatInput.cast("6557", rala));
  }
  expect(driver.alerts.map(({ messageKey }) => messageKey)).toEqual(scenario.initial);
  if (scenario.later) {
    driver.log(149500, combatInput.action("6554", rala));
  }
  expect(driver.log(155700, combatInput.cast("6557", rala)).alerts).toMatchObject([
    { messageKey: scenario.last, dueMs: 155700 },
  ]);
  expect(driver.failures).toEqual([]);
});

it("uses the opening Benevolence cast even when its effect is missing", () => {
  const driver = start();
  driver.log(100, seal("100A"));
  expect(driver.log(80600, combatInput.cast("655A", rala, player)).alerts).toMatchObject([
    { messageKey: "global.stackOnYou" },
  ]);
  expect(driver.log(90300, combatInput.cast("6557", rala)).alerts).toMatchObject([
    { messageKey: "global.goLeft" },
  ]);
  expect(driver.failures).toEqual([]);
});

it.each([
  {
    input: "cast on another player",
    atMs: 134400,
    line: combatInput.cast("655C", rala, partyMember),
    keys: [],
  },
  {
    input: "cast on the local player",
    atMs: 134400,
    line: combatInput.cast("655C", rala, player),
    keys: ["global.spread"],
  },
  {
    input: "effect without a cast",
    atMs: 135900,
    line: combatInput.action("655B", rala, { targetIndex: 1, targetCount: 3 }),
    keys: [],
  },
])("uses Still Embrace $input without a seal or Lifesbreath", ({ atMs, line, keys }) => {
  const driver = start();
  expect(driver.log(atMs, line).alerts.map(({ messageKey }) => messageKey)).toEqual(keys);
  expect(driver.log(155700, combatInput.cast("6557", rala)).alerts).toMatchObject([
    { messageKey: "global.goRight" },
  ]);
  expect(driver.upcoming()).toEqual([]);
  expect(driver.failures).toEqual([]);
});

it("uses the left-cast variant and drops directional evidence after a wipe", () => {
  const driver = start();
  driver.log(100, seal("100A"));
  driver.log(82100, combatInput.action("6559", rala));
  expect(driver.log(90300, combatInput.cast("6558", rala)).alerts).toMatchObject([
    { messageKey: "global.goRight" },
  ]);
  driver.log(149500, combatInput.action("6554", rala, { targetIndex: 1, targetCount: 3 }));
  expect(driver.log(155700, combatInput.cast("6558", rala)).alerts).toMatchObject([
    { messageKey: "global.goLeft" },
  ]);
  driver.log(180000, "SystemLogMessage 29:80000001:7DE:0:100A:F");
  driver.log(180900, combatInput.action("6554", rala));
  expect(driver.log(181000, combatInput.cast("6558", rala)).alerts).toMatchObject([
    { messageKey: "dodgeCleave" },
  ]);
  expect(driver.upcoming()).toEqual([]);
  expect(driver.failures).toEqual([]);
});

it.each([
  { previousStep: "opening", nextSealMs: 130000 },
  { previousStep: "rotation", nextSealMs: 215000 },
])(
  "uses the fresh pull after a seal while the old $previousStep is active",
  ({ previousStep, nextSealMs }) => {
    const driver = start();
    const rightCleave = combatInput.cast("6557", rala);
    const benevolence = combatInput.action("6559", rala);
    const lifesbreath = combatInput.action("6554", rala);
    driver.log(100, seal("100A"));
    driver.log(82100, benevolence);
    expect(driver.log(90300, rightCleave).alerts).toMatchObject([{ messageKey: "global.goLeft" }]);
    if (previousStep === "rotation") {
      driver.log(149500, lifesbreath);
    }
    // The intervening wipe and combat exit are absent, but the next seal is observed.
    driver.log(nextSealMs - 5000, "260 104:0:1:0:1");
    const sealed = driver.log(nextSealMs, seal("100A"));
    expect(sealed.structured?.frame.phaseId).toBe("ra-la/opening");
    const earlyBreath = driver.log(nextSealMs + 67800, lifesbreath);
    expect(earlyBreath.structured?.frame.phaseId).toBe("ra-la/opening");
    driver.log(nextSealMs + 82000, benevolence);
    expect(driver.log(nextSealMs + 90200, rightCleave).alerts).toMatchObject([
      { messageKey: "global.goLeft", dueMs: nextSealMs + 90200 },
    ]);
    expect(driver.failures).toEqual([]);
  },
);

it.each([
  {
    boss: "grebuloff",
    arena: "1008",
    retryMs: 45000,
    rotationDelayMs: 50200,
    firstEventId: "grebuloff/opening/miasmata-10181",
    firstDelayMs: 18100,
  },
  {
    boss: "peacekeeper",
    arena: "1009",
    retryMs: 70000,
    rotationDelayMs: 77300,
    firstEventId: "peacekeeper/opening/decimation-20120",
    firstDelayMs: 12000,
  },
])("restarts $boss's opening clock on an observed retry seal", (scenario) => {
  const { boss, arena, retryMs, rotationDelayMs, firstEventId, firstDelayMs } = scenario;
  const driver = start();
  const firstSealMs = 100;
  driver.log(firstSealMs, seal(arena));
  // The intervening wipe and combat exit are absent.
  driver.log(retryMs - 5000, "260 104:0:1:0:1");
  driver.log(retryMs, seal(arena));
  expect(driver.upcoming()).toContainEqual(
    expect.objectContaining({ id: firstEventId, remainingMs: firstDelayMs }),
  );
  expect(driver.tick(firstSealMs + rotationDelayMs).structured?.frame.phaseId).toBe(
    `${boss}/opening`,
  );
  expect(driver.tick(retryMs + rotationDelayMs).structured?.frame.phaseId).toBe(`${boss}/rotation`);
  expect(driver.failures).toEqual([]);
});

it("warns the actual Certain Solitude target on line 21", () => {
  const driver = start();
  const other = combatInput.action("6EBD", grebuloff, {
    target: partyMember,
    actionSequence: "100",
  });
  const local = combatInput.action("6EBD", grebuloff, { target: player, actionSequence: "101" });
  expect(driver.log(100, other).alerts).toEqual([]);
  expect(driver.log(200, local).alerts).toMatchObject([
    { messageKey: "global.doritoStack", dueMs: 200 },
  ]);
  expect(driver.failures).toEqual([]);
});

it("warns the local player on the later Certain Solitude target row of the same action", () => {
  const driver = start();
  const row = (target: typeof player, targetIndex: number) =>
    combatInput.action("6EBD", grebuloff, {
      actionSequence: "100",
      target,
      targetIndex,
      targetCount: 2,
    });
  expect(driver.log(100, row(partyMember, 0)).alerts).toEqual([]);
  expect(driver.log(100, row(player, 1)).alerts).toMatchObject([
    { messageKey: "global.doritoStack", dueMs: 100 },
  ]);
  expect(driver.failures).toEqual([]);
});

it.each([
  { job: jobIds.WHM, target: player, key: "tankLaserOnYou", severity: "alert" },
  {
    job: jobIds.WHM,
    target: partyMember,
    key: "tankLaserOnPlayer",
    severity: "alert",
    values: { player: partyMember.name },
  },
  { job: jobIds.WHM, target: undefined, key: "tankLaser", severity: "info" },
])("announces Elimination as $key", ({ job, target, key, severity, values }) => {
  const driver = start(job);
  const { alerts } = driver.log(100, combatInput.cast("654F", peacekeeper, target));
  expect(alerts).toMatchObject([{ messageKey: key, severity }]);
  expect(alerts[0]?.values).toEqual(values);
});

it("gives a named info warning to non-healers when Elimination targets another player", async () => {
  const driver = start(jobIds.DRG);
  const cast = driver.log(100, combatInput.cast("654F", peacekeeper, partyMember));
  expect(cast.alerts).toMatchObject([
    {
      messageKey: "avoidLaserOnPlayer",
      speechKey: "avoidLaserOnPlayer",
      severity: "info",
      dueMs: 100,
      values: { player: partyMember.name },
    },
  ]);
  const locale = await content.createI18n("en", entry.catalogs);
  const values = cast.alerts[0]?.values;
  expect(content.translate(locale, "avoidLaserOnPlayer", { language: "en", values }).text).toBe(
    "Avoid Laser on Other Player",
  );
  expect(content.translate(locale, "avoidLaserOnPlayer", { language: "ko", values }).text).toBe(
    "탱커 레이저 피하기: Other Player",
  );
  expect(driver.failures).toEqual([]);
});

it("keeps Elimination neutral while the player's identity is unknown", () => {
  const driver = encounterDriver(entry, "dead-ends");
  driver.next(combatInput.zone(1, 0, "3CD"));
  const laser = combatInput.cast("654F", peacekeeper, player);
  expect(driver.log(100, laser).alerts).toMatchObject([
    { messageKey: "tankLaser", severity: "info" },
  ]);
  driver.next({ kind: "playerSnapshot", elapsedMs: 200, playerId: player.id, job: jobIds.WAR });
  expect(driver.log(300, laser).alerts).toMatchObject([
    { messageKey: "tankLaserOnYou", severity: "alert" },
  ]);
  expect(driver.failures).toEqual([]);
});

it("keeps Elimination neutral after learning the player's ID and before learning their role", () => {
  const driver = encounterDriver(entry, "dead-ends");
  driver.next(combatInput.zone(1, 0, "3CD"));
  driver.log(50, "ChangePrimaryPlayer 02:10000001:Player");
  const laser = combatInput.cast("654F", peacekeeper, partyMember);
  expect(driver.log(100, laser).alerts).toMatchObject([
    { messageKey: "tankLaser", severity: "info", dueMs: 100 },
  ]);
  driver.next({ kind: "playerSnapshot", elapsedMs: 200, playerId: player.id, job: jobIds.DRG });
  expect(driver.log(300, laser).alerts).toMatchObject([
    { messageKey: "avoidLaserOnPlayer", severity: "info", dueMs: 300 },
  ]);
  expect(driver.failures).toEqual([]);
});

it.each([
  { actor: grebuloff, abilityId: "653C", castAtMs: 13100 },
  { actor: peacekeeper, abilityId: "6550", castAtMs: 7000 },
  { actor: rala, abilityId: "655E", castAtMs: 8500 },
])("announces $actor.name's raidwide without a seal", ({ actor, abilityId, castAtMs }) => {
  const driver = start();
  const cast = driver.log(castAtMs, combatInput.cast(abilityId, actor));
  expect(cast.alerts).toMatchObject([{ messageKey: "global.aoe", dueMs: castAtMs }]);
  const hit = driver.log(castAtMs + 5000, combatInput.action(abilityId, actor));
  expect(hit.alerts).toEqual([]);
  expect(hit.structured?.frame).toMatchObject({ running: false });
  expect(driver.upcoming()).toEqual([]);
});

it("closes the previous arena on combat exit and recognizes Korean sources in the next arena", () => {
  const driver = start(jobIds.WHM, "ko");
  driver.log(100, seal("1008"));
  driver.log(170000, "260 104:0:0:0:1");
  expect(driver.upcoming()).toEqual([]);
  driver.log(180000, "260 104:0:1:0:1");
  driver.log(190000, seal("1009"));
  const boss = { ...peacekeeper, name: "평화수호자" };
  const cast = driver.log(197000, combatInput.cast("6550", boss));
  expect(cast.alerts).toMatchObject([{ messageKey: "global.aoe", dueMs: 197000 }]);
  expect(cast.structured?.frame.phaseId).toBe("peacekeeper/opening");
  expect(driver.failures).toEqual([]);
});

it.each([
  { job: jobIds.WHM, keys: ["global.esunaPlayer", "healPlayerToFull"] },
  { job: jobIds.DRG, keys: [] },
])("distinguishes Esuna from full healing for job $job", ({ job, keys }) => {
  const driver = start(job);
  driver.log(100, combatInput.gain("B95", grebuloff, partyMember));
  driver.log(200, combatInput.gain("6E9", rala, partyMember));
  expect(driver.alerts.map(({ messageKey }) => messageKey)).toEqual(keys);
  for (const alert of driver.alerts) {
    expect(alert.values).toEqual({ player: partyMember.name });
  }
});

it("renders the source labels and the neutral cleave warning in both languages", async () => {
  const locale = await content.createI18n("en", entry.catalogs);
  expect(content.translateTimeline(locale, "No Future (circles)", { language: "en" }).text).toBe(
    "No Future (circles)",
  );
  expect(content.translateTimeline(locale, "No Future (circles)", { language: "ko" }).text).toBe(
    "미래는 없다 (장판)",
  );
  expect(content.translate(locale, "dodgeCleave", { language: "en" }).text).toBe("Dodge Cleave");
  expect(content.translate(locale, "dodgeCleave", { language: "ko" }).text).toBe(
    "부채꼴 공격 피하기",
  );
});
