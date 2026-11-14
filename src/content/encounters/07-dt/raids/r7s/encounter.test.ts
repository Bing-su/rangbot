import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r7s");
if (registration === undefined) {
  throw new Error("Missing r7s");
}
const entry = registration;
const player = { id: "10FF0001", name: "Player" };
function driver(job = 24, language = "en") {
  const run = encounterDriver(entry, "r7s", language);
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4ED" });
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

const boss = { id: "40000001", name: "Brute Abombinator" };
const cast = (id: string) => combatInput.cast(id, boss);
const seed = (id: string) => combatInput.cast("A56E", boss, { id, name: player.name });

it.each([
  ["A587", "info"],
  ["A59E", "alert"],
] as const)("keeps %s raidwide severity at %s", (id, severity) => {
  const run = driver();
  expect(run.log(100, cast(id)).alerts).toMatchObject([
    {
      messageKey: "global.bigAoe",
      speechKey: "global.bigAoe",
      dueMs: 100,
      durationMs: 3000,
      severity,
    },
  ]);
});

it("keeps Neo Bombarian Special visible with a countdown for its full cast", () => {
  const run = driver();
  expect(
    run.log(100, "StartsCasting 14:40000001:Brute Abombinator:A57C:Action:E0000000::12.00:0:0:0:0")
      .alerts,
  ).toMatchObject([
    { messageKey: "neo", dueMs: 100, severity: "alert", durationMs: 12000, countdownMs: 12000 },
  ]);
});

it("requires four distinct Sinister Seeds targets before assigning puddles", () => {
  const run = driver();
  for (const id of ["10FF0002", "10FF0002", "10FF0003", "10FF0004"]) {
    expect(run.log(100, seed(id)).alerts).toEqual([]);
  }
  expect(run.log(200, seed(player.id)).alerts).toMatchObject([
    { messageKey: "seed", severity: "info", dueMs: 200 },
  ]);
  for (const id of ["10FF0002", "10FF0003", "10FF0004"]) {
    expect(run.log(1000, seed(id)).alerts).toEqual([]);
  }
  expect(run.log(1100, seed("10FF0005")).alerts).toMatchObject([
    { messageKey: "puddles", severity: "alert", dueMs: 1100 },
  ]);
});

it.each(["resolution", "wipe"])("discards incomplete seed targets on %s", (boundary) => {
  const run = driver();
  for (const id of ["10FF0002", "10FF0003", "10FF0004"]) {
    run.log(100, combatInput.cast("A56E", boss, { id, name: "Other" }));
  }
  run.log(
    200,
    boundary === "resolution"
      ? combatInput.action("A56E", boss)
      : "Director 21:80034E6C:4000000F:4ED:00:00:00",
  );
  expect(
    run.log(1000, combatInput.cast("A56E", boss, { id: "10FF0005", name: "Other" })).alerts,
  ).toEqual([]);
  expect(run.log(1100, combatInput.cast("A56E", boss, player)).alerts).toMatchObject([
    { messageKey: "seed", dueMs: 1100 },
  ]);
  for (const id of ["10FF0006", "10FF0007"]) {
    expect(run.log(1200, combatInput.cast("A56E", boss, { id, name: "Other" })).alerts).toEqual([]);
  }
});

it.each([
  ["A59E", true],
  ["A5B0", false],
] as const)("clears seed targets without changing Impact guidance after %s", (anchor, warns) => {
  const run = driver();
  run.log(0, combatInput.action(anchor, boss));
  for (const id of ["10FF0002", "10FF0003", "10FF0004"]) {
    run.log(100, seed(id));
  }
  expect(run.log(8100, combatInput.action("A56E", boss)).alerts).toMatchObject(
    warns ? [{ messageKey: "global.healerGroups", severity: "alert", dueMs: 8100 }] : [],
  );
  expect(run.log(10000, seed("10FF0005")).alerts).toEqual([]);
});

function observeCombat(
  run: ReturnType<typeof driver>,
  atMs: number,
  active: boolean,
  format: "log" | "overlay",
) {
  if (format === "log") {
    run.log(atMs, `260 104:1:${Number(active)}:1:1`);
    return;
  }
  run.next({
    kind: "overlayEvent",
    elapsedMs: atMs,
    payload: JSON.stringify({ type: "InCombat", inACTCombat: true, inGameCombat: active }),
  });
}

it.each(["log", "overlay"] as const)(
  "keeps the hit count unknown on an initial combat snapshot (%s)",
  (format) => {
    const run = driver();
    observeCombat(run, 0, true, format);
    expect(run.upcoming()).toEqual([]);
    expect(run.log(100, cast("A55B")).alerts).toMatchObject([
      { messageKey: "global.aoe", speechKey: "global.aoe", dueMs: 100, durationMs: 3000 },
    ]);
    observeCombat(run, 200, true, format);
    expect(run.log(300, cast("A55B")).alerts).toMatchObject([{ messageKey: "global.aoe" }]);
    expect(run.log(400, combatInput.action("A56E", boss)).alerts).toEqual([]);
  },
);

it.each(["log", "overlay"] as const)(
  "uses a real combat entry, but not an entry from before a wipe (%s)",
  (format) => {
    const run = driver();
    observeCombat(run, 0, false, format);
    observeCombat(run, 10, true, format);
    expect(
      run.upcoming().find((row) => row.id.endsWith("/brutal-impact-x6-105"))?.remainingMs,
    ).toBe(10500);
    observeCombat(run, 20, true, format);
    expect(run.log(100, cast("A55B")).alerts).toMatchObject([
      { messageKey: "brutal", values: { count: 6 } },
    ]);
    expect(run.log(200, cast("A55B")).alerts).toMatchObject([
      { messageKey: "brutal", values: { count: 7 } },
    ]);
    run.log(300, "Director 21:80034E6C:4000000F:4ED:00:00:00");
    observeCombat(run, 400, true, format);
    expect(run.log(500, cast("A55B")).alerts).toMatchObject([{ messageKey: "global.aoe" }]);
    observeCombat(run, 600, false, format);
    observeCombat(run, 700, true, format);
    expect(run.log(800, cast("A55B")).alerts).toMatchObject([
      { messageKey: "brutal", values: { count: 6 } },
    ]);
  },
);

it.each(["log", "overlay"] as const)(
  "does not infer combat entry across an observation gap (%s)",
  (format) => {
    const run = driver();
    observeCombat(run, 0, false, format);
    run.next({ kind: "combatStateUnavailable", elapsedMs: 50 });
    observeCombat(run, 100, true, format);
    expect(run.upcoming()).toEqual([]);
    expect(run.log(200, cast("A55B")).alerts).toMatchObject([{ messageKey: "global.aoe" }]);
    observeCombat(run, 300, false, format);
    observeCombat(run, 400, true, format);
    run.next({ kind: "combatStateUnavailable", elapsedMs: 450 });
    observeCombat(run, 500, true, format);
    expect(run.log(600, cast("A55B")).alerts).toMatchObject([{ messageKey: "global.aoe" }]);
  },
);

it.each([
  [19, "smashTank", "In"],
  [24, "smashParty", "Out"],
])("uses stored Stoneringer and job %i for Smash", (job, messageKey, move) => {
  const run = driver(job);
  expect(run.log(100, cast("A55D")).alerts).toMatchObject([
    { messageKey: "moveOut", durationMs: 11500 },
  ]);
  expect(run.log(200, cast("A55F")).alerts).toMatchObject([
    { messageKey, values: { stone: "Out", move }, durationMs: 3500 },
  ]);
  expect(run.log(300, cast("A55F")).alerts).toMatchObject([
    { messageKey, values: { stone: "Unknown", move } },
  ]);
});

it("consumes the paired weapons and changes the follow-up after the first pair", () => {
  const run = driver();
  run.log(0, combatInput.action("A59E", boss));
  run.log(100, cast("A5A0"));
  expect(run.log(200, cast("A5A3")).alerts).toMatchObject([
    { messageKey: "wallOut.raidwide.right" },
  ]);
  expect(run.log(300, cast("A5A5")).alerts).toMatchObject([{ messageKey: "wallIn.spread" }]);
  run.log(400, cast("A5A1"));
  run.log(450, cast("A90A"));
  expect(run.log(500, cast("A5A5")).alerts).toMatchObject([{ messageKey: "wallIn.lariat.right" }]);
  expect(run.log(600, cast("A5A3")).alerts).toMatchObject([{ messageKey: "wallOut" }]);
});

it.each([
  ["A5B0", "spore-sac-cast-4816", 5100],
  ["A90A", "strange-seeds-seeds-drop-5857", 6100],
] as const)("recovers later weapons from %s without counting previous pairs", (id, next, delay) => {
  const run = driver();
  run.log(100, cast("A5A0"));
  run.log(150, combatInput.action(id, boss));
  expect(run.upcoming().find((row) => row.id.endsWith(`/${next}`))?.remainingMs).toBe(delay);
  expect(run.log(200, cast("A5A3")).alerts).toMatchObject([
    { messageKey: "wallOut.lariat.right", dueMs: 200, durationMs: 3000 },
  ]);
  expect(run.log(300, cast("A5A5")).alerts).toMatchObject([{ messageKey: "wallIn" }]);
  expect(run.log(400, cast("A55B")).alerts).toMatchObject([
    { messageKey: "brutal", values: { count: 8 } },
  ]);
});

it("preserves known weapon directions without assuming the first pair on a cut start", () => {
  const run = driver();
  run.log(100, cast("A5A1"));
  expect(run.log(200, cast("A5A5")).alerts).toMatchObject([{ messageKey: "wallIn.lariat.right" }]);
  expect(run.log(300, cast("A5A3")).alerts).toMatchObject([{ messageKey: "wallOut" }]);
});

it("also establishes later weapons from a completed pair without any phase anchor", () => {
  const run = driver();
  run.log(100, cast("A5A0"));
  run.log(200, cast("A5A3"));
  run.log(300, cast("A5A1"));
  run.log(350, combatInput.action("A57C", boss));
  expect(run.log(400, cast("A5A5")).alerts).toMatchObject([{ messageKey: "wallIn.lariat.right" }]);
  expect(run.log(500, cast("A5A3")).alerts).toMatchObject([{ messageKey: "wallOut" }]);
});

it("does not confuse missing weapons with an observed second swing", () => {
  const run = driver();
  run.log(100, combatInput.action("A59E", boss));
  expect(run.log(200, cast("A5A5")).alerts).toMatchObject([{ messageKey: "wallIn" }]);
});

it("does not regress later weapons on an old recovery action and forgets them on wipe", () => {
  const run = driver();
  run.log(100, cast("A5B0"));
  run.log(200, combatInput.action("A57C", boss));
  run.log(300, cast("A5A0"));
  expect(run.log(400, cast("A5A3")).alerts).toMatchObject([{ messageKey: "wallOut.lariat.right" }]);
  run.log(500, "Director 21:80034E6C:4000000F:4ED:00:00:00");
  expect(run.log(600, cast("A5A3")).alerts).toMatchObject([{ messageKey: "wallOut" }]);
});

it.each([
  ["en", "A57C", "grappling-ivy-1586", 10600, 7],
  ["ko", "A57C", "grappling-ivy-1586", 10600, 7],
  ["en", "A59E", "brutal-impact-x7-3815", 29400, 7],
  ["ko", "A59E", "brutal-impact-x7-3815", 29400, 7],
  ["en", "A5B0", "spore-sac-cast-4816", 5100, 8],
  ["ko", "A5B0", "spore-sac-cast-4816", 5100, 8],
  ["en", "A90A", "strange-seeds-seeds-drop-5857", 6100, 8],
  ["ko", "A90A", "strange-seeds-seeds-drop-5857", 6100, 8],
] as const)(
  "restores %s forecasts and subsequent hit-count guidance after %s",
  async (language, id, next, delay, count) => {
    const run = driver(24, language);
    const source = { ...boss, name: language === "en" ? boss.name : "브루트 어보미네이터" };
    run.log(100, combatInput.action(id, source));
    expect(run.upcoming().find((row) => row.id.endsWith(`/${next}`))?.remainingMs).toBe(delay);
    expect(run.log(200, combatInput.cast("A55B", source)).alerts).toMatchObject([
      {
        messageKey: "brutal",
        speechKey: "brutal",
        values: { count },
        dueMs: 200,
        durationMs: 3000,
        severity: "info",
      },
    ]);
    const i18n = await content.createI18n(language, entry.catalogs);
    expect(content.translate(i18n, "brutal", { language, values: { count } })).toMatchObject({
      text: language === "en" ? `AoE x${count}` : `전체 공격 x${count}`,
    });
    run.log(300, "Director 21:80034E6C:4000000F:4ED:00:00:00");
    expect(run.upcoming()).toEqual([]);
    expect(run.log(400, combatInput.cast("A55B", source)).alerts).toMatchObject([
      { messageKey: "global.aoe" },
    ]);
    expect(run.failures).toEqual([]);
  },
);

it("establishes the first pair from a cast when its recovery action was missed", () => {
  const run = driver();
  run.log(100, cast("A59E"));
  run.log(200, cast("A5A1"));
  expect(run.log(300, cast("A5A5")).alerts).toMatchObject([
    { messageKey: "wallIn.raidwide.right" },
  ]);
});

it("recovers from Korean late-phase actions without rewinding on earlier anchors", () => {
  const run = driver();
  const source = { ...boss, name: "브루트 어보미네이터" };
  run.log(100, combatInput.action("A90A", source));
  const before = run.upcoming();
  expect(before.find((row) => row.id.endsWith("/strange-seeds-seeds-drop-5857"))?.remainingMs).toBe(
    6100,
  );
  run.log(100, combatInput.action("A5B0", source));
  expect(run.upcoming()).toEqual(before);
  run.log(200, combatInput.cast("A5A1", source));
  expect(run.log(300, combatInput.cast("A5A5", source)).alerts).toMatchObject([
    { messageKey: "wallIn.lariat.right" },
  ]);
});
