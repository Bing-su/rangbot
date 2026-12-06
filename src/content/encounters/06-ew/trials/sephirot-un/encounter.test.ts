import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const sephirot = { id: "40000001", name: "Sephirot" };
const storm = { id: "40000002", name: "Storm of Words" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const another = { id: "10000003", name: "Another" };
const pull = "260 104:0:1:0:1";
const wipe = "Director 21:80000000:4000000F:00:00:00:00";

function registered() {
  const registration = registry.find(({ id }) => id === "ew-trial-sephirot-un");
  if (registration === undefined) {
    throw new Error("Missing Sephirot Unreal");
  }
  return registration;
}

function driver(job: number = jobIds.DRG) {
  const registration = registered();
  const run = encounterDriver(registration, "sephirot-un");
  run.next(combatInput.zone(1, 0, "442"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  run.log(0, "260 104:0:0:1:0");
  return run;
}

function marker(id: string, target: typeof player) {
  return `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
}

function loseForce(effect: string, target: typeof player) {
  return `StatusRemove 1E:${effect}:Effect:0.00:${sephirot.id}:${sephirot.name}:${target.id}:${target.name}:00:50000:50000`;
}

function eventNames(run: ReturnType<typeof driver>) {
  const document = run.session.structured?.frame.document;
  if (document === undefined) {
    throw new Error("Missing Sephirot timeline");
  }
  const events = timelinePlan.byId(document);
  return run.upcoming().map(({ id, remainingMs }) => ({
    name: events.get(id)?.name,
    remainingMs,
  }));
}

it.each([
  [combatInput.cast("7694", sephirot, player), "global.tankBusterOnYou", "alert"],
  [combatInput.cast("7696", sephirot), "global.getBehind", "alert"],
  [combatInput.cast("769F", sephirot), "global.spread", "info"],
  [combatInput.cast("76AF", sephirot), "global.knockback", "alert"],
  [combatInput.cast("7680", storm), "killStorm", "alarm"],
  [marker("003E", other), "global.stackMarker", "alert"],
])("preserves the direct warning for %s", (line, messageKey, severity) => {
  expect(driver().log(500, line).alerts).toMatchObject([{ messageKey, severity, dueMs: 500 }]);
});

it("starts the opening on combat and keeps the original early warning offsets", async () => {
  const run = driver(jobIds.PLD);
  run.log(100, pull);
  expect(eventNames(run)[0]).toEqual({ name: "Triple Trial", remainingMs: 7100 });
  expect(run.tick(3199).alerts).toEqual([]);
  const tripleTrial = run.tick(3200).alerts;
  expect(tripleTrial).toMatchObject([
    {
      messageKey: "global.tankCleaveCue",
      speechKey: "global.tankCleaveCue",
      severity: "info",
      dueMs: 3200,
      values: { cue: "tankCleave" },
    },
  ]);
  const translator = await content.createI18n("en", registered().catalogs);
  for (const key of [tripleTrial[0]?.messageKey, tripleTrial[0]?.speechKey]) {
    for (const [language, text] of [
      ["en", "Tank Cleave"],
      ["ko", "광역 탱버"],
    ] as const) {
      expect(
        content.translate(translator, key ?? "", { language, values: tripleTrial[0]?.values }).text,
      ).toBe(text);
    }
  }
  expect(run.tick(7299).alerts).toEqual([]);
  expect(run.tick(7300).alerts).toMatchObject([
    { messageKey: "global.aoe", severity: "info", dueMs: 7300 },
  ]);
});

it("corrects the active opening clock from a surviving Triple Trial line 22", () => {
  const run = driver();
  run.log(0, pull);
  run.log(4000, combatInput.action("7693", sephirot, { targetIndex: 1, targetCount: 3 }));
  expect(eventNames(run)).toContainEqual({ name: "Tiferet", remainingMs: 4100 });
});

it("cannot infer which Triple Trial was observed without the pull clock", () => {
  const run = driver();
  run.log(21600, combatInput.action("7693", sephirot));
  expect(run.upcoming()).toEqual([]);
});

it.each([
  { hitAt: 155699, loops: false },
  { hitAt: 155700, loops: true },
  { hitAt: 191999, loops: true },
  { hitAt: 192000, loops: false },
])("applies the Chesed repeat window at $hitAt ms", ({ hitAt, loops }) => {
  const run = driver();
  run.log(0, pull);
  run.log(hitAt, combatInput.action("7694", sephirot));
  // Until 155.7, the previous 135.7 correction window still has priority.
  expect(
    eventNames(run).some(({ name, remainingMs }) => name === "Chesed" && remainingMs === 76300),
  ).toBe(loops);
});

it("keeps the tail if Chesed's repeat hit is missed and stops it when Sephirot disappears", () => {
  const run = driver();
  run.log(0, pull);
  run.tick(172000);
  expect(eventNames(run).slice(0, 2)).toEqual([
    { name: "Chesed", remainingMs: 0 },
    { name: "Triple Trial", remainingMs: 2200 },
  ]);
  run.log(173000, combatInput.nameToggle(sephirot, "00"));
  expect(run.upcoming()).toEqual([]);
  expect(run.tick(210000).alerts).toEqual([]);
});

it.each([true, false])("enters the last phase from Ein Sof Ohr with hide observed: %s", (hide) => {
  const run = driver();
  run.log(0, pull);
  if (hide) {
    run.log(20000, combatInput.nameToggle(sephirot, "00"));
  }
  run.log(40000, combatInput.action("769E", sephirot));
  expect(eventNames(run)).toContainEqual({ name: "Yesod", remainingMs: 13200 });
  expect(run.tick(47199).alerts).toEqual([]);
  expect(run.tick(47200).alerts).toMatchObject([{ messageKey: "baitYesod", dueMs: 47200 }]);
  expect(run.tick(135299).alerts.some(({ messageKey }) => messageKey === "baitYesodInside")).toBe(
    false,
  );
  expect(run.tick(135300).alerts).toMatchObject([{ messageKey: "baitYesodInside", dueMs: 135300 }]);
  expect(run.tick(163700).alerts).toMatchObject([{ messageKey: "baitYesod", dueMs: 163700 }]);
});

it("keeps Fiendish Rage's own tank, group, and final-phase decisions separate", () => {
  const run = driver(jobIds.PLD);
  run.log(100, combatInput.action("368", sephirot, { target: player }));
  expect(run.log(38300, marker("0048", other)).alerts).toMatchObject([{ messageKey: "dontStack" }]);
  expect(run.log(42000, marker("0048", another)).alerts).toEqual([]);

  run.log(114500, combatInput.action("368", sephirot, { target: other }));
  expect(run.log(114600, marker("0048", player)).alerts).toMatchObject([
    { messageKey: "groupStacks" },
  ]);
  run.log(130000, combatInput.action("769E", sephirot));
  expect(run.log(130100, marker("0048", other)).alerts).toEqual([]);
});

it.each([
  { postSwapAuto: false, warning: "checkStack" },
  { postSwapAuto: true, warning: "dontStack" },
])(
  "requires a new auto-attack to identify the tank after a conflicting Chesed ($postSwapAuto)",
  ({ postSwapAuto, warning }) => {
    const run = driver(jobIds.PLD);
    run.log(95600, combatInput.action("368", sephirot, { target: other }));
    run.log(95700, combatInput.cast("7694", sephirot, player));
    if (postSwapAuto) {
      run.log(110000, combatInput.action("368", sephirot, { target: player }));
    }
    expect(run.log(114600, marker("0048", other)).alerts).toMatchObject([
      { messageKey: warning, severity: "alert" },
    ]);
  },
);

it.each([
  { color: "3ED", first: "global.goLeft", second: "global.goRight" },
  { color: "3EE", first: "global.goRight", second: "global.goLeft" },
])("uses only the current personal Force color ($color)", ({ color, first, second }) => {
  const run = driver();
  run.log(100, combatInput.gain(color, sephirot, player, "00", 2));
  run.log(200, loseForce(color, other));
  expect(run.log(300, combatInput.cast("76A5", sephirot)).alerts).toMatchObject([
    { messageKey: first },
  ]);
  expect(run.log(2099, combatInput.cast("76A6", sephirot)).alerts).toMatchObject([
    { messageKey: second },
  ]);
  expect(run.log(2100, combatInput.cast("76A6", sephirot)).alerts).toMatchObject([
    { messageKey: "global.aoe", severity: "alert" },
  ]);
});

it("returns to the ordinary raidwide warning after the player's Force is lost", () => {
  const run = driver();
  run.log(100, combatInput.gain("3ED", sephirot, player));
  run.log(200, loseForce("3ED", player));
  expect(run.log(300, combatInput.cast("76A5", sephirot)).alerts).toMatchObject([
    { messageKey: "global.aoe", severity: "alert" },
  ]);
});

it.each([
  { job: jobIds.PLD, tower: "getTower" },
  { job: jobIds.DRG, tower: "avoidTower" },
  { job: 0, tower: "checkTower" },
])("uses the ordinary unmarked instructions for job $job", ({ job, tower }) => {
  const run = driver(job);
  expect(run.log(100, combatInput.cast("76A5", sephirot)).alerts).toMatchObject([
    { messageKey: "global.aoe", severity: "alert" },
  ]);
  expect(run.log(200, combatInput.action("76A2", sephirot)).alerts).toMatchObject([
    { messageKey: tower, severity: "alert" },
  ]);
  const tether = `Tether 23:${sephirot.id}:${sephirot.name}:${other.id}:${other.name}:0000:0000:0030:00000000:0000:0000`;
  expect(run.log(300, tether).alerts).toMatchObject([
    { messageKey: "tetherMight", severity: "alert" },
  ]);
});

it("takes tower and tether instructions from the same current Force evidence", () => {
  const run = driver();
  run.log(100, combatInput.gain("3EE", sephirot, player));
  const tower = (sequence: string, index: number) =>
    combatInput.action(
      "76A2",
      sephirot,
      index === 0
        ? { actionSequence: sequence }
        : { actionSequence: sequence, targetIndex: index, targetCount: 3 },
    );
  expect(run.log(200, tower("123", 1)).alerts).toMatchObject([{ messageKey: "avoidTower" }]);
  expect(run.log(201, tower("124", 0)).alerts).toMatchObject([{ messageKey: "avoidTower" }]);
  expect(run.log(202, tower("123", 2)).alerts).toEqual([]);
  const tether = `Tether 23:${sephirot.id}:${sephirot.name}:${other.id}:${other.name}:0000:0000:0030:00000000:0000:0000`;
  expect(run.log(300, tether).alerts).toMatchObject([{ messageKey: "tetherMagic" }]);
  expect(run.log(400, tether).alerts).toEqual([]);

  run.log(30600, combatInput.gain("3ED", sephirot, player));
  expect(run.log(30700, tower("125", 0)).alerts).toMatchObject([{ messageKey: "getTower" }]);
  expect(run.log(30800, tether).alerts).toMatchObject([{ messageKey: "tetherMight" }]);
});

it("collects Earth Shaker markers for 500 ms and does not carry a personal marker into a later set", () => {
  const run = driver();
  run.log(100, marker("0028", other));
  run.log(450, marker("0028", player));
  expect(run.tick(599).alerts).toEqual([]);
  expect(run.tick(600).alerts).toMatchObject([
    { messageKey: "shakerTarget", severity: "alert", dueMs: 600 },
  ]);

  run.log(50300, marker("0028", another));
  run.log(50700, marker("0028", other));
  expect(run.tick(50800).alerts).toMatchObject([
    { messageKey: "shakerAvoid", severity: "alert", dueMs: 50800 },
  ]);
});

it("uses a neutral Earth Shaker warning when the received marker has no target identity", () => {
  const run = driver();
  run.log(100, marker("0028", { id: "E0000000", name: "" }));
  expect(run.tick(600).alerts).toMatchObject([
    { messageKey: "checkShaker", severity: "alert", dueMs: 600 },
  ]);
});

it("cancels a scheduled Earth Shaker warning on wipe", () => {
  const run = driver();
  run.log(0, pull);
  run.log(40000, combatInput.action("769E", sephirot));
  run.log(40050, marker("0028", player));
  run.log(40100, wipe);
  expect(run.tick(40550).alerts).toEqual([]);
});
