import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { definitions } from "$src/resources/protocol/log-lines";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";

vi.setConfig({ testTimeout: 5000 });

const registration = encounter(loadEncounterAssets("./encounters/06-ew/raids/p8s"));
const boss = { id: "40000001", name: "Hephaistos" };
const player = { id: "10000001", name: "Player One" };
const other = { id: "10000002", name: "Party Two" };

function enter() {
  const run = encounterDriver(registration, "p8s");
  run.next({ kind: "zoneSnapshot", zoneId: "440", elapsedMs: 0 });
  run.log(
    0,
    `02|2021-04-26T14:19:48.0400000-04:00|${player.id}|${player.name}|00000000000000000000000000000000`,
  );
  return run;
}

function waveTarget(
  abilityId: string,
  actionSequence: string,
  timestampMs: number,
  target: typeof player,
  targetIndex: number,
) {
  const fields = combatInput
    .action(abilityId, boss, { actionSequence, target, targetIndex, targetCount: 2 })
    .split("|");
  fields[1] = new Date(timestampMs).toISOString();
  return fields.join("|");
}

it("starts the final phase autos reminder after the silently suppressed opening", () => {
  const run = enter();
  run.log(100, "260 104:0:0:1:1");
  run.log(200, "260 104:1:1:1:1");
  run.log(5200, combatInput.action("72C2", boss));
  run.log(11200, combatInput.cast("79DF", boss));
  expect(run.tick(14200).alerts).toEqual([]);
  run.log(16200, combatInput.action("79DF", boss));
  expect(run.tick(24400).alerts).toEqual([]);
  expect(run.tick(27500).alerts).toEqual([]);
  expect(run.tick(83899).alerts).toEqual([]);
  expect(run.tick(83900).alerts).toMatchObject([{ messageKey: "tankAutos", dueMs: 83900 }]);
  expect(run.tick(87000).alerts).toEqual([]);
});

it("combines the stored Sunforge idea once and suppresses the redundant Pinion cast", () => {
  const run = enter();
  expect(run.log(100, combatInput.cast("7914", boss)).alerts).toMatchObject([
    { messageKey: "conceptual.spread", severity: "info" },
  ]);
  expect(run.log(300, combatInput.cast("7913", boss)).alerts).toMatchObject([
    { messageKey: "move.in-spread" },
  ]);
  expect(run.log(301, combatInput.cast("7913", { ...boss, id: "40000002" })).alerts).toEqual([]);
  expect(run.log(1500, combatInput.cast("7912", boss)).alerts).toMatchObject([
    { messageKey: "move.out" },
  ]);
});

it.each([true, false])(
  "keeps the personal Uplift count on a 22 row, first row present=%s",
  (first) => {
    const run = enter();
    const nonRecipient = first
      ? run.log(
          100,
          combatInput.action("7935", boss, { actionSequence: "8000D111", target: other }),
        ).alerts
      : [];
    expect(nonRecipient).toMatchObject(
      first ? [{ messageKey: "number", durationMs: 1700, values: { num: 1 } }] : [],
    );
    const personal = run.log(
      101,
      combatInput.action("7935", boss, {
        actionSequence: "8000D111",
        target: player,
        targetIndex: 1,
        targetCount: 2,
      }),
    ).alerts;
    expect(personal.at(-1)).toMatchObject({
      messageKey: "number",
      durationMs: 13300,
      values: { num: 1 },
    });
    const following = run.log(
      2800,
      combatInput.action("7935", boss, { actionSequence: "8000D112", target: other }),
    ).alerts;
    expect(following).toMatchObject([
      { messageKey: "number", durationMs: 1700, values: { num: 2 } },
    ]);
  },
);

it("keeps the Uplift number from the affected execution when its target rows interleave", () => {
  const run = enter();
  // The source's first two Uplifts resolve 2.1 seconds apart. Keep the original
  // packet time on the delayed first wave's personal target row.
  run.log(77200, waveTarget("7935", "A001", 77200, other, 0));
  expect(run.log(79300, waveTarget("7935", "A002", 79300, other, 0)).alerts).toMatchObject([
    { messageKey: "number", durationMs: 1700, values: { num: 2 } },
  ]);
  expect(run.log(79301, waveTarget("7935", "A001", 77200, player, 1)).alerts).toMatchObject([
    { messageKey: "number", durationMs: 13300, values: { num: 1 } },
  ]);
});

it("assigns the tower for the player's own Fire III wave even after the next wave", () => {
  const run = enter();
  run.log(185000, combatInput.cast("75ED", boss));
  run.log(186500, waveTarget("75F0", "A001", 186500, other, 0));
  run.log(189500, waveTarget("75F0", "A002", 189500, other, 0));
  expect(run.log(189501, waveTarget("75F0", "A001", 186500, player, 1)).alerts).toMatchObject([
    { messageKey: "number", durationMs: 7900, values: { num: 1 } },
  ]);
  expect(run.log(197000, combatInput.cast("7A88", boss)).alerts).toMatchObject([
    { messageKey: "soakTower", values: { num: 1 } },
  ]);
});

it("excludes Deformation hits from the first-wave tower partners with padded roster IDs", () => {
  const run = enter();
  const party = Array.from({ length: 8 }, (_, index) => {
    const number = index + 1;
    return {
      id: `001000000${number}`,
      name: `Player ${number}`,
      job: jobIds.WHM,
      level: 90,
      worldId: 0,
      inParty: true,
      contentId: 0,
      flags: 1,
      objectId: 0x10000000 + number,
      territoryType: 0x440,
      partyType: "Party",
    };
  });
  run.next({
    kind: "overlayEvent",
    elapsedMs: 1,
    payload: JSON.stringify({
      type: "PartyChanged",
      party,
      partyInfo: {
        allianceFlags: 0,
        memberCount: party.length,
        partyId: 0,
        partyId_2: 0,
        partyLeaderIndex: 0,
        currentPartyFlags: 0,
      },
    }),
  });
  run.log(100, combatInput.cast("79D9", boss));
  for (const number of [2, 3, 4, 5]) {
    run.log(
      200,
      combatInput.action("79DB", boss, {
        target: { id: `1000000${number}`, name: `Player ${number}` },
      }),
    );
  }
  expect(run.tick(700).alerts).toMatchObject([
    {
      messageKey: "tower.first-multiple",
      values: { player1: "Player 6", player2: "Player 7", player3: "Player 8" },
    },
  ]);
});

it("collects snake assignments before calling the partner and switches to Snake 2 after the call", () => {
  const run = enter();
  run.log(1000, combatInput.gain("BBD", boss, other));
  run.log(1001, combatInput.gain("D17", boss, player));
  run.log(1002, combatInput.gain("BBD", boss, player));
  run.log(1003, combatInput.gain("D17", boss, other));
  expect(run.tick(1299).alerts).toEqual([]);
  expect(run.tick(1300).alerts).toMatchObject([
    { messageKey: "snake.2-gaze", severity: "info", values: { player: other.name } },
  ]);
  run.log(5000, combatInput.gain("D18", boss, other));
  run.log(5001, combatInput.gain("D17", boss, player, "00", 23));
  run.log(5002, combatInput.gain("D17", boss, other, "00", 29));
  run.log(5003, combatInput.gain("D18", boss, player));
  expect(run.tick(5300).alerts).toMatchObject([
    { messageKey: "snake.early-gaze", severity: "alert", durationMs: 6000 },
    { messageKey: "snake.shriek", severity: "info", values: { player: other.name } },
  ]);
});

it("combines the first Alignment with Ashing Blaze, then reverses only the observed target", () => {
  const run = enter();
  run.log(100, combatInput.cast("79DF", boss));
  expect(run.log(1000, combatInput.gain("9F8", boss, other, "1E0")).alerts).toMatchObject([
    { messageKey: "alignment.bait-stack", severity: "alert" },
  ]);
  expect(run.log(2000, combatInput.action("79BF", boss)).alerts).toEqual([]);
  expect(run.log(2100, combatInput.cast("79D7", boss)).alerts).toMatchObject([
    { messageKey: "alignment.right-spread", severity: "alert" },
  ]);
  run.log(13000, combatInput.gain("D15", boss, other));
  expect(run.log(14000, combatInput.gain("9F8", boss, other, "1DC")).alerts).toMatchObject([
    { messageKey: "alignment.first-ice", severity: "alarm" },
  ]);
});

function channel(location: string) {
  return `257|2021-04-26T14:19:48.0400000-04:00|800375AB|00020001|${location}|00|0000|00000000000000000000000000000000`;
}

it("gates Arcane Channel to the final phase and uses the observed perfected partner", () => {
  const run = enter();
  run.log(100, channel("2E"));
  expect(run.tick(200).alerts).toEqual([]);
  run.log(1000, combatInput.cast("79DF", boss));
  run.log(2000, combatInput.cast("79AC", boss));
  run.log(2100, combatInput.gain("D02", boss, player, "00", 26));
  run.log(2101, combatInput.gain("D12", boss, player));
  expect(run.tick(2600).alerts).toMatchObject([
    { messageKey: "conceptSplice", values: { concept: "long-alpha", splice: "multi" } },
  ]);
  run.log(4000, combatInput.gain("D05", boss, player));
  run.log(4001, combatInput.gain("D06", boss, other));
  run.log(5000, channel("2E"));
  expect(run.tick(5100).alerts).toMatchObject([
    { messageKey: "colorTowerPlayer", values: { color: "green", player: other.name } },
  ]);
});

it.each([true, false])(
  "waits for fresh Suneater positions before naming the safe side, complete=%s",
  (complete) => {
    const run = enter();
    const first = { id: "40000010", name: "Suneater" };
    const second = { id: "40000011", name: "Suneater" };
    run.log(1000, combatInput.cast("7925", first));
    run.log(1001, combatInput.cast("7925", second));
    expect(run.tick(1500).alerts).toEqual([]);
    const request = run.request(run.tick(1501));
    expect(request).toMatchObject({ actorIds: [first.id, second.id], notBeforeMs: 1501 });
    const positions = [
      { actorId: first.id, x: 110, y: 90, sampledAtMs: 1501 },
      { actorId: second.id, x: 90, y: 90, sampledAtMs: 1501 },
    ];
    expect(
      run.reply(1502, request, {
        kind: "positions",
        positions: complete ? positions : positions.slice(0, 1),
      }).alerts,
    ).toMatchObject(complete ? [{ messageKey: "ventSafe", values: { dir: "S" } }] : []);
  },
);

const effect = definitions.find(({ type }) => type === "21");
if (effect === undefined || !("targetX" in effect.fields) || !("targetY" in effect.fields)) {
  throw new Error("Missing Ability schema");
}
const { targetX, targetY } = effect.fields;

function footfallsJump(id: string, x: number, y: number) {
  const fields = combatInput.action(id, boss).split("|");
  fields[targetX] = String(x);
  fields[targetY] = String(y);
  return fields.join("|");
}

it("preserves Footfalls reminder timing and gives the observed knockback direction without torch data", () => {
  const run = enter();
  run.log(1000, combatInput.cast("7917", boss));
  expect(run.log(2000, footfallsJump("793D", 100, 90)).alerts).toMatchObject([
    { messageKey: "footfalls.first", values: { dir: "S", concept: "healerGroups" } },
  ]);
  run.log(3000, footfallsJump("793C", 100, 110));
  run.log(5000, combatInput.cast("793E", boss, undefined, { castTimeSeconds: 3.9 }));
  expect(run.tick(8899).alerts).toEqual([]);
  expect(run.tick(8900).alerts).toMatchObject([
    { messageKey: "footfalls.wait", durationMs: 4000, values: { dir: "S" } },
  ]);
  run.log(15000, combatInput.cast("793E", boss, undefined, { castTimeSeconds: 3.9 }));
  expect(run.tick(18900).alerts).toMatchObject([
    {
      messageKey: "footfalls.knockback",
      severity: "alert",
      durationMs: 4000,
      values: { dir: "S" },
    },
  ]);
});
