import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-trial-enuo-ex");
if (registration === undefined) {
  throw new Error("Missing The Unmaking (Extreme)");
}
const entry = registration;
const boss = { id: "40000001", name: "Enuo" };
const shadow = { id: "40000010", name: "Looming Shadow" };
const add = { id: "40000011", name: "Soothing Shadow" };
const player = { id: "10000001", name: "Player" };
const wipe = "Director 21:80000000:4000000F:00:00:00:00";

function driver(options: Record<string, string> = {}, language = "en") {
  const run = encounterDriver(entry, "enuo-ex", language, options);
  run.next(combatInput.zone(1, 0, "552"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: jobIds.PLD,
  });
  return run;
}

function mapEffect(flags: string, location = "01") {
  return `257 101:800375A9:${flags}:${location}:00:0000`;
}

type Pose = readonly [x: number, y: number];
const cardinalPoses: readonly Pose[] = [
  [100, 90],
  [110, 100],
  [100, 110],
  [90, 100],
];
function extra(id: string, actorId: string, [x, y]: Pose, heading = Math.PI) {
  return `263 107:${actorId}:${id}:${x}:${y}:0:${heading}`;
}

function marker(markerId: string, targetId: string) {
  return `TargetIcon 1B:${targetId}:Target:0000:0000:${markerId}:0000:0000:0000`;
}

it("realigns tower casts and exits the beacon repeat at the portal break", () => {
  const run = driver();
  run.log(100, "260 104:0:0:1:0");
  run.log(200, "260 104:0:1:0:1");
  run.log(177100, combatInput.cast("C35D", add));
  run.log(222000, combatInput.cast("C35D", add));
  expect(run.upcoming().find(({ id }) => id.endsWith("/empty-shadow-1839"))?.remainingMs).toBe(
    7000,
  );
  expect(run.log(230000, mapEffect("00200010")).structured?.frame.phaseId).toBe("fight/beacon");
  expect(run.tick(232500).structured?.frame.phaseId).toBe("fight/beacon-repeat");
  run.log(246500, combatInput.action("C361", add));
  expect(run.upcoming().find(({ id }) => id.endsWith("/nothingness-3055"))?.remainingMs).toBe(3000);
  expect(run.log(260000, mapEffect("02000100")).structured?.frame.phaseId).toBe("fight/portal");
  expect(run.tick(281700).structured?.frame.phaseId).toBe("fight/second");
});

it("recovers directly on the Lightless World impact and wipes", () => {
  const run = driver({}, "ko");
  const koBoss = { ...boss, name: "에누오" };
  expect(run.log(1000, combatInput.action("C36F", koBoss)).structured?.frame.phaseId).toBe(
    "fight/second",
  );
  expect(run.upcoming().find(({ id }) => id.endsWith("/almagest-5197"))?.remainingMs).toBe(11800);
  expect(run.log(2000, wipe).structured?.frame.phaseId).toBeUndefined();
  expect(run.log(3000, combatInput.action("C37E", koBoss)).structured?.frame.phaseId).toBe(
    "fight/second",
  );
});

function darkOrbs(run: ReturnType<typeof driver>) {
  for (const [index, [x, y]] of cardinalPoses.entries()) {
    const id = "4000002" + index;
    run.log(
      310 + index * 10,
      `AddCombatant 03:${id}:Orb:00:64:0000:00::14095:18701:1:1:0:0:0:0:${x}:${y}:0:0`,
    );
  }
  for (const index of [0, 0, 1, 2, 3]) {
    const id = "4000002" + index;
    const at = 410 + index * 10;
    run.log(at, `Tether 23:${id}:Orb:${player.id}:${player.name}:0000:0000:0196:0000:0000:0000`);
  }
}

it.each([
  ["tank", "tankOrbs", { direction: "NNE" }],
  ["1", "orbSoaks", { light: "NE", dark: "N" }],
  ["2", "orbSoaks", { light: "SE", dark: "E" }],
  ["3", "orbSoaks", { light: "SW", dark: "S" }],
  ["4", "orbSoaks", { light: "NW", dark: "W" }],
])(
  "selects the %s orb priority after four distinct dark positions",
  (strategy, messageKey, values) => {
    const run = driver({ "dt-trial-enuo-ex.gazeOrbStrat": strategy });
    run.log(100, extra("C355", boss.id, [100, 100]));
    expect(run.tick(299).alerts).toEqual([]);
    expect(run.tick(300).alerts).toMatchObject([{ messageKey: "gazePath", dueMs: 300 }]);
    darkOrbs(run);
    expect(run.alerts.filter((alert) => alert.messageKey !== "gazePath")).toMatchObject([
      { messageKey, values, dueMs: 440 },
    ]);
  },
);

it.each([
  ["1", true, "aimConeAt", "ENE"],
  ["2", false, "soakTowerAt", "ESE"],
  ["3", true, "aimConeAt", "WSW"],
  ["4", false, "soakTowerAt", "WNW"],
])(
  "assigns the %s intercardinal slot with personal cone=%s",
  (strategy, personal, messageKey, direction) => {
    const run = driver({ "dt-trial-enuo-ex.addPhaseStrat": strategy });
    for (const [index, pose] of cardinalPoses.entries()) {
      run.log(100 + index, extra("C35D", "4000002" + index, pose));
    }
    run.log(200, combatInput.cast("C374", shadow));
    for (const [index, id] of [
      "10000002",
      "10000003",
      "10000004",
      personal ? player.id : "10000005",
    ].entries()) {
      run.log(210 + index, marker("02D1", id));
    }
    expect(run.tick(299).alerts).toEqual([]);
    expect(run.tick(300).alerts).toMatchObject([{ messageKey, values: { direction }, dueMs: 300 }]);
  },
);

it("uses the known cone assignment when tower positions are missing", () => {
  const run = driver({ "dt-trial-enuo-ex.addPhaseStrat": "3" });
  run.log(100, marker("02D1", player.id));
  run.log(200, combatInput.cast("C374", shadow));
  expect(run.tick(300).alerts).toMatchObject([{ messageKey: "coneOnYou" }]);
  run.log(400, combatInput.cast("C374", shadow));
  expect(run.tick(500).alerts).toEqual([]);
});

it("resolves the under-boss portal pattern and stack variant at the original deadline", async () => {
  const run = driver();
  run.log(100, marker("02BD", player.id));
  run.log(200, extra("C33C", boss.id, [100, 100]));
  run.log(300, extra("C339", shadow.id, [100, 90]));
  expect(run.tick(699).alerts).toEqual([]);
  const [alert] = run.tick(700).alerts;
  expect(alert).toMatchObject({ messageKey: "underBoss", durationMs: 6000, dueMs: 700 });
  const [en, ko] = await Promise.all([
    content.createI18n("en", entry.catalogs),
    content.createI18n("ko", entry.catalogs),
  ]);
  const options = { values: alert?.values };
  expect(content.translate(en, "underBoss", options)).toMatchObject({
    text: "Under Boss + Away from N + Healer Groups",
  });
  expect(content.translate(ko, "underBoss", options)).toMatchObject({
    text: "보스 아래 + 북 멀어지기 + 힐러 그룹",
  });
});

it.each([
  [["C341", "C341"], "intercardinalSafe"],
  [["C342", "C343", "C342", "C343"], "getMiddle"],
  [["C341", "C342", "C343"], "passageSafe"],
])("waits for the complete Passage of Naught pattern %s", (abilities, messageKey) => {
  const run = driver();
  for (const [index, id] of abilities.entries()) {
    run.log(100 + index, extra(id, "4000002" + index, [100, 90]));
  }
  expect(run.alerts).toMatchObject([{ messageKey, dueMs: 100 + abilities.length - 1 }]);
});

it("starts the pyretic countdown on impact and suppresses duplicate action packets", () => {
  const run = driver();
  expect(run.log(100, combatInput.cast("C378", boss)).alerts).toMatchObject([
    { messageKey: "meltdown", dueMs: 100 },
  ]);
  const impact = combatInput.action("C378", boss);
  expect(run.log(200, impact.replace(/^21\|/, "22|")).alerts).toMatchObject([
    { messageKey: "stopThenSpread", dueMs: 200, countdownMs: 2000, durationMs: 5000 },
  ]);
  expect(run.log(300, impact).alerts).toEqual([]);
});

it("starts the next Passage volley without a partial volley from the previous cast", () => {
  const run = driver();
  run.log(1000, extra("C341", "40000010", [100, 90]));
  for (const [index, ability] of ["C342", "C343", "C342", "C343"].entries()) {
    run.log(12300 + index * 20, extra(ability, "4000002" + index, [100, 90]));
  }
  expect(run.alerts).toMatchObject([{ messageKey: "getMiddle", dueMs: 12360 }]);
});
