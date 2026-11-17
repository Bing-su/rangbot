import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-trial-queen-eternal");
if (registration === undefined) {
  throw new Error("Missing The Interphos");
}
const entry = registration;
const boss = { id: "40000001", name: "Queen Eternal" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const third = { id: "10000003", name: "Third" };
const wipe = "Director 21:80000000:4000000F:00:00:00:00";

function driver(language = "en") {
  const run = encounterDriver(entry, "queen-eternal", language);
  run.next(combatInput.zone(1, 0, "4B2"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: jobIds.PLD,
  });
  return run;
}

function marker(id: string, target: typeof player, data0 = "0000") {
  return `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:${data0}:0000:0000`;
}

function start(run: ReturnType<typeof driver>) {
  run.log(100, "260 104:0:0:1:0");
  return run.log(200, "260 104:0:1:0:1");
}

it("forecasts repeated Force blocks until Virtual Shift selects Castellation", () => {
  const run = driver();
  expect(start(run).structured?.frame.phaseId).toBe("queen/opening");
  const wait = run.tick(307000).structured?.frame;
  if (wait === undefined) {
    throw new Error("Missing opening timeline");
  }
  const forecast = timelineRuntime.project(wait, { horizonMs: 12000, maxRows: 5 });
  expect(
    forecast.rows.find(({ eventId }) => eventId.endsWith("/legitimate-force-1-2481"))?.remainingMs,
  ).toBe(1800);
  const shift = run.log(310000, combatInput.cast("8EFF", boss));
  expect(shift.structured?.frame.phaseId).toBe("queen/castellation");
  expect(run.upcoming()[0]).toMatchObject({
    id: "queen/castellation/virtual-shift-4047",
    remainingMs: 4700,
  });
  expect(run.upcoming().some(({ id }) => id.includes("castellation-hold"))).toBe(false);
});

it("uses the same Authority cast ID for both schedules based on progression", () => {
  const run = driver();
  run.log(1000, combatInput.cast("8EFF", boss));
  const cast = combatInput.cast("9A6B", boss);
  const first = run.log(105000, cast);
  expect(first.structured?.frame.phaseId).toBe("queen/first-authority");
  expect(run.upcoming()[0]).toMatchObject({
    id: "queen/first-authority/absolute-authority-pre-cast-6000",
    remainingMs: 18700,
  });
  expect(run.log(108000, cast).structured?.frame.phaseId).toBe("queen/first-authority");
  expect(run.log(210000, combatInput.action("8F16", boss)).structured?.frame.phaseId).toBe(
    "queen/authority-hold",
  );
  expect(run.upcoming().find(({ id }) => id.endsWith("/coronation-6991"))?.remainingMs).toBe(7200);
  expect(run.log(370000, cast).structured?.frame.phaseId).toBe("queen/second-authority");
  expect(run.upcoming()[0]).toMatchObject({
    id: "queen/second-authority/absolute-authority-pre-cast-9187",
    remainingMs: 18700,
  });
});

it("accepts a second Authority in the early window before the hold starts", () => {
  const run = driver();
  start(run);
  const cast = combatInput.cast("9A6B", boss);
  expect(run.log(100000, cast).structured?.frame.phaseId).toBe("queen/first-authority");
  expect(run.log(188699, cast).structured?.frame.phaseId).toBe("queen/first-authority");
  expect(run.log(188700, cast).structured?.frame.phaseId).toBe("queen/second-authority");
});

it.each([
  ["9A5F", "queen/first-authority", "/authority-s-hold-6145", 3900],
  ["8F13", "queen/second-authority", "/untargetable-9288", 700],
  ["8EFE", "queen/opening", "/coronation-1210", 8100],
  ["8EFF", "queen/castellation", "/castellation-1-4128", 8100],
])(
  "recovers %s without treating the shared Authority cast as a checkpoint",
  (id, phase, next, remainingMs) => {
    const run = driver("ko");
    const source = { ...boss, name: "이터널 퀸" };
    expect(run.log(100, combatInput.cast("9A6B", source)).structured?.frame.running).toBe(false);
    const hit = combatInput.action(id, source).replace(/^21\|/, "22|");
    expect(run.log(1000, hit).structured?.frame.phaseId).toBe(phase);
    expect(run.upcoming().find(({ id: eventId }) => eventId.endsWith(next))?.remainingMs).toBe(
      remainingMs,
    );
  },
);

it("uses Morning Stars to recover the finale and corrects the late Diadem loop", () => {
  const run = driver();
  const finale = run.log(1000, combatInput.action("98DE", boss)).structured?.frame;
  if (finale === undefined) {
    throw new Error("Missing finale");
  }
  expect(finale.phaseId).toBe("queen/finale");
  const forecast = timelineRuntime.project(finale, { horizonMs: 95000, maxRows: 6 });
  expect(
    forecast.rows.find(({ eventId }) => eventId.endsWith("/targetable-10108"))?.remainingMs,
  ).toBe(79000);
  run.log(90200, combatInput.action("9C7A", boss));
  run.log(137800, combatInput.action("9C7A", boss));
  const repeated = run.log(204000, combatInput.action("9C7A", boss));
  expect(repeated.structured?.frame.timelineError).toBeUndefined();
  expect(
    run.upcoming().find(({ id }) => id.endsWith("/royal-banishment-aoe-x5-10939"))?.remainingMs,
  ).toBe(25300);
});

it.each([
  ["8F1E", "global.goRight"],
  ["8F1F", "global.rightThenLeft"],
  ["8F20", "global.goLeft"],
  ["8F21", "global.leftThenRight"],
])("announces both cleaves with the first %s cast", (id, key) => {
  expect(driver().log(100, combatInput.cast(id, boss)).alerts).toMatchObject([
    { messageKey: key, dueMs: 100, severity: "alert" },
  ]);
});

it.each([
  ["04000100", "global.goRight"],
  ["08000100", "frontCorner"],
  ["10000100", "global.goLeft"],
])("uses Aethertithe's map-effect flag %s to call the safe area", (flags, messageKey) => {
  const run = driver();
  expect(run.log(100, `257 101:800375A9:${flags}:02:F3:0000`).alerts).toMatchObject([
    { messageKey, dueMs: 100, severity: "alert" },
  ]);
});

it("uses a personal levitation buff first and earlier system notices on subsequent Castellation casts", () => {
  const run = driver();
  const castle = combatInput.action("8F05", boss).replace(/^21\|/, "22|");
  expect(run.log(100, "SystemLogMessage 29:80000000:2940:0:0:0").alerts).toEqual([]);
  expect(run.log(200, combatInput.gain("EE6", boss, player)).alerts).toMatchObject([
    { messageKey: "floating", dueMs: 200 },
  ]);
  expect(run.log(300, castle).alerts).toMatchObject([{ messageKey: "middleWindows", dueMs: 300 }]);
  expect(run.log(400, "SystemLogMessage 29:80000000:2940:0:0:0").alerts).toMatchObject([
    { messageKey: "falling", dueMs: 400 },
  ]);
  expect(run.log(450, combatInput.gain("EE6", boss, player)).alerts).toEqual([]);
  expect(run.log(500, castle).alerts).toMatchObject([{ messageKey: "groundWindows", dueMs: 500 }]);
  expect(run.log(600, "SystemLogMessage 29:80000000:2941:0:0:0").alerts).toMatchObject([
    { messageKey: "floating", dueMs: 600 },
  ]);
  expect(run.log(700, castle).alerts).toMatchObject([{ messageKey: "middleWindows", dueMs: 700 }]);
});

it("matches Divide and Conquer on the player ID in the boss marker's data word", () => {
  const run = driver();
  expect(run.log(100, marker("0209", player, other.id)).alerts).toEqual([]);
  expect(run.log(200, marker("0209", boss, other.id)).alerts).toEqual([]);
  expect(run.log(300, marker("0209", boss)).alerts).toEqual([]);
  expect(run.log(400, marker("0209", boss, player.id)).alerts).toMatchObject([
    { messageKey: "global.spread", dueMs: 400, severity: "info" },
  ]);
});

it.each([
  ["en", "Gaze -- look away from Other"],
  ["ko", "시선징 -- Other에게서 뒤돌기"],
])("announces the other gaze target five seconds before expiry in %s", async (language, text) => {
  const run = driver(language);
  const effect = combatInput.gain("EE7", boss, player, "00", 12);
  expect(run.log(100, effect).alerts).toMatchObject([{ messageKey: "gazeLater", dueMs: 100 }]);
  expect(run.log(150, effect).alerts).toEqual([]);
  run.log(200, combatInput.gain("EE7", boss, other, "00", 12));
  expect(run.tick(7099).alerts).toEqual([]);
  const alert = run.tick(7100).alerts[0];
  expect(alert).toMatchObject({
    messageKey: "gazeOnYou",
    speechKey: "gazeOnYou",
    severity: "alarm",
    dueMs: 7100,
    values: { target: "Other" },
  });
  const i18n = await content.createI18n(language, entry.catalogs);
  expect(content.translate(i18n, "gazeOnYou", { values: alert?.values })).toMatchObject({ text });
});

it("lists both gaze targets for spectators and avoids naming a missed partner", () => {
  const run = driver();
  run.log(100, combatInput.gain("EE7", boss, other, "00", 6));
  run.log(200, combatInput.gain("EE7", boss, third, "00", 6));
  expect(run.tick(1100).alerts).toMatchObject([
    { messageKey: "gazeFromOthers", values: { target: "Other, Third" } },
  ]);
  run.log(6000, combatInput.gain("EE7", boss, player, "00", 6));
  expect(run.tick(7000).alerts).toMatchObject([{ messageKey: "lookAway", severity: "alarm" }]);
});

it("warns of the personal acceleration bomb and stops actions four seconds before it expires", () => {
  const run = driver();
  expect(run.log(100, combatInput.gain("1022", boss, other, "00", 12)).alerts).toEqual([]);
  expect(run.log(200, combatInput.gain("1022", boss, player, "00", 12)).alerts).toMatchObject([
    { messageKey: "bombSoon", severity: "info", dueMs: 200 },
  ]);
  expect(run.tick(8199).alerts).toEqual([]);
  expect(run.tick(8200).alerts).toMatchObject([
    { messageKey: "stopEverything", severity: "alarm", dueMs: 8200 },
  ]);
  run.log(10000, combatInput.gain("1022", boss, player, "00", 12));
  run.log(10100, wipe);
  expect(run.tick(18500).alerts).toEqual([]);
});
