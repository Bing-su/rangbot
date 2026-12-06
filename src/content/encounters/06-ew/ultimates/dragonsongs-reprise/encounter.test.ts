import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { definitions } from "$src/resources/protocol/log-lines";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";

vi.setConfig({ testTimeout: 5000 });

const registration = encounter(
  loadEncounterAssets("./encounters/06-ew/ultimates/dragonsongs-reprise"),
);
const thordan = { id: "40000010", name: "King Thordan" };
const nidhogg = { id: "40000020", name: "Nidhogg" };
const hraesvelgr = { id: "40000030", name: "Hraesvelgr" };
const dragonKing = { id: "40000040", name: "Dragon-king Thordan" };
const player = { id: "10000001", name: "Player One" };
const other = { id: "10000002", name: "Party Two" };

function enter() {
  const run = encounterDriver(registration, "dsr");
  run.next({ kind: "zoneSnapshot", zoneId: "3C8", elapsedMs: 0 });
  run.log(
    0,
    `02|2021-04-26T14:19:48.0400000-04:00|${player.id}|${player.name}|00000000000000000000000000000000`,
  );
  return run;
}

function marker(id: string, target = player) {
  return `27|2021-04-26T14:17:31.6980000-04:00|${target.id}|${target.name}|0000|0000|${id}|0000|0000|0000|4fb326d8899ffbd4cbfeb29bbc3080f8`;
}

function diveJump(id: string, x: number) {
  const ability = definitions.find(({ type }) => type === "21");
  if (ability === undefined || !("targetX" in ability.fields)) {
    throw new Error("Expected the target position field in Ability");
  }
  const target = id === player.id ? player : { id, name: `Player ${id}` };
  const fields = combatInput.action("670E", nidhogg, { target }).split("|");
  fields[ability.fields.targetX] = String(x);
  return fields.join("|");
}

it("uses the move-away warning at each opening mechanic's original severity", () => {
  const run = enter();
  const charibert = { id: "40000011", name: "Ser Charibert" };
  expect(
    run.log(100, combatInput.action("6319", charibert, { target: player })).alerts,
  ).toContainEqual(expect.objectContaining({ messageKey: "global.moveAway", severity: "alert" }));

  run.log(1000, combatInput.gain("A65", charibert, player, "00", 3));
  expect(run.tick(4000).alerts).toMatchObject([
    { messageKey: "global.moveAway", severity: "info" },
  ]);

  run.log(7000, combatInput.cast("63C8", thordan));
  expect(run.tick(8500).alerts).toMatchObject([
    { messageKey: "global.moveAway", severity: "info" },
  ]);
});

it("preserves the per-instance head marker offset across Phases 1 through 3", () => {
  const run = enter();
  expect(run.log(100, marker("00FA")).alerts).toMatchObject([{ messageKey: "slash.slashOnYou" }]);
  run.log(1000, combatInput.cast("63C8", thordan));
  expect(run.log(1100, marker("015A")).alerts).toMatchObject([{ messageKey: "leap.leapOnYou" }]);
  run.log(2000, combatInput.cast("6708", nidhogg));
  expect(run.log(3000, marker("0150")).alerts).toMatchObject([
    { messageKey: "diveNumber.stackNorthNum", values: { num: 2 } },
  ]);
  run.log(3500, combatInput.gain("AC3", nidhogg, player, "00", 19));
  expect(run.tick(3999).alerts.map(({ messageKey }) => messageKey)).not.toContain(
    "diveDir.circleAllCircles",
  );
  expect(run.tick(4000).alerts).toMatchObject([
    { messageKey: "diveDir.circleAllCircles", values: { num: 2 } },
  ]);
});

it.each([
  { id: "6319", counter: "brightwing", expected: 3 },
  { id: "6714", counter: "eyeOfTyrant", expected: 2 },
  { id: "670E", counter: "diveWave", expected: 2 },
  { id: "68C4", counter: "eyeDive", expected: 3 },
])("ignores a previously counted $id batch after a newer wave", ({ id, counter, expected }) => {
  const run = enter();
  const caster = id === "6319" ? { id: "40000011", name: "Ser Charibert" } : nidhogg;
  if (id !== "6319") {
    run.log(100, combatInput.cast("6708", nidhogg));
  }
  run.log(1000, combatInput.action(id, caster, { actionSequence: "A1" }));
  run.tick(1200);
  run.log(3000, combatInput.action(id, caster, { actionSequence: "A2" }));
  expect(run.tick(3200).sharedState).toMatchObject({ [counter]: expected });

  const trailing = combatInput.action(id, caster, {
    actionSequence: "0000a1",
    target: other,
    targetIndex: 1,
    targetCount: 2,
  });
  run.log(5000, trailing);
  expect(run.tick(5200).sharedState).toMatchObject({ [counter]: expected });
});

it("ignores an earlier Nidhogg target row after entering the rescue phase", () => {
  const run = enter();
  const grinnaux = { id: "40000012", name: "Ser Grinnaux" };
  run.log(1000, combatInput.action("6708", nidhogg, { actionSequence: "A1" }));
  expect(run.log(3000, combatInput.action("62E1", grinnaux)).sharedState).toMatchObject({
    phase: "rescue",
  });

  const trailing = combatInput.action("6708", nidhogg, {
    actionSequence: "0000a1",
    target: other,
    targetIndex: 1,
    targetCount: 2,
  });
  expect(run.log(5000, trailing).sharedState).toMatchObject({ phase: "rescue" });
});

it("keeps the latest wheel direction after a delayed target row from the previous wheel", () => {
  const run = enter();
  run.log(100, combatInput.cast("6708", nidhogg));
  expect(
    run.log(1000, combatInput.action("6715", nidhogg, { actionSequence: "A1" })).alerts,
  ).toMatchObject([{ messageKey: "global.getIn" }]);
  expect(
    run.log(9000, combatInput.action("6716", nidhogg, { actionSequence: "A2" })).alerts,
  ).toMatchObject([{ messageKey: "global.getOut" }]);

  const trailing = combatInput.action("6715", nidhogg, {
    actionSequence: "0000a1",
    target: other,
    targetIndex: 1,
    targetCount: 2,
  });
  const frame = run.log(16000, trailing);
  expect(frame.alerts).toEqual([]);
  expect(frame.sharedState).toMatchObject({ inOut: "out" });
});

it("combines the personal wheel followup even when the first Eye hit row comes later", () => {
  const run = enter();
  run.log(200, marker("00EA", other));
  run.log(1000, combatInput.cast("6708", nidhogg));
  run.log(2000, marker("0140"));
  run.log(3000, combatInput.gain("AC4", nidhogg, player, "00", 19));
  run.tick(3500);
  expect(run.log(5000, combatInput.cast("6712", nidhogg)).alerts).toMatchObject([
    { messageKey: "gnashLash.stackInOut", values: { inout: "out" } },
  ]);
  const wheel = combatInput.action("6715", nidhogg, {
    actionSequence: "80000041",
    target: other,
    targetIndex: 1,
    targetCount: 2,
  });
  expect(run.log(7000, wheel).alerts).toMatchObject([
    { messageKey: "gnashLashFollow.upArrowDive2", severity: "alert", values: { inout: "in" } },
  ]);
  run.log(
    7001,
    combatInput.action("6714", nidhogg, {
      actionSequence: "80000042",
      target: other,
      targetIndex: 1,
      targetCount: 2,
    }),
  );
  expect(run.log(7002, wheel).alerts).toEqual([]);
});

it.each([false, true])(
  "gives number three no tower call after the second Eye (jump missing: %s)",
  (missingJump) => {
    const run = enter();
    run.log(200, marker("00EA", other));
    run.log(100000, combatInput.cast("6708", nidhogg));
    run.log(119000, marker("0141"));
    run.log(120000, combatInput.gain("AC3", nidhogg, player, "00", 28));
    run.log(126000, combatInput.cast("6712", nidhogg));
    run.log(130400, diveJump("10000002", 95));
    run.log(130410, diveJump("10000003", 100));
    run.log(130420, diveJump("10000004", 105));
    run.log(130500, combatInput.action("6714", nidhogg));
    run.log(140300, diveJump("10000005", 95));
    run.log(140310, diveJump("10000006", 105));
    run.log(147000, combatInput.cast("6713", nidhogg));
    run.log(151300, diveJump("10000007", 95));
    run.log(151310, diveJump(player.id, 100));
    if (!missingJump) {
      run.log(151320, diveJump("10000008", 105));
    }
    run.log(151700, combatInput.action("6716", nidhogg));
    expect(run.log(152000, combatInput.action("6714", nidhogg)).alerts).toEqual([]);
  },
);

it("uses the second wheel cycle to identify the second Eye when the first hit is missing", () => {
  const run = enter();
  run.log(200, marker("00EA", other));
  run.log(100000, combatInput.cast("6708", nidhogg));
  run.log(119000, marker("0141"));
  run.log(120000, combatInput.gain("AC3", nidhogg, player, "00", 28));
  run.log(126000, combatInput.cast("6712", nidhogg));
  run.log(130200, combatInput.action("6715", nidhogg));
  // The wheel at 130.2 seconds and both observations of the next wheel still arrive.
  expect(run.log(147000, combatInput.cast("6713", nidhogg)).alerts).toMatchObject([
    { messageKey: "gnashLash.circlesDive3", dueMs: 147000 },
  ]);
  expect(run.log(151700, combatInput.action("6716", nidhogg)).alerts).toMatchObject([
    { messageKey: "global.getOut", dueMs: 151700 },
  ]);
  expect(run.log(152000, combatInput.action("6714", nidhogg)).alerts).toEqual([]);
});

it("uses the shared move-away warning for Geirskogul after baiting", () => {
  const run = enter();
  run.log(100000, combatInput.cast("6708", nidhogg));
  run.log(137000, combatInput.action("6711", nidhogg, { target: player }));
  expect(run.log(141400, combatInput.cast("670A", nidhogg)).alerts).toMatchObject([
    { messageKey: "global.moveAway", severity: "info", dueMs: 141400 },
  ]);
});

it("keeps the stack and dodge call for a second-wave Geirskogul baiter", () => {
  const run = enter();
  run.log(200, marker("00EA", other));
  run.log(100000, combatInput.cast("6708", nidhogg));
  run.log(119000, marker("0140"));
  run.log(126000, combatInput.cast("6712", nidhogg));
  run.log(130400, diveJump("10000002", 95));
  run.log(130410, diveJump("10000003", 100));
  run.log(130420, diveJump("10000004", 105));
  run.log(130500, combatInput.action("6714", nidhogg));
  run.log(140300, diveJump(player.id, 95));
  run.log(140310, diveJump("10000006", 105));
  run.log(146900, combatInput.action("6711", nidhogg, { target: player }));
  run.log(147000, combatInput.cast("6713", nidhogg));
  run.log(151700, combatInput.action("6716", nidhogg));
  expect(run.log(152100, combatInput.cast("670A", nidhogg)).alerts).toMatchObject([
    { messageKey: "geirskogul.stackInOut", severity: "info", values: { inout: "out" } },
  ]);
});

it("only combines Hallowed Wings with the first observed Nidhogg's position", () => {
  const run = enter();
  run.log(1000, combatInput.action("6667", thordan));
  run.log(
    1100,
    `03|2021-06-16T20:46:38.5450000-07:00|${nidhogg.id}|${nidhogg.name}|00|46|0000|28||3458|12612|30460|30460|10000|10000|0|0|89|134|0|-3.141593|c0e6f1c201e7285884fb6bf107c533ee`,
  );
  const request = run.request(run.log(2000, combatInput.cast("6D23", hraesvelgr)));
  expect(request).toMatchObject({ actorIds: [nidhogg.id] });
  expect(
    run.reply(2001, request, {
      kind: "positions",
      positions: [{ actorId: nidhogg.id, x: 89, y: 134, sampledAtMs: 2000 }],
    }).alerts,
  ).toMatchObject([
    {
      messageKey: "wings.wingsDiveHead",
      values: { wings: "left", head: "partyFar", dive: "forward" },
    },
  ]);
  expect(run.log(11000, combatInput.cast("6D27", hraesvelgr)).alerts).toMatchObject([
    { messageKey: "wings.wingsHead", values: { wings: "right", head: "partyNear" } },
  ]);
});

it("keeps Mortal Vow on the corrected timeline and reads each current holder", () => {
  const run = enter();
  run.log(100, "260 104:0:0:1:1");
  run.log(200, "260 104:1:1:1:1");
  run.log(1000, combatInput.action("6667", thordan));
  expect(run.tick(40300).alerts).toMatchObject([
    { messageKey: "mortalVow", values: { variant: "vowSoon" }, durationMs: 3700 },
  ]);
  run.log(44000, combatInput.action("6D30", nidhogg));
  run.log(44100, combatInput.gain("B50", nidhogg, other));
  run.log(69400, combatInput.action("6D23", hraesvelgr));
  expect(run.tick(74300).alerts).toEqual([]);
  expect(run.tick(75299).alerts).toEqual([]);
  expect(run.tick(75300).alerts).toMatchObject([
    {
      messageKey: "mortalVow",
      values: { variant: "vowOn", player: other.name },
      durationMs: 3700,
    },
  ]);
  run.log(79000, combatInput.action("6D31", nidhogg));
  run.log(79100, combatInput.gain("B50", nidhogg, player));
  expect(run.tick(109400).alerts).toMatchObject([
    { messageKey: "mortalVow", values: { variant: "vowOnYou" }, durationMs: 3700 },
  ]);
  expect(run.failures).toEqual([]);
});

function gigaCast(id: string, x: number, y: number, heading: number) {
  const original = combatInput.cast(id, dragonKing).split(":");
  const fields = original.slice(0, -4);
  return [...fields, x, y, 0, heading].join(":");
}

it("solves both Gigaflare rotations and consumes the positions between casts", () => {
  const run = enter();
  run.log(100, combatInput.action("71E4", nidhogg));
  run.log(1000, gigaCast("6D99", 100, 100, Math.PI));
  run.log(1100, gigaCast("6D9A", 100, 90, 0));
  expect(run.log(1200, gigaCast("6DD2", 110, 100, 0)).alerts).toMatchObject([
    { messageKey: "gigaflare.directions", values: { start: "front", rotation: "clockwise" } },
  ]);
  run.log(13000, gigaCast("6D99", 100, 100, -Math.PI));
  expect(run.log(13200, gigaCast("6DD2", 90, 100, 0)).alerts).toEqual([]);
  expect(run.log(13201, gigaCast("6D9A", 100, 90, 0)).alerts).toMatchObject([
    { messageKey: "gigaflare.directions", values: { start: "front", rotation: "counterclock" } },
  ]);
});
