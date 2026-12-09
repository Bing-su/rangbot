import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-deep-dungeon-the-final-verse-quantum");
if (registration === undefined) {
  throw new Error("Missing Quantum Final Verse registration");
}
const quantum = registration;
const grief = { id: "40000001", name: "드높은 비애" };
const eater = { id: "40000002", name: "잠식된 죄식자" };
const player = { id: "10000001", name: "Player" };

function driver() {
  const run = encounterDriver(quantum, "final-verse-quantum", "ko");
  run.next(combatInput.zone(1, 0, "51F"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 24,
  });
  return run;
}

function startFight(run: ReturnType<typeof driver>) {
  run.log(100, "260 104:0:0:1:0");
  run.log(200, "260 104:0:1:0:1");
}

it("shows the original opening predictions until the observed Blade route replaces them", () => {
  const run = driver();
  startFight(run);
  run.log(12600, combatInput.action("AC4F", grief));
  run.log(19400, combatInput.action("AC53", grief));
  run.log(20600, combatInput.action("AC51", grief));
  run.log(27400, combatInput.action("AC53", grief));
  run.log(33600, combatInput.action("AC59", eater));
  run.log(40300, combatInput.action("AC5B", eater));
  run.log(45500, combatInput.action("AC6B", grief));
  run.tick(56400);
  const predictionId = "opening/main/blade-prediction-611";
  expect(run.upcoming()).toContainEqual({ id: predictionId, remainingMs: 4900 });

  run.log(56500, combatInput.cast("AC41", grief));
  const upcoming = run.upcoming();
  expect(upcoming.some(({ id }) => id === predictionId)).toBe(false);
  expect(upcoming).toContainEqual({
    id: "opening/main/blade/ball-first/ball-of-fire-1071",
    remainingMs: 7100,
  });
});

it.each([
  ["04", [], "towersThenAoe"],
  ["05", [{ messageKey: "towerLight", dueMs: 29500 }], "towersThenBleed"],
])(
  "uses the sum of distinct offering IDs at the two original lead times (%s)",
  (dark, early, late) => {
    const run = driver();
    startFight(run);
    run.log(300, combatInput.gain("24A", grief, grief, "1E"));
    run.log(400, combatInput.gain("24A", eater, eater, "1E"));
    run.log(500, combatInput.gain("11DB", grief, grief, dark));
    expect(run.tick(29499).alerts).toEqual([]);
    expect(run.tick(29500).alerts).toMatchObject(early);
    expect(run.tick(41499).alerts).toEqual([]);
    expect(run.tick(41500).alerts).toMatchObject([{ messageKey: late, dueMs: 41500 }]);
  },
);

it("warns for the second Sun before its branch opens and binds one short cue to the chosen route", () => {
  const run = driver();
  run.log(100, combatInput.gain("24A", grief, grief, "23"));
  run.log(100000, combatInput.action("AC86", eater));
  run.log(104200, combatInput.cast("AC41", grief));
  run.log(180700, combatInput.cast("AC61", grief));
  expect(run.tick(262899).alerts).toEqual([]);
  expect(run.tick(262900).alerts).toMatchObject([{ messageKey: "towerLight", dueMs: 262900 }]);
  run.log(263800, combatInput.cast("AC41", grief));
  expect(run.tick(274900).alerts).toEqual([]);
  expect(run.tick(275000).alerts).toMatchObject([{ messageKey: "towersThenBleed", dueMs: 275000 }]);
});

it("shows the second Sun and delivers both leads without a Blade selector", () => {
  const run = driver();
  run.log(100, combatInput.gain("24A", grief, grief, "23"));
  run.log(100000, combatInput.action("AC86", eater));
  run.log(104200, combatInput.cast("AC41", grief));
  run.log(180700, combatInput.cast("AC61", grief));
  expect(run.tick(262900).alerts).toMatchObject([{ messageKey: "towerLight", dueMs: 262900 }]);
  expect(run.upcoming()).toContainEqual({
    id: "drain-one/main/abyssal-sun-prediction",
    remainingMs: 16000,
  });
  expect(run.tick(274900).alerts).toMatchObject([{ messageKey: "towersThenBleed", dueMs: 274900 }]);
  expect(run.tick(278900).alerts).toEqual([]);
});

it.each([
  ["AC41", "ball-first", 10300, "blade-of-first-light-1081", 8100],
  ["AC49", "ball-second", 10100, "ball-of-fire-2101", 10100],
])(
  "lands in the shared Spinelash schedule when %s times out",
  (ability, route, offset, impact, impactAt) => {
    const run = driver();
    startFight(run);
    const at = 56500;
    const selection = run.log(at, combatInput.cast(ability, grief));
    expect(selection.structured?.frame.phaseId).toBe("opening/main/blade/" + route);
    expect(run.upcoming().find(({ id }) => id.endsWith(impact))?.remainingMs).toBe(impactAt);
    expect(run.tick(at + offset).structured?.frame.phaseId).toBe("spinelash-one/main");
    expect(
      run.upcoming().find(({ id }) => id.endsWith("/burning-chains-searing-chains-3153"))
        ?.remainingMs,
    ).toBe(13100);
  },
);

it.each([true, false])(
  "recovers a missed opening branch from a reliable observation (started %s)",
  (started) => {
    const run = driver();
    if (started) {
      startFight(run);
    }
    const ability = started ? "AC5D" : "AC72";
    const recovered = run.log(100000, combatInput.action(ability, started ? grief : eater));
    expect(recovered.structured?.frame.phaseId).toBe("spinelash-one/main");
    expect(run.upcoming().find(({ id }) => id.endsWith("/hellish-earth-3554"))?.remainingMs).toBe(
      started ? 38300 : 11000,
    );
    run.log(105000, "Director 21:80034E6C:4000000F:B5D:00:00:00");
    expect(run.upcoming()).toEqual([]);
  },
);

it("reaches the next Blade choice when a middle selector is missing", () => {
  const run = driver();
  run.log(100000, combatInput.action("AC86", eater));
  run.log(126000, combatInput.action("AC5D", grief));
  expect(run.session.structured?.frame.phaseId).toBe("spinelash-two/main");
  run.log(210000, combatInput.action("AC84", eater));
  expect(run.session.structured?.frame.phaseId).toBe("drain-one/main");
  const resumed = run.log(270000, combatInput.cast("AC49", grief));
  expect(resumed.structured?.frame.phaseId).toBe("drain-one/main/blade/ball-second");
});

it("keeps the action-driven combo and resolves the same advice in both languages", async () => {
  const run = driver();
  run.log(100, combatInput.cast("AC44", grief));
  const result = run.log(200, combatInput.cast("AC4D", eater));
  expect(result.alerts).toMatchObject([
    {
      messageKey: "combo",
      durationMs: 8000,
      dueMs: 200,
      values: { first: "chains", second: "middle" },
    },
  ]);
  const [en, ko] = await Promise.all([
    content.createI18n("en", quantum.catalogs),
    content.createI18n("ko", quantum.catalogs),
  ]);
  const values = { first: "chains", second: "middle" };
  expect(content.translate(en, "combo", { values })).toMatchObject({
    text: "AoE + Stop Moving! => Get Middle",
  });
  expect(content.translate(ko, "combo", { values })).toMatchObject({
    text: "전체 공격 + 이동 멈추기! => 중앙으로",
  });
});

const coords = (x: number, y: number) =>
  "264 108:40000003:AC53:00000664:1:" + x + ":" + y + ":0:0:1234ABCD";

it("requires six distinct Scourging Blaze origins and keeps the announced corner", () => {
  const run = driver();
  run.log(100, combatInput.cast("AEFE", grief));
  const positions = [
    coords(-618, -288),
    coords(-618, -288),
    coords(-612, -294),
    coords(-606, -300),
    coords(-600, -306),
    coords(-588, -303),
  ];
  expect(positions.flatMap((line, index) => run.log(200 + index * 100, line).alerts)).toEqual([]);
  expect(run.log(800, coords(-582, -291)).alerts).toMatchObject([
    { messageKey: "abyssalPreview", values: { frontBack: "back", leftRight: "right" } },
  ]);
  expect(run.log(900, combatInput.cast("AC56", grief)).alerts).toMatchObject([
    {
      messageKey: "abyssalDodge",
      durationMs: 14000,
      values: { frontBack: "back", leftRight: "right" },
    },
  ]);
});

const wall = (x: number, y: number, heading = 0) =>
  "263 107:40000004:AC5A:" + x + ":" + y + ":0:" + heading;

it("reads the counterclockwise wrap from north and changes to two samples for the next cast", () => {
  const run = driver();
  run.log(100, combatInput.cast("AC59", eater));
  run.log(200, wall(-600, -310));
  run.log(300, wall(-600, -290));
  expect(run.log(400, wall(-605, -308.66)).alerts).toEqual([]);
  expect(run.log(500, wall(-595, -291.34, Math.PI / 6)).alerts).toMatchObject([
    { messageKey: "wallDouble", values: { dir1: "NNE", dir2: "SSW", inOut: "in" } },
  ]);
  run.log(1000, combatInput.action("AC5B", eater));
  run.log(1500, combatInput.cast("AC59", eater));
  expect(run.log(1600, wall(-600, -310)).alerts).toEqual([]);
  expect(run.log(1700, wall(-595, -308.66, -Math.PI / 6)).alerts).toMatchObject([
    { messageKey: "wallSingle", values: { dir: "NNW", inOut: "out" } },
  ]);
});
