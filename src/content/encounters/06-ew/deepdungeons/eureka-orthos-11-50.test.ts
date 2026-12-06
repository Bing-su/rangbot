import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const twintania = { id: "40000001", name: "Twintania's Clone" };
const chimera = { id: "40000002", name: "Servomechanical Chimera 14X" };
const floorSets = {
  "11-20": "44C",
  "21-30": "44D",
  "31-40": "44E",
  "41-50": "44F",
};

function enter(floors: keyof typeof floorSets, job: number = jobIds.WAR, logLanguage = "en") {
  const id = "ew-deep-dungeon-eureka-orthos-" + floors;
  const entry = registry.find((candidate) => candidate.id === id);
  if (entry === undefined) {
    throw new Error("Expected registered floor triggers for " + floors);
  }
  const run = encounterDriver(entry, id, logLanguage);
  run.next(combatInput.zone(1, 0, floorSets[floors]));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 1,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

it.each([
  ["11-20", "7E93", "Orthos Sawtooth", "global.goFront"],
  ["21-30", "7EA5", "Lesser Orthos Dragon", "global.awayFromFront"],
  ["21-30", "7E9D", "Orthoknight", "global.getOut"],
  ["21-30", "7EAC", "Orthos Vanara", "global.getOut"],
  ["21-30", "7EAB", "Orthos Brobinyak", "global.awayFromFront"],
  ["21-30", "7C65", "Tiamat's Clone", "getMiddle"],
  ["21-30", "7C63", "Tiamat's Clone", "global.sides"],
  ["31-40", "7EB5", "Orthos Mirrorknight", "global.lookAway"],
  ["31-40", "7F25", "Orthospider", "global.outOfMelee"],
  ["31-40", "7EC0", "Orthonaga", "global.awayFromFront"],
  ["31-40", "7EB8", "Orthotaur", "global.getOut"],
  ["31-40", "7EB7", "Orthotaur", "global.awayFromFront"],
  ["31-40", "8193", "Phantom Orthoray", "global.getBehind"],
  ["31-40", "7EB4", "Phantom Orthoray", "global.getOut"],
  ["31-40", "7EBB", "Orthochimera", "global.getOut"],
  ["31-40", "7EBC", "Orthochimera", "global.getUnder"],
  ["31-40", "7AEB", "Twintania's Clone", "global.knockback"],
  ["41-50", "8198", "Orthos Bergthurs", "global.goFront"],
  ["41-50", "7ECC", "Orthos Kelpie", "global.getOut"],
  ["41-50", "7ED9", "Orthos Goobbue", "global.getBehind"],
  ["41-50", "7EC4", "Orthos Gelato", "global.getOut"],
  ["41-50", "7ED3", "Orthos Hoarhound", "global.breakLineOfSight"],
  ["41-50", "7C75", chimera.name, "global.goRight"],
  ["41-50", "7C77", chimera.name, "global.goLeft"],
  ["41-50", "7C6B", chimera.name, "outThenIn"],
  ["41-50", "7C6C", chimera.name, "inThenOut"],
] as const)("matches floor %s cast %s by %s", (floors, abilityId, name, messageKey) => {
  const run = enter(floors);
  const id = "40000001";
  const wrongCaster = run.log(100, combatInput.cast(abilityId, { id, name: "Other" }));
  const cast = run.log(200, combatInput.cast(abilityId, { id, name }));
  expect(wrongCaster.alerts).toEqual([]);
  expect(cast.alerts).toMatchObject([{ messageKey, severity: "alert", dueMs: 200 }]);
});

it.each([jobIds.WAR, jobIds.WHM])(
  "only advises Diamondback interrupts for eligible jobs (%i)",
  (job) => {
    const run = enter("21-30", job, "ko");
    const source = { id: "40000001", name: "오르토스 장갑드래곤" };
    const cast = run.log(100, combatInput.cast("7EAF", source));
    expect(cast.alerts).toMatchObject(
      job === jobIds.WAR
        ? [{ messageKey: "global.interruptTarget", values: { target: source.name } }]
        : [],
    );
  },
);

it.each([
  [jobIds.WAR, "global.interruptOrOut"],
  [jobIds.WHM, "global.getOut"],
] as const)("warns to get out of Quake with the job's interrupt option (%i)", (job, key) => {
  const run = enter("41-50", job, "ko");
  const cast = combatInput.cast("7ED6", { id: "40000001", name: "오르토스 아케론" });
  expect(run.log(100, cast).alerts).toMatchObject([{ messageKey: key, severity: "alert" }]);
});

it.each([
  ["7C6F", "outThenIn"],
  ["7C70", "inThenOut"],
] as const)("calls the %s direction sequence two seconds after receipt", (abilityId, key) => {
  const run = enter("41-50");
  expect(run.log(1000, combatInput.cast(abilityId, chimera)).alerts).toEqual([]);
  expect(run.tick(2999).alerts).toEqual([]);
  expect(run.tick(3000).alerts).toMatchObject([{ messageKey: key, dueMs: 3000 }]);
});

it("keeps the Chimera and Cacophony tethers personal and distinct", () => {
  const run = enter("41-50");
  run.log(
    100,
    "Tether 23:40000002:Servomechanical Chimera 14X:10000002:Other:0000:0000:0039:0:0:0",
  );
  run.log(200, "Tether 23:40000003:Cacophony:10000002:Other:0000:0000:0011:0:0:0");
  run.log(300, "Tether 23:40000003:Cacophony:10000001:Player:0000:0000:0039:0:0:0");
  run.log(
    400,
    "Tether 23:40000002:Servomechanical Chimera 14X:10000001:Player:0000:0000:0039:0:0:0",
  );
  run.log(500, "Tether 23:40000003:Cacophony:10000001:Player:0000:0000:0011:0:0:0");
  expect(run.alerts).toMatchObject([
    { messageKey: "awayFromBoss", severity: "alert", dueMs: 400 },
    { messageKey: "orbOnYou", severity: "info", dueMs: 500 },
  ]);
});

it.each([
  ["31-40", "7AEC", twintania],
  ["41-50", "7C6F", chimera],
] as const)(
  "clears floor %s cast warnings on combat changes and wipe",
  (floors, abilityId, source) => {
    const cast = combatInput.cast(abilityId, source, undefined, { castTimeSeconds: 4 });
    for (const [before, reset] of [
      ["260 104:0:0:0:0", "260 104:0:1:0:1"],
      ["260 104:0:1:0:1", "260 104:0:0:0:1"],
      ["260 104:0:1:0:1", "Director 21:80034E6C:4000000F:B5D:00:00:00"],
      ["260 104:0:1:0:1", "Director 21:80034E6C:40000010:B5D:00:00:00"],
    ] as const) {
      const run = enter(floors);
      run.log(100, before);
      run.log(1000, cast);
      run.log(1500, reset);
      run.tick(4000);
      expect(run.alerts).toEqual([]);
    }
  },
);

it("calls Whei Morn and Kneeling Snath only for the local recipient", () => {
  const tiamat = enter("21-30", jobIds.WAR, "ko");
  tiamat.log(100, "TargetIcon 1B:10000002:Other:0000:0000:00C5:0000:0000:0000");
  tiamat.log(200, "TargetIcon 1B:10000001:Player:0000:0000:00C5:0000:0000:0000");
  const empuse = enter("31-40", jobIds.WAR, "ko");
  const caster = { id: "40000001", name: "오르토스 엠푸사" };
  empuse.log(100, combatInput.cast("7EC1", caster, other));
  empuse.log(200, combatInput.cast("7EC1", caster, player));
  expect(tiamat.alerts).toMatchObject([{ messageKey: "chasingPuddles", dueMs: 200 }]);
  expect(empuse.alerts).toMatchObject([{ messageKey: "global.knockback", dueMs: 200 }]);
});

it("calls Twister one second before cast completion and cancels it on floor exit", () => {
  const run = enter("31-40");
  const cast = combatInput.cast("7AEC", twintania, undefined, { castTimeSeconds: 4 });
  run.log(1000, cast);
  expect(run.tick(3999).alerts).toEqual([]);
  expect(run.tick(4000).alerts).toMatchObject([{ messageKey: "twisters", dueMs: 4000 }]);

  run.log(5000, cast);
  run.log(6000, "Territory 01:44F:Next floor");
  expect(run.tick(8000).alerts).toEqual([]);
});

it.each([{}, { targetIndex: 1, targetCount: 2 }] as const)(
  "recognizes Twisting Dive impact with effect options %j",
  (options) => {
    const run = enter("31-40");
    const cast = run.log(1000, combatInput.cast("7AEF", twintania));
    expect(cast.alerts).toMatchObject([{ messageKey: "divebomb", dueMs: 1000 }]);
    expect(run.tick(2000).alerts).toEqual([]);
    const impact = run.log(2200, combatInput.action("7AEF", twintania, options));
    expect(impact.alerts).toMatchObject([{ messageKey: "twisters", dueMs: 2200 }]);

    const impactWithoutCast = run.log(9000, combatInput.action("7AEF", twintania, options));
    expect(impactWithoutCast.alerts).toMatchObject([{ messageKey: "twisters", dueMs: 9000 }]);
  },
);
