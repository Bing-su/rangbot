import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const id = "ew-deep-dungeon-eureka-orthos-71-80";
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const kaliya = { id: "40000001", name: "Proto-Kaliya" };
const drone = { id: "4000000A", name: "Weapons Drone" };
const decoy = { ...drone, id: "4000000B" };

function registration() {
  const entry = registry.find((candidate) => candidate.id === id);
  if (entry === undefined) {
    throw new Error("Expected registered Eureka Orthos 71–80 floor triggers");
  }
  return entry;
}

function enter(job: number = jobIds.WAR) {
  const run = encounterDriver(registration(), id);
  run.next(combatInput.zone(1, 0, "452"));
  run.next({ kind: "playerSnapshot", elapsedMs: 1, playerId: player.id, job });
  return run;
}

const tether = (source: typeof drone, target = player) =>
  `Tether 23:${source.id}:${source.name}:${target.id}:${target.name}:0000:0000:0026:0:0:0`;

function chargePair(
  run: ReturnType<typeof enter>,
  atMs: number,
  playerEffect = "D5A",
  droneEffect = "D58",
) {
  run.log(atMs, combatInput.gain(playerEffect, kaliya, player, "00", 10));
  run.log(atMs + 100, combatInput.gain(droneEffect, kaliya, drone, "00", 10));
  run.log(atMs + 200, tether({ ...drone, id: "4000000a" }));
}

async function rendered(run: ReturnType<typeof enter>) {
  const { catalogs } = registration();
  const i18n = await content.createI18n("en", catalogs);
  return run.alerts.map((alert) =>
    (["en", "ko"] as const).map((language) => {
      const translated = content.translate(i18n, alert.messageKey, {
        language,
        values: alert.values,
      });
      if (translated.kind !== "translated") {
        throw new Error(`Missing ${language} translation for ${alert.messageKey}`);
      }
      return translated.text;
    }),
  );
}

it.each([
  ["7F7B", "Orthos Toco Toco", "global.awayFromFront"],
  ["81A8", "Orthos Primelephas", "global.outOfMelee"],
  ["81A6", "Orthos Coeurl", "global.getBehind"],
  ["7F90", "Orthos Thunderbeast", "global.getOut"],
  ["7F94", "Orthos Thunderbeast", "global.getIn"],
  ["7F7D", "Orthos Skatene", "global.outOfMelee"],
  ["81AF", "Orthos Flamebeast", "global.getBehind"],
  ["7F9B", "Bird of Orthos", "global.lookAway"],
  ["7ABF", kaliya.name, "global.getBehind"],
  ["7AC0", kaliya.name, "global.goRight"],
  ["7AC1", kaliya.name, "global.goLeft"],
] as const)(
  "matches cast %s by %s regardless of preceding events",
  (abilityId, name, messageKey) => {
    const run = enter();
    const wrongSource = combatInput.cast(abilityId, { id: kaliya.id, name: "Other caster" });
    expect(run.log(100, wrongSource).alerts).toEqual([]);
    const cast = combatInput.cast(abilityId, { id: kaliya.id, name });
    expect(run.log(200, cast).alerts).toMatchObject([
      { messageKey, severity: "alert", dueMs: 200 },
    ]);
  },
);

it("retains Gulo Gulo's extended warning and Coeurl's two escape sides", async () => {
  const run = enter();
  run.log(100, combatInput.cast("81A9", { id: kaliya.id, name: "Orthos Gulo Gulo" }));
  run.log(200, combatInput.cast("7F87", { id: drone.id, name: "Orthos Coeurl" }));
  expect(run.alerts).toMatchObject([
    { severity: "alert", dueMs: 100, durationMs: 5000 },
    { severity: "alert", dueMs: 200 },
  ]);
  expect(await rendered(run)).toEqual([
    ["Get Behind (Stay Behind)", "뒤로 이동 (뒤에 머물기)"],
    ["Go Front / Sides", "앞/옆으로"],
  ]);
});

it.each([
  [
    jobIds.WAR,
    ["Stun or Break line-of-sight to Orthos Kargas", "기절 또는 Orthos Kargas의 시야 밖으로 숨기"],
  ],
  [jobIds.WHM, ["Break line-of-sight to Orthos Kargas", "Orthos Kargas의 시야 밖으로 숨기"]],
] as const)(
  "uses the player's stun capability (%i) and warns at Ripe Banana",
  async (job, kargasText) => {
    const run = enter(job);
    run.log(100, combatInput.cast("81AA", { id: kaliya.id, name: "Orthos Kargas" }));
    run.log(200, combatInput.cast("81AB", { id: drone.id, name: "Orthos Sasquatch" }));
    expect(run.alerts).toMatchObject([
      { severity: "alert", dueMs: 100 },
      { severity: "alert", dueMs: 200 },
    ]);
    expect(await rendered(run)).toEqual([
      kargasText,
      ["Break line-of-sight to Orthos Sasquatch", "Orthos Sasquatch의 시야 밖으로 숨기"],
    ]);
  },
);

it("calls Revelation for the identified local or other target and keeps unknown targets neutral", async () => {
  const bird = { id: kaliya.id, name: "Bird of Orthos" };
  const run = enter();
  run.log(100, combatInput.cast("7F9A", bird, player));
  run.log(200, combatInput.cast("7F9A", bird, other));
  run.log(300, combatInput.cast("7F9A", bird));
  expect(run.alerts).toMatchObject([
    { severity: "alert", dueMs: 100 },
    { severity: "alert", dueMs: 200 },
    { severity: "alert", dueMs: 300 },
  ]);
  const [self, teammate, unknown] = await rendered(run);
  expect(self).toEqual(["Away from Group", "다른 사람들과 떨어지기"]);
  expect(teammate).toEqual(["Away from Other", '"Other"에게서 멀어지기']);
  expect(unknown?.[0]).not.toMatch(/Group|Other|Player/);
});

it.each([
  [jobIds.WAR, player, "global.tankCleaveOnYou"],
  [jobIds.WAR, other, "global.tankCleave"],
  [jobIds.BLU, other, "global.tankCleave"],
  [jobIds.WHM, other, "global.avoidTankCleave"],
] as const)("uses Resonance's info response for job %i", (job, target, messageKey) => {
  const run = enter(job);
  const result = run.log(100, combatInput.cast("7ABE", kaliya, target));
  expect(result.alerts).toMatchObject([{ messageKey, severity: "info", dueMs: 100 }]);
});

it("calls the live push and pull directions from the local tether's exact drone", async () => {
  const run = enter();
  run.log(100, combatInput.gain("D59", kaliya, decoy, "00", 10));
  chargePair(run, 200, "D5B", "D59");
  run.log(500, combatInput.cast("7AC2", kaliya));
  run.log(600, combatInput.cast("7AC5", kaliya));
  chargePair(run, 700, "D5A", "D59");
  run.log(1000, combatInput.cast("7AC2", kaliya));
  expect(run.alerts).toMatchObject([
    { severity: "alert", dueMs: 500 },
    { severity: "alert", dueMs: 1000 },
  ]);
  expect(await rendered(run)).toEqual([
    ["Get pushed into safe spot", "안전지대로 밀려나기"],
    ["Get pulled into safe spot", "안전지대로 당겨지기"],
  ]);
});

it.each([
  { omit: "my charge", self: false, linkedDrone: true, localTether: true },
  { omit: "linked drone charge", self: true, linkedDrone: false, localTether: true },
  { omit: "local tether", self: true, linkedDrone: true, localTether: false },
  { omit: "both charges", self: false, linkedDrone: false, localTether: true },
])("withholds the Ring direction when $omit is absent", ({ self, linkedDrone, localTether }) => {
  const run = enter();
  run.log(100, combatInput.gain("D5A", kaliya, self ? player : other, "00", 10));
  run.log(200, combatInput.gain("D58", kaliya, linkedDrone ? drone : decoy, "00", 10));
  run.log(300, tether(drone, localTether ? player : other));
  expect(run.log(500, combatInput.cast("7AC2", kaliya)).alerts).toEqual([]);
});

it.each([
  { boundary: "Ring without later cleanup", line: combatInput.cast("7AC2", kaliya) },
  { boundary: "cleanup without Ring", line: combatInput.cast("7AC5", kaliya) },
  { boundary: "observed combat exit", line: "260 104:0:0:0:1" },
  { boundary: "wipe", line: "Director 21:80034E6C:4000000F:B5D:00:00:00" },
])("does not reuse a prior Ring decision after $boundary", ({ line }) => {
  const run = enter();
  run.log(10, "260 104:0:0:0:0");
  run.log(20, "260 104:0:1:0:1");
  chargePair(run, 100);
  run.log(500, line);
  expect(run.log(1000, combatInput.cast("7AC2", kaliya)).alerts).toEqual([]);
  chargePair(run, 1500);
  expect(run.log(2000, combatInput.cast("7AC2", kaliya)).alerts).toHaveLength(1);
});

it.each([
  { chargedActor: player, effectId: "D5B", alertCount: 0 },
  { chargedActor: drone, effectId: "D59", alertCount: 0 },
  { chargedActor: decoy, effectId: "D59", alertCount: 1 },
])(
  "keeps the Ring decision only if its participants were not recharged ($chargedActor.id)",
  ({ chargedActor, effectId, alertCount }) => {
    const run = enter();
    chargePair(run, 100);
    // A newer opposite charge is evidence against the old one even if its removal was missed.
    run.log(500, combatInput.gain(effectId, kaliya, chargedActor, "00", 10));
    expect(run.log(1000, combatInput.cast("7AC2", kaliya)).alerts).toHaveLength(alertCount);
  },
);

it.each([
  { effectId: "D5B", target: player, label: "drone" },
  { effectId: "D59", target: drone, label: "player" },
])(
  "requires the next tether's $label charge when the prior Ring and cleanup were missed",
  ({ effectId, target }) => {
    const run = enter();
    chargePair(run, 100);
    run.log(500, combatInput.gain(effectId, kaliya, target, "00", 10));
    run.log(600, tether(drone));
    expect(run.log(1000, combatInput.cast("7AC2", kaliya)).alerts).toEqual([]);
  },
);

it("keeps a Ring decision when the same tether is observed again without new charge evidence", () => {
  const run = enter();
  chargePair(run, 100);
  run.log(500, tether(drone));
  expect(run.log(1000, combatInput.cast("7AC2", kaliya)).alerts).toMatchObject([
    { messageKey: "pushIntoSafeSpot", dueMs: 1000 },
  ]);
});

it.each([
  { ringAt: 10099, alertCount: 1 },
  { ringAt: 10100, alertCount: 0 },
])(
  "respects the observed charge deadline if Ring and cleanup were both missed ($ringAt ms)",
  ({ ringAt, alertCount }) => {
    const run = enter();
    // The player's earlier of the two ten-second status durations ends at 10100.
    chargePair(run, 100);
    expect(run.log(ringAt, combatInput.cast("7AC2", kaliya)).alerts).toHaveLength(alertCount);
  },
);
