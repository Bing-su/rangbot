import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-trial-valigarmanda");
if (registration === undefined) {
  throw new Error("Missing Valigarmanda");
}
const entry = registration;
const boss = { id: "40000001", name: "Valigarmanda" };
const beacon = { id: "40000002", name: "Flame-kissed Beacon" };
const wipe = "Director 21:80000000:4000000F:00:00:00:00";

function driver(language = "en") {
  const run = encounterDriver(entry, "valigarmanda", language);
  run.next(combatInput.zone(1, 0, "4AB"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: "10000001",
    playerName: "Player",
    job: jobIds.PLD,
  });
  return run;
}

function sphere(id: string, y: string, name = "Arcane Sphere") {
  return `AddCombatant 03:${id}:${name}:0:64:0000:0::0:0:1:1:0:0:0:0:100:${y}:0:0`;
}

it.each([
  ["95C2", "storm-ice", "skyruin-storm-phase-5198"],
  ["8D41", "ice-storm", "skyruin-ice-phase-10198"],
])(
  "starts on combat entry and selects the %s opening route on an early HP push",
  (id, route, event) => {
    const run = driver();
    expect(run.log(10, "260 104:0:1:0:1").structured?.frame.running).toBe(false);
    run.log(20, "260 104:0:0:1:0");
    expect(run.log(30, "260 104:0:1:0:1").structured?.frame.phaseId).toBe("opening/main");
    expect(run.log(85000, combatInput.cast(id, boss)).structured?.frame.phaseId).toBe(
      "opening/" + route,
    );
    expect(run.upcoming()[0]).toMatchObject({
      id: `opening/${route}/${event}`,
      remainingMs: 11400,
    });
    expect(run.log(255000, combatInput.action("9691", boss)).structured?.frame.phaseId).toBe(
      "intermission/beacons",
    );
  },
);

it("recovers the beacon loop from Ruin Foretold and exits at the Flame-kissed Beacon", () => {
  const run = driver();
  expect(run.log(1000, combatInput.action("9691", boss)).structured?.frame.phaseId).toBe(
    "intermission/beacons",
  );
  expect(
    run
      .upcoming()
      .slice(0, 4)
      .map(({ remainingMs }) => remainingMs),
  ).toEqual([8100, 14100, 20100, 26100]);
  run.log(15200, combatInput.action("8D61", boss));
  expect(run.tick(15300).structured?.frame.timelineError).toBeUndefined();
  expect(run.log(48100, combatInput.action("9565", beacon)).structured?.frame.phaseId).toBe(
    "intermission/aftermath",
  );
  expect(
    run
      .upcoming()
      .slice(0, 3)
      .map(({ remainingMs }) => remainingMs),
  ).toEqual([16000, 24600, 32600]);
});

it("recovers the aftermath from the boss signal without a beacon packet", () => {
  const run = driver("ko");
  const koreanBoss = { ...boss, name: "발리가르만다" };
  expect(run.log(1000, combatInput.action("95B3", koreanBoss)).structured?.frame.phaseId).toBe(
    "intermission/aftermath",
  );
  expect(run.upcoming()[0]).toMatchObject({
    id: "intermission/aftermath/tulidisaster-1-18160",
    remainingMs: 12100,
  });
});

it.each([
  ["95C2", "8D41", "storm-first", "ice-second", 108700],
  ["8D41", "95C2", "ice-first", "storm-second", 107200],
])(
  "restarts %s from its observed recurrence even when late",
  (first, second, firstStep, secondStep, offset) => {
    const run = driver();
    run.log(1000, combatInput.action("9565", beacon));
    const opening = 73500;
    expect(run.log(opening, combatInput.cast(first, boss)).structured?.frame.phaseId).toBe(
      "reprise/" + firstStep,
    );
    expect(
      run.log(opening + offset + 1000, combatInput.cast(second, boss)).structured?.frame.phaseId,
    ).toBe("reprise/" + secondStep);
    expect(run.upcoming()[0]?.remainingMs).toBe(11400);
    expect(run.log(450000, combatInput.cast(first, boss)).structured?.frame.phaseId).toBe(
      "reprise/" + firstStep,
    );
    expect(run.upcoming()[0]?.remainingMs).toBe(11400);
    run.log(460000, wipe);
    expect(run.upcoming()).toEqual([]);
  },
);

it.each([
  ["en", "Arcane Sphere", "Middle Row, Back Half"],
  ["ko", "입체마법진", "가운데 줄, 뒷부분"],
])("identifies the unoccupied storm lane in %s after one second", async (language, name, text) => {
  const run = driver(language);
  run.log(100, combatInput.action("8D43", boss));
  const occupied = ["87.5", "92.5", "97.5", "107.5", "112.5"];
  for (const [index, y] of occupied.entries()) {
    expect(run.log(200 + index * 50, sphere("4000001" + index, y, name)).alerts).toEqual([]);
  }
  expect(run.tick(1199).alerts).toEqual([]);
  expect(run.tick(1200).alerts).toMatchObject([
    { messageKey: "middleBack", speechKey: "middleBack", dueMs: 1200, severity: "alert" },
  ]);
  const i18n = await content.createI18n(language, entry.catalogs);
  expect(content.translate(i18n, "middleBack")).toMatchObject({ text });
});

it("uses generic guidance for missing or duplicate lanes, then collects the next wave independently", () => {
  const run = driver();
  run.log(100, combatInput.cast("95C2", boss));
  for (const [index, y] of ["87.5", "92.5", "97.5", "107.5", "107.5", ""].entries()) {
    run.log(200 + index * 50, sphere("4000001" + index, y));
  }
  expect(run.tick(1200).alerts).toMatchObject([{ messageKey: "dodgeSpheres", dueMs: 1200 }]);
  for (const [index, y] of ["87.5", "92.5", "97.5", "102.5", "107.5"].entries()) {
    run.log(2500 + index * 50, sphere("4000002" + index, y));
  }
  expect(run.tick(3500).alerts).toMatchObject([{ messageKey: "southBack", dueMs: 3500 }]);
});

it("switches sphere guidance for ice and suppresses the rest of the one-second wave", () => {
  const run = driver();
  run.log(100, combatInput.cast("95C2", boss));
  run.log(200, sphere("40000012", "87.5"));
  run.log(300, combatInput.cast("8D41", boss));
  expect(run.log(400, sphere("40000013", "87.5")).alerts).toMatchObject([
    { messageKey: "dodgeStarLines", dueMs: 400 },
  ]);
  expect(run.log(500, sphere("40000014", "92.5")).alerts).toEqual([]);
  expect(run.tick(1200).alerts).toEqual([]);
});

it.each([
  ["00020001", "frontRight"],
  ["00200010", "backLeft"],
])("decodes Northern Cross %s from arena location 02", (flags, key) => {
  const run = driver();
  expect(run.log(100, `257 101:800375A9:${flags}:03:F3:0000`).alerts).toEqual([]);
  expect(run.log(200, `257 101:800375A9:${flags}:02:F3:0000`).alerts).toMatchObject([
    { messageKey: key, dueMs: 200, durationMs: 8000 },
  ]);
});

it("reads Ice Talon's marker during the 200 ms delay and consumes it once", () => {
  const run = driver();
  run.log(100, combatInput.cast("8D58", boss));
  run.log(200, "TargetIcon 1B:10000001:Player:0000:0000:0158:0000:0000:0000");
  expect(run.tick(299).alerts).toEqual([]);
  expect(run.tick(300).alerts).toMatchObject([
    { messageKey: "global.tankBusterOnYou", dueMs: 300 },
  ]);
  run.log(500, combatInput.cast("8D58", boss));
  expect(run.tick(700).alerts).toMatchObject([{ messageKey: "tankBusters", dueMs: 700 }]);
});

it("delivers the three Tulidisaster warnings at their original offsets and cancels on wipe", () => {
  const run = driver();
  run.log(100, combatInput.cast("8D65", boss));
  expect(run.tick(5099).alerts).toEqual([]);
  for (const dueMs of [5100, 13600, 21600]) {
    expect(run.tick(dueMs).alerts).toMatchObject([{ messageKey: "global.bigAoe", dueMs }]);
  }
  run.log(22000, combatInput.cast("8D65", boss));
  run.log(23000, wipe);
  expect(run.tick(45000).alerts).toEqual([]);
});
