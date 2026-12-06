import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-trial-enuo");
if (registration === undefined) {
  throw new Error("Missing The Unmaking");
}
const entry = registration;
const boss = { id: "40000001", name: "Enuo" };
const shadow = { id: "40000010", name: "Looming Shadow" };
const uncast = { id: "40000011", name: "Uncast Shadow" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const wipe = "Director 21:80000000:4000000F:00:00:00:00";

function driver(language = "en") {
  const run = encounterDriver(entry, "enuo", language);
  run.next(combatInput.zone(1, 0, "551"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: jobIds.PLD,
  });
  return run;
}

function effect(flags: string, location: string) {
  return `257 101:800375A9:${flags}:${location}:00:0000`;
}

function extra(id: string, sourceId: string, x: number, y: number, heading = 0) {
  return `263 107:${sourceId}:${id}:${x}:${y}:0:${heading}`;
}

it("repeats the add clock, corrects it on the closing hit and advances at the beacon pulse", () => {
  const run = driver();
  run.log(100, "260 104:0:0:1:0");
  expect(run.log(200, "260 104:0:1:0:1").structured?.frame.phaseId).toBe("fight/opening");
  expect(run.tick(185400).structured?.frame.phaseId).toBe("fight/add-lines");
  run.log(199900, combatInput.action("C326", uncast));
  expect(run.upcoming().find(({ id }) => id.endsWith("/nothingness-1882"))?.remainingMs).toBe(3000);
  expect(run.log(220000, effect("00020001", "09")).structured?.frame.phaseId).toBe(
    "fight/add-lines",
  );
  const beacon = run.log(221000, effect("00020001", "03"));
  expect(beacon.structured?.frame.phaseId).toBe("fight/beacon");
  expect(beacon.alerts).toMatchObject([{ messageKey: "killBeacon", dueMs: 221000 }]);
  expect(run.upcoming().find(({ id }) => id.endsWith("/nothingness-3060"))?.remainingMs).toBe(6400);
  expect(run.tick(227400).structured?.frame.phaseId).toBe("fight/beacon-lines");
});

it.each([true, false])("advances to Lightless World from the portal route: %s", (portal) => {
  const run = driver("ko");
  run.log(10000, effect("00020001", "03"));
  const koBoss = { ...boss, name: "에누오" };
  if (portal) {
    run.log(20000, effect("02000100", "03"));
  }
  const cast = run.log(70000, combatInput.cast("C327", koBoss));
  expect(cast.structured?.frame.phaseId).toBe("fight/second-opening");
  expect(cast.alerts).toMatchObject([{ messageKey: "global.bigAoe", durationMs: 8300 }]);
  expect(
    run.upcoming().find(({ id }) => id.endsWith("/lightless-world-castbar-4996"))?.remainingMs,
  ).toBe(5000);
  expect(run.tick(150700).structured?.frame.phaseId).toBe("fight/second-repeat");
});

it("keeps early map pulses outside the source's phase-switch windows", () => {
  const run = driver();
  run.log(100, "260 104:0:0:1:0");
  run.log(200, "260 104:0:1:0:1");
  expect(run.log(10000, effect("02000100", "03")).structured?.frame.phaseId).toBe("fight/opening");
  expect(run.log(90000, effect("00020001", "04")).structured?.frame.phaseId).toBe("fight/opening");
});

it("keeps the second-phase clock through the mid-cycle Almagest and realigns at the end", () => {
  const run = driver();
  run.log(1000, combatInput.cast("C327", boss));
  run.tick(81700);
  run.log(229700, combatInput.action("C308", boss));
  expect(run.upcoming().map(({ id }) => id)).toContain("fight/second-repeat/middle-7345");
  run.log(290400, combatInput.action("C308", boss));
  expect(run.upcoming().find(({ id }) => id.endsWith("/middle-5787"))?.remainingMs).toBe(3400);
});

it("uses the impact for timeline recovery and waits for the nameplate to announce adds", () => {
  const run = driver();
  const impact = combatInput.action("C33D", shadow).replace(/^21\|/, "22|");
  expect(run.log(1000, impact).structured?.frame.phaseId).toBe("fight/opening");
  expect(run.tick(2000).alerts).toEqual([]);
  expect(run.log(2500, combatInput.nameToggle(shadow, "00")).alerts).toEqual([]);
  expect(run.log(2700, combatInput.nameToggle(uncast, "01")).alerts).toEqual([]);
  expect(run.log(3000, combatInput.nameToggle(shadow, "01")).alerts).toMatchObject([
    { messageKey: "killAdds", speechKey: "killAdds", severity: "info", dueMs: 3000 },
  ]);
  expect(run.log(3100, combatInput.nameToggle(shadow, "01")).alerts).toEqual([]);
  run.log(4000, wipe);
  expect(run.log(5000, combatInput.nameToggle(shadow, "01")).alerts).toMatchObject([
    { messageKey: "killAdds", dueMs: 5000 },
  ]);
});

it("announces adds on the Korean nameplate signal after a mid-fight join", () => {
  const run = driver("ko");
  const spawn = run.log(900, combatInput.nameToggle({ ...shadow, name: "공허한 큰 그림자" }, "01"));
  expect(spawn.alerts).toMatchObject([{ messageKey: "killAdds", dueMs: 900 }]);
});

it.each([
  { portals: [[100, 90]], key: "awayFromPortal", values: { direction: "N" } },
  {
    portals: [
      [100, 100],
      [100, 90],
    ],
    key: "awayFromPortalAndOut",
    values: { direction: "N" },
  },
  {
    portals: [
      [100, 90],
      [100, 110],
    ],
    key: "maxMeleeBetween",
    values: { first: "E", second: "W" },
  },
  {
    portals: [
      [100, 90],
      [110, 110],
    ],
    key: "maxMeleeAt",
    values: { direction: "WSW" },
  },
  {
    portals: [
      [110, 110],
      [100, 90],
    ],
    key: "maxMeleeAt",
    values: { direction: "WSW" },
  },
])("collects $portals through the original half-second window", ({ portals, key, values }) => {
  const run = driver();
  for (const [index, [x = 100, y = 100]] of portals.entries()) {
    run.log(100 + index * 300, extra("C30D", "4000001" + index, x, y));
  }
  expect(run.tick(599).alerts).toEqual([]);
  expect(run.tick(600).alerts).toMatchObject([
    { messageKey: key, dueMs: 600, values, durationMs: 6000 },
  ]);
  expect(run.tick(900).alerts).toEqual([]);
});

it("rotates from the observed cone heading and preserves the bilingual endpoints", async () => {
  const run = driver();
  run.log(100, extra("C321", boss.id, 100, 100, Math.PI));
  run.log(200, combatInput.cast("C320", boss));
  expect(run.tick(299).alerts).toEqual([]);
  const [alert] = run.tick(300).alerts;
  expect(alert).toMatchObject({
    messageKey: "gazePath",
    durationMs: 11300,
    dueMs: 300,
  });
  const [en, ko] = await Promise.all([
    content.createI18n("en", entry.catalogs),
    content.createI18n("ko", entry.catalogs),
  ]);
  expect(content.translate(en, "gazePath", { values: alert?.values })).toMatchObject({
    text: "NE Counter-Clockwise => W",
  });
  expect(content.translate(ko, "gazePath", { values: alert?.values })).toMatchObject({
    text: "북동 반시계방향 => 서",
  });
});

it("requires two distinct flare targets and keeps the first cast's deadline", () => {
  const run = driver();
  run.log(100, combatInput.cast("C32E", boss, player));
  run.log(120, combatInput.cast("C32E", boss, player));
  expect(run.tick(200).alerts).toEqual([]);
  run.log(300, combatInput.cast("C32E", boss, player));
  run.log(350, combatInput.cast("C32E", boss, other));
  expect(run.tick(399).alerts).toEqual([]);
  expect(run.tick(400).alerts).toMatchObject([
    { messageKey: "tankFlareOnYou", dueMs: 400, durationMs: 6000 },
  ]);
});

it.each(["", "00"])(
  "gets the stack player from data0 and the party roster (prefix %j)",
  (padding) => {
    const run = driver();
    run.next({
      kind: "overlayEvent",
      elapsedMs: 1,
      payload: JSON.stringify({
        type: "PartyChanged",
        party: [
          {
            id: `${padding}${other.id}`,
            name: "Party Member",
            worldId: 0,
            job: jobIds.WHM,
            level: 100,
            flags: 1,
            inParty: true,
            contentId: 0,
            objectId: 0x10000002,
            territoryType: 1361,
            partyType: "Party",
          },
        ],
        partyInfo: {
          allianceFlags: 0,
          currentPartyFlags: 0,
          memberCount: 1,
          partyId: 0,
          partyId_2: 0,
          partyLeaderIndex: 0,
        },
      }),
    });
    const prefix = "TargetIcon 1B:40000001:Enuo:0000:0000:02CF:";
    expect(run.log(100, prefix + `${padding}${other.id}:0000:0000`).alerts).toMatchObject([
      { messageKey: "global.stackOnPlayer", values: { player: "Party Member" }, durationMs: 7700 },
    ]);
    expect(run.log(200, prefix + player.id + ":0000:0000").alerts).toMatchObject([
      { messageKey: "global.stackOnYou" },
    ]);
    expect(run.log(300, prefix + "40000001:0000:0000").alerts).toEqual([]);
  },
);
