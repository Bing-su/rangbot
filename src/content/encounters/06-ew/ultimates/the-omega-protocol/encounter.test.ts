import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";
import timeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const omega = { id: "40000001", name: "Omega" };
const omegaM = { id: "40000002", name: "Omega-M" };
const alphaOmega = { id: "40000003", name: "Alpha Omega" };
const player = { id: "10000001", name: "Player" };
const entry = encounter(loadEncounterAssets("./encounters/06-ew/ultimates/the-omega-protocol"));

function start() {
  const run = encounterDriver(entry, "top");
  run.next({ kind: "zoneSnapshot", zoneId: "462", elapsedMs: 0 });
  run.next({ kind: "playerSnapshot", playerId: player.id, job: jobIds.WHM, elapsedMs: 1 });
  return run;
}

const memory = (id: string, baseId: string, weapon: number, x: number, y: number) =>
  `261|2025-06-25T10:10:10.0000000+00:00|Add|${id}|Omega|TOP clone|BNpcID|${baseId}|WeaponId|${weapon}|PosX|${x}|PosY|${y}|abcdef0123456789`;

function sniperTarget(index: number) {
  return { id: `1000000${index}`, name: `Player ${index}` };
}

it.each([
  {
    name: "spread observed",
    spread: [1, 2, 3, 4],
    stack: [5, 6],
    expected: [{ messageKey: "global.spread" }],
  },
  { name: "own spread missing", spread: [2, 3, 4], stack: [5, 6], expected: [] },
  {
    name: "confirmed unmarked",
    spread: [2, 3, 4, 5],
    stack: [6, 7],
    expected: [
      { messageKey: "unmarkedSniperStack", values: { first: "Player 6", second: "Player 7" } },
      { messageKey: "sniperStackPartner", values: { player: "Player 8" } },
    ],
  },
  {
    name: "confirmed unmarked with padded roster IDs",
    idPadding: "00",
    spread: [2, 3, 4, 5],
    stack: [6, 7],
    expected: [
      { messageKey: "unmarkedSniperStack", values: { first: "Player 6", second: "Player 7" } },
      { messageKey: "sniperStackPartner", values: { player: "Player 8" } },
    ],
  },
  {
    name: "confirmed stack with an unrelated omission",
    spread: [2, 3, 4],
    stack: [1, 6],
    expected: [
      { messageKey: "global.stackMarker" },
      { messageKey: "sniperStackPartner", values: { player: "Player 6" } },
    ],
  },
])(
  "uses Sniper Cannon data at the stack deadline ($name)",
  ({ spread, stack, expected, idPadding = "" }) => {
    const run = start();
    run.next({
      kind: "overlayEvent",
      elapsedMs: 2,
      payload: JSON.stringify({
        type: "PartyChanged",
        party: Array.from({ length: 8 }, (_, index) => {
          const actor = sniperTarget(index + 1);
          return {
            ...actor,
            id: `${idPadding}${actor.id}`,
            job: jobIds.WHM,
            worldId: 0,
            level: 90,
            flags: 1,
            inParty: true,
            contentId: 0,
            objectId: Number.parseInt(actor.id, 16),
            territoryType: 1122,
            partyType: "Party",
          };
        }),
        partyInfo: {
          allianceFlags: 0,
          currentPartyFlags: 0,
          memberCount: 8,
          partyId: 0,
          partyId_2: 0,
          partyLeaderIndex: 0,
        },
      }),
    });
    run.log(243000, combatInput.action("7B13", omega));
    for (const index of spread) {
      run.log(256000, combatInput.gain("D61", omega, sniperTarget(index)));
    }
    for (const index of stack) {
      run.log(256010, combatInput.gain("D62", omega, sniperTarget(index)));
    }
    expect(run.tick(256509).alerts).toEqual([]);
    run.tick(256510);
    expect(run.alerts).toMatchObject(expected);
  },
);

it("uses six independent phase origins and the recovery cast at the original offset", () => {
  const idle = timelineRuntime.create(timelineDocument.read(timeline));
  let frame = advance(idle, 100, "InCombat", { inGameCombat: "1", isGameEntering: "1" });
  expect(frame.phaseId).toBe("beetle/main");
  frame = advance(frame, 132000, "MapEffect", { flags: "00020001", location: "0A" });
  expect(frame.phaseId).toBe("party-synergy/main");
  frame = advance(frame, 243000, "Ability", { id: "7B13", source: "Omega" });
  expect(frame.phaseId).toBe("hello-world/main");
  frame = advance(frame, 431000, "Ability", { id: "7B47", source: "Omega" });
  expect(frame.phaseId).toBe("blue-screen/main");
  frame = advance(frame, 502000, "Ability", { id: "7B7C", source: "Omega" });
  expect(frame.phaseId).toBe("run-dynamis/main");
  frame = advance(frame, 860000, "Ability", { id: "7F72", source: "Omega-F" });
  expect(frame.phaseId).toBe("alpha-omega/main");
  const late = advance(idle, 50000, "StartsUsing", { id: "7B40", source: "Omega" });
  expect(late.phaseId).toBe("party-synergy/main");
  expect(timelineRuntime.project(late, { horizonMs: 15000, maxRows: 4 }).rows[0]).toMatchObject({
    eventId: "party-synergy/main/firewall-2064",
    remainingMs: 3000,
  });
});

it("advances each Blaster once across 21/22 and uses the opposite-order tether", () => {
  const run = start();
  run.log(100, combatInput.cast("7B03", omega));
  run.log(200, combatInput.gain("BBC", omega, player, "00", 30));
  expect(run.tick(700).alerts).toMatchObject([
    { messageKey: "inLineUnknown", dueMs: 700, values: { number: 1 } },
  ]);
  expect(run.log(1000, combatInput.cast("7B07", omega)).alerts).toMatchObject([
    { messageKey: "blasterTower", severity: "alert", values: { number: 1 }, durationMs: 7000 },
  ]);
  expect(
    run.log(10000, combatInput.action("7B08", omega, { actionSequence: "104" })).alerts,
  ).toMatchObject([{ messageKey: "round", severity: "info", values: { number: 2 } }]);
  expect(
    run.log(
      10001,
      combatInput.action("7B08", omega, {
        actionSequence: "104",
        targetIndex: 1,
        targetCount: 2,
      }),
    ).alerts,
  ).toEqual([]);
  expect(
    run.log(
      19000,
      combatInput.action("7B08", omega, {
        actionSequence: "205",
        targetIndex: 1,
        targetCount: 2,
      }),
    ).alerts,
  ).toMatchObject([
    { messageKey: "blasterTether", severity: "alert", values: { number: 3 }, durationMs: 7000 },
  ]);
});

it("uses phase and effect duration for Omega Near and Distant warnings", () => {
  const run = start();
  run.log(1000, combatInput.cast("8015", omegaM));
  run.log(2000, combatInput.gain("D72", omega, player, "00", 32));
  run.log(2400, combatInput.gain("D73", omega, player, "00", 50));
  expect(run.tick(21999).alerts).toEqual([]);
  expect(run.tick(22000).alerts).toMatchObject([{ messageKey: "trio.near", durationMs: 8000 }]);
  expect(run.tick(37399).alerts).toEqual([]);
  expect(run.tick(37400).alerts).toMatchObject([{ messageKey: "trio.distant", durationMs: 8000 }]);
});

it("labels the opposite-color Hello World tower as a stack", () => {
  const run = start();
  const second = { id: "10000002", name: "Second" };
  const third = { id: "10000003", name: "Third" };
  run.log(100, combatInput.gain("D6D", omega, second, "00", 12));
  run.log(110, combatInput.gain("D6D", omega, third, "00", 12));
  run.log(120, combatInput.gain("D6E", omega, second, "00", 12));
  run.log(130, combatInput.gain("D6E", omega, third, "00", 12));
  expect(run.tick(600).alerts).toMatchObject([
    { messageKey: "defamation.red", severity: "info", dueMs: 600 },
  ]);
  run.log(700, combatInput.gain("D65", omega, player, "00", 27));
  expect(run.log(710, combatInput.cast("7B6F", omega)).alerts).toMatchObject([
    { messageKey: "towerStack", severity: "info", values: { color: "blue" } },
  ]);
});

it("withholds the Latent Defect tower mechanic when Defamation color is unknown", () => {
  const run = start();
  const other = { id: "10000002", name: "Other" };
  run.log(414500, combatInput.action("7B13", omega));
  run.log(450000, combatInput.gain("D6E", omega, player));
  run.log(450010, combatInput.gain("D6E", omega, other));
  run.log(455000, combatInput.gain("DC6", omega, player));
  const cast = run.log(455400, combatInput.cast("7B6F", omega));
  expect(cast.alerts).toEqual([]);
  expect(cast.ruleTrace).toContainEqual(
    expect.objectContaining({ reason: "insufficientEvidence" }),
  );
});

it("stops giving Latent Defect tower orders to a player who passed Rot", () => {
  const run = start();
  const other = { id: "10000002", name: "Other" };
  run.log(414500, combatInput.action("7B13", omega));
  run.log(441400, combatInput.gain("D6D", omega, other, "00", 12));
  run.log(441410, combatInput.gain("D6E", omega, other, "00", 12));
  run.log(455000, combatInput.gain("DC6", omega, player, "00", 27));
  expect(run.log(455400, combatInput.cast("7B6F", omega)).alerts).toMatchObject([
    { messageKey: "towerDefamation", values: { color: "red" } },
  ]);
  run.log(464400, combatInput.action("7B6F", omega));
  // The tower resolution effects are missing, but the old holder's loss and the new gain arrive.
  run.log(
    468100,
    `StatusRemove 1E:DC6:Effect:0.00:${omega.id}:${omega.name}:${player.id}:${player.name}:00:50000:50000`,
  );
  run.log(468101, combatInput.gain("DC6", omega, other, "00", 27));
  expect(run.log(476400, combatInput.cast("7B6F", omega)).alerts).toEqual([]);
});

it.each([
  ["3D62", "3D63"],
  ["003d62", "0003D63"],
])(
  "uses living Party Synergy clones %s and %s at the settled deadline",
  (firstClone, secondClone) => {
    const run = start();
    run.log(100, combatInput.cast("7B40", omega));
    run.log(1000, combatInput.action("7B3E", omega));
    run.log(2000, memory("40000015", firstClone, 4, 105, 90));
    run.log(2010, memory("40000016", secondClone, 3, 95, 110));
    expect(run.tick(6499).alerts).toEqual([]);
    expect(run.tick(6500).alerts).toMatchObject([
      { messageKey: "blizzardStrength", severity: "alert", dueMs: 6500 },
    ]);
  },
);

it("resolves Omega clone weapons, dodge rotation, and arrival reminder", () => {
  const run = start();
  run.log(1000, combatInput.cast("8015", omegaM));
  run.log(1500, combatInput.action("8015", omegaM));
  run.log(1580, memory("40000015", "3D69", 3, 107, 93));
  run.log(1600, memory("40000016", "3D6A", 4, 93, 107));
  run.log(1620, memory("40000012", "3D69", 2, 93, 107));
  run.log(1640, memory("40000013", "3D6A", 3, 107, 93));
  expect(run.tick(5500).alerts).toMatchObject([
    {
      messageKey: "omegaPreSafe",
      values: { distance: "close", northSouth: "S", eastWest: "W" },
    },
  ]);
  expect(
    run.log(6000, combatInput.cast("7B9B", omega, player, { castTimeSeconds: 6 })).alerts,
  ).toMatchObject([
    {
      messageKey: "omegaSafe",
      values: {
        firstDistance: "close",
        firstDirection: "W",
        secondDistance: "far",
        secondDirection: "S",
        rotation: "right",
      },
    },
  ]);
  expect(run.tick(11999).alerts).toEqual([]);
  expect(run.tick(12000).alerts).toMatchObject([
    {
      messageKey: "omegaSafeReminder",
      values: { distance: "far", direction: "S", rotation: "right" },
    },
  ]);
});

it("calls inside first for two Cosmo Arrow casters within 100ms", () => {
  const run = start();
  run.log(100, combatInput.cast("7BA3", omega));
  run.log(170, combatInput.cast("7BA3", alphaOmega));
  expect(run.tick(199).alerts).toEqual([]);
  expect(run.tick(200).alerts).toMatchObject([
    { messageKey: "arrowInFirst", severity: "info", durationMs: 7000 },
  ]);
});

it.each([false, true])(
  "opens a fresh Cosmo Arrow round with the previous last dodge omitted: %s",
  (omitLast) => {
    const run = start();
    run.log(1182200, combatInput.action("7BA2", alphaOmega));
    run.log(1182230, combatInput.cast("7BA3", alphaOmega));
    run.log(1182270, combatInput.cast("7BA3", omega));
    expect(run.tick(1182330).alerts).toMatchObject([{ messageKey: "arrowInFirst" }]);
    run.log(1187300, combatInput.action("7BA3", alphaOmega));
    const dodges = omitLast ? 5 : 6;
    for (let index = 0; index < dodges; index += 1) {
      run.log(1188800 + index * 1350, combatInput.action("7BA4", alphaOmega));
    }

    // A telegraph just ahead of its opening effect already belongs to the second round.
    run.log(1258650, combatInput.cast("7BA3", alphaOmega));
    run.log(1258700, combatInput.action("7BA2", alphaOmega));
    expect(run.tick(1258749).alerts).toEqual([]);
    expect(run.tick(1258750).alerts).toMatchObject([{ messageKey: "arrowOutFirst" }]);
    expect(run.log(1263700, combatInput.action("7BA3", alphaOmega)).alerts).toMatchObject([
      { messageKey: "arrowOutWait" },
    ]);
  },
);

it.each([0, 1, 2])(
  "uses the second Unlimited Wave Cannon's flare positions with %s previous casts omitted",
  (omitted) => {
    const run = start();
    const flare = (index: number) => ({ ...alphaOmega, id: `400000${index}` });
    const first = [flare(20), flare(21), flare(22), flare(23)] as const;
    run.log(1210000, combatInput.cast("7BAC", alphaOmega));
    run.log(1210200, combatInput.cast("7BAD", first[0]));
    run.log(1211200, combatInput.cast("7BAD", first[1]));
    const firstQuery = run.request(run.tick(1211500));
    expect(firstQuery).toMatchObject({ actorIds: ["40000020", "40000021"] });
    expect(
      run.reply(1211510, firstQuery, {
        kind: "positions",
        positions: [
          { actorId: "40000020", sampledAtMs: 1211510, x: 100, y: 76 },
          { actorId: "40000021", sampledAtMs: 1211510, x: 124, y: 100 },
        ],
      }).alerts,
    ).toMatchObject([{ messageKey: "flareDodge", values: { start: "NW", rotation: "clockwise" } }]);
    for (const [index, caster] of first.slice(2, first.length - omitted).entries()) {
      run.log(1212200 + index * 1000, combatInput.cast("7BAD", caster));
    }

    run.log(1286300, combatInput.cast("7BAD", flare(25)));
    expect(run.log(1286300, combatInput.cast("7BAC", alphaOmega)).alerts).toMatchObject([
      { messageKey: "baitMiddle", dueMs: 1286300 },
    ]);
    run.log(1286400, combatInput.cast("7BAD", flare(25)));
    run.log(1287300, combatInput.cast("7BAD", flare(26)));
    expect(run.tick(1287799).positionRequests).toEqual([]);
    const secondQuery = run.request(run.tick(1287800));
    expect(secondQuery).toMatchObject({ actorIds: ["40000025", "40000026"] });
    expect(
      run.reply(1287810, secondQuery, {
        kind: "positions",
        positions: [
          { actorId: "40000025", sampledAtMs: 1287810, x: 124, y: 100 },
          { actorId: "40000026", sampledAtMs: 1287810, x: 100, y: 124 },
        ],
      }).alerts,
    ).toMatchObject([{ messageKey: "flareDodge", values: { start: "NE", rotation: "clockwise" } }]);
  },
);

it("keeps a pre-cast Omega clone when later memory only reports changed weapon", () => {
  const run = start();
  run.log(100, combatInput.cast("8014", omegaM));
  run.log(980, memory("40000015", "3D69", 3, 107, 93));
  run.log(990, memory("40000016", "3D6A", 0, 93, 107));
  run.log(1000, combatInput.cast("8015", omegaM));
  run.log(1500, combatInput.action("8015", omegaM));
  run.log(1600, memory("40000012", "3D69", 2, 93, 107));
  run.log(1640, memory("40000013", "3D6A", 3, 107, 93));
  run.log(
    4200,
    "261|2025-06-25T10:10:10.0000000+00:00|Change|40000016|WeaponId|4|abcdef0123456789",
  );
  expect(run.tick(5500).alerts).toMatchObject([
    { messageKey: "omegaPreSafe", values: { distance: "close", northSouth: "S", eastWest: "W" } },
  ]);
  expect(run.failures).toEqual([]);
});
