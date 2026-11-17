import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-trial-tsukuyomi-un");
if (registration === undefined) {
  throw new Error("Missing Tsukuyomi Unreal");
}
const entry = registration;
const boss = { id: "40000001", name: "Tsukuyomi" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const wipe = "Director 21:80000000:4000000F:00:00:00:00";

function driver(job: number = jobIds.PLD, language = "en") {
  const run = encounterDriver(entry, "tsukuyomi", language);
  run.next(combatInput.zone(1, 0, "526"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

function start(run: ReturnType<typeof driver>) {
  expect(run.log(10, "260 104:0:1:0:1").structured?.frame.running).toBe(false);
  run.log(50, "260 104:0:0:1:0");
  const frame = run.log(100, "260 104:0:1:0:1").structured?.frame;
  if (frame === undefined) {
    throw new Error("Missing timeline");
  }
  return frame;
}

it.each([
  {
    first: "B130",
    second: "B131",
    path: "lead-first",
    call: "global.stackMarker",
    followup: "lead-of-the-underworld-2104",
    waits: 10400,
  },
  {
    first: "B131",
    second: "B130",
    path: "steel-first",
    call: "global.rolePositions",
    followup: "steel-of-the-underworld-1-5108",
    waits: 10800,
  },
])(
  "selects $path once, then enters adds from the observed Nightbloom",
  ({ first, second, path, call, followup, waits }) => {
    const run = driver();
    const opened = start(run);
    expect(
      timelineRuntime.project(opened, { horizonMs: 50000, maxRows: 25 }).alternatives,
    ).toHaveLength(2);
    const selected = run.log(22000, combatInput.cast(first, boss));
    expect(selected.structured?.frame.phaseId).toBe("opening/main/nightfall/" + path);
    expect(selected.alerts).toMatchObject([{ messageKey: call, dueMs: 22000 }]);
    expect(run.upcoming().find(({ id }) => id.endsWith("/" + followup))?.remainingMs).toBe(waits);
    expect(run.log(42000, combatInput.cast(second, boss)).structured?.frame.phaseId).toBe(
      selected.structured?.frame.phaseId,
    );
    const adds = run.log(83000, combatInput.cast("B13B", boss));
    expect(adds.structured?.frame.phaseId).toBe("adds/waves");
    expect(run.upcoming().find(({ id }) => id.endsWith("/nightbloom-8059"))?.remainingMs).toBe(
      5900,
    );
  },
);

it.each([
  {
    name: "Tsukuyomi",
    language: "en",
    action: "B15C",
    target: "moon/crescent",
    next: "targetable-11199",
    delay: 5800,
  },
  {
    name: "츠쿠요미",
    language: "ko",
    action: "B15E",
    target: "final/rotation",
    next: "bright-blade-dark-blade-13795",
    delay: 17300,
  },
])(
  "recovers the $target clock from $action in $language",
  ({ name, language, action, target, next, delay }) => {
    const run = driver(jobIds.PLD, language);
    const source = { ...boss, name };
    run.log(500, combatInput.action("B130", source));
    expect(run.upcoming()).toEqual([]);
    expect(run.log(1000, combatInput.action(action, source)).structured?.frame.phaseId).toBe(
      target,
    );
    expect(run.upcoming().find(({ id }) => id.endsWith("/" + next))?.remainingMs).toBe(delay);
  },
);

it.each([
  { boundary: 17750, previousHit: 17000 },
  { boundary: 18300, previousHit: 18000 },
])(
  "retains the enrage loop and syncs an observed boundary at $boundary",
  ({ boundary, previousHit }) => {
    const run = driver();
    run.log(1000, combatInput.cast("B154", boss));
    expect(run.tick(8000).structured?.frame.cues).toMatchObject([
      { dueMs: 6000, eventId: "final/enrage/lunacy-15934" },
      { dueMs: 8000, eventId: "final/lunacy-loop/lunacy-15954" },
    ]);
    expect(run.tick(previousHit).structured?.frame.cues.at(-1)?.dueMs).toBe(previousHit);
    const repeat = run.log(boundary, combatInput.action("B155", boss));
    expect(repeat.structured?.frame.phaseId).toBe("final/lunacy-loop");
    expect(repeat.structured?.frame.timelineError).toBeUndefined();
    expect(run.upcoming().find(({ id }) => id.endsWith("/lunacy-15964"))?.remainingMs).toBe(1000);
    run.log(19000, wipe);
    expect(run.upcoming()).toEqual([]);
  },
);

it("transfers the add schedule to Zenos, then times the crescent from Gosetsu", () => {
  const run = driver(jobIds.PLD, "ko");
  const source = { ...boss, name: "츠쿠요미" };
  run.log(1000, combatInput.cast("B13B", source));
  const zenos = run.log(
    90000,
    combatInput.action("B13C", { id: "40000002", name: "제노스의 환영" }),
  );
  expect(zenos.structured?.frame.phaseId).toBe("adds/zenos");
  expect(run.upcoming().find(({ id }) => id.endsWith("/unmoving-troika-10067"))?.remainingMs).toBe(
    6700,
  );
  const arrival = run.log(
    110000,
    combatInput.action("2CD6", { id: "40000003", name: "고우세츠의 환영" }),
  );
  expect(arrival.structured?.frame.phaseId).toBe("adds/reprieve");
  expect(run.tick(124099).structured?.frame.phaseId).toBe("adds/reprieve");
  expect(run.tick(124100).structured?.frame.phaseId).toBe("moon/crescent");
  expect(run.upcoming().find(({ id }) => id.endsWith("/targetable-11199"))?.remainingMs).toBe(5800);
});

it("recovers an active opening when earlier phase transitions were missed", () => {
  const run = driver();
  start(run);
  run.log(22000, combatInput.cast("B130", boss));
  const phase = run.log(120000, combatInput.action("B15C", boss));
  expect(phase.structured?.frame.phaseId).toBe("moon/crescent");
  const old = run.log(121000, combatInput.cast("B13B", boss));
  expect(old.structured?.frame.phaseId).toBe("moon/crescent");
  expect(run.upcoming().find(({ id }) => id.endsWith("/targetable-11199"))?.remainingMs).toBe(4800);
});

it.each([
  ["TargetIcon 1B:10000001:Player:0000:0000:0083:0000:0000:0000", "meteorOnYou", "alarm"],
  ["TargetIcon 1B:10000002:Other:0000:0000:003E:0000:0000:0000", "global.stackMarker", "alert"],
  ["TargetIcon 1B:10000001:Player:0000:0000:0017:0000:0000:0000", "global.spread", "info"],
  ["267 10B:00000000:80034E2B:02CE:4C41:5000:0:2:0:0", "global.aoe", "info"],
])("keeps %s's immediate alert and speech", (line, key, severity) => {
  expect(driver().log(100, line).alerts).toMatchObject([
    { messageKey: key, speechKey: key, severity, dueMs: 100, durationMs: 3000 },
  ]);
});

it.each([
  { name: "Tsukuyomi", language: "en", out: "Right + Out" },
  { name: "츠쿠요미", language: "ko", out: "오른쪽 + 밖" },
])(
  "keeps blade direction and observed moon state separate in $language",
  async ({ name, language, out }) => {
    const run = driver(jobIds.PLD, language);
    const source = { ...boss, name };
    expect(run.log(100, combatInput.cast("B14E", source)).alerts).toMatchObject([
      { messageKey: "global.goLeft" },
    ]);
    run.log(200, combatInput.gain("5FF", source, source));
    expect(run.log(300, combatInput.cast("B14F", source)).alerts).toMatchObject([
      { messageKey: "rightAndOut", speechKey: "rightAndOut", severity: "info", dueMs: 300 },
    ]);
    run.log(400, combatInput.gain("600", source, source));
    expect(run.log(500, combatInput.cast("B14E", source)).alerts).toMatchObject([
      { messageKey: "leftAndIn" },
    ]);
    const i18n = await content.createI18n(language, entry.catalogs);
    expect(content.translate(i18n, "rightAndOut")).toMatchObject({ text: out });
  },
);

it("keeps the first-color guidance and resets the alternating stacks on Selenomancy", () => {
  const run = driver();
  const lit = combatInput.gain("602", boss, player);
  const shadow = combatInput.gain("603", boss, player);
  expect(run.log(50, combatInput.gain("602", boss, other)).alerts).toEqual([]);
  expect(run.log(100, lit).alerts).toMatchObject([{ messageKey: "moveToBlack", dueMs: 100 }]);
  for (const at of [200, 300, 400]) {
    expect(run.log(at, shadow).alerts).toEqual([]);
  }
  expect(run.log(500, shadow).alerts).toMatchObject([{ messageKey: "moveToWhite", dueMs: 500 }]);
  run.log(600, combatInput.action("B169", boss));
  expect(run.log(700, shadow).alerts).toMatchObject([{ messageKey: "moveToWhite", dueMs: 700 }]);
});

it.each([
  { job: jobIds.PLD, target: player, key: "global.tankBusterOnYou", severity: "alert" },
  { job: jobIds.PLD, target: other, key: "tankSwap", severity: "alarm" },
  { job: jobIds.WHM, target: other, key: "global.tankBusterOnPlayer", severity: "alert" },
  { job: jobIds.DRG, target: other, key: "outOfFront", severity: "info" },
])("keeps Torment's role-based warning ($job, $target.name)", ({ job, target, key, severity }) => {
  expect(driver(job).log(100, combatInput.cast("B16A", boss, target)).alerts).toMatchObject([
    { messageKey: key, speechKey: key, severity, dueMs: 100 },
  ]);
});
