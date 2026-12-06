import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "The Endsinger" };
const you = { id: "10000001", name: "Player" };

function enter() {
  const run = encounterDriver(
    encounter(loadEncounterAssets("./encounters/06-ew/trials/endsinger-ex")),
    "endsinger-ex",
  );
  run.next({ kind: "zoneSnapshot", zoneId: "3E6", elapsedMs: 0 });
  run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
  return run;
}

it("preserves the cast ordinal tower and group pairings", () => {
  const run = enter();
  expect(run.log(1000, combatInput.cast("7022", boss)).alerts).toMatchObject([
    { messageKey: "sidesTower", durationMs: 5000 },
  ]);
  expect(run.log(10000, combatInput.cast("7020", boss)).alerts).toMatchObject([
    { messageKey: "middle" },
  ]);
  expect(run.log(20000, combatInput.cast("7022", boss)).alerts).toMatchObject([
    { messageKey: "sidesGroups" },
  ]);
  expect(run.log(20500, combatInput.cast("702F", boss)).alerts).toEqual([]);
});

it("replays the observed personal Echoes by rewind count", () => {
  const run = enter();
  run.log(1000, combatInput.gain("BB0", boss, you));
  run.log(10000, combatInput.gain("BAF", boss, you));
  expect(run.log(20000, combatInput.gain("95D", boss, you, "17D")).alerts).toMatchObject([
    { messageKey: "flare" },
  ]);
  expect(run.log(21000, combatInput.gain("95D", boss, you, "17E")).alerts).toMatchObject([
    { messageKey: "global.stackOnYou" },
  ]);
  expect(run.log(22000, combatInput.gain("95D", boss, you, "17C")).alerts).toEqual([]);
});

it("keeps the six-head rotation when an earlier five-head target row arrives late", () => {
  const run = enter();
  run.log(1000, combatInput.action("7007", boss, { actionSequence: "A1" }));
  run.log(51000, combatInput.action("72B1", boss, { actionSequence: "A2" }));
  const trailing = combatInput.action("7007", boss, {
    actionSequence: "0000a1",
    targetIndex: 1,
    targetCount: 2,
  });
  expect(run.log(53000, trailing).sharedState).toMatchObject({
    headPhase: { count: 6, endsAt: 101000 },
  });
});

it.each([
  { id: "6FFA", messageKey: "aoeLean", dir: "SW" },
  { id: "6FFB", messageKey: "knockbackLean", dir: "NE" },
])("leans east against a southwest-facing Diairesis for star $id", ({ id, messageKey, dir }) => {
  const run = enter();
  const head = { id: "40000002", name: "Diairesis" };
  const star = { id: "40000003", name: "Star" };
  run.log(1000, combatInput.gain("891", boss, head, "187"));
  const cast = `StartsCasting 14:${star.id}:${star.name}:${id}:Action:E0000000::1.50:114:86:0:0`;
  const request = run.request(run.log(7000, cast));
  expect(request).toMatchObject({ actorIds: [head.id] });
  const positions = [
    { actorId: head.id, x: 100, y: 100, heading: -Math.PI / 4, sampledAtMs: 7000 },
  ];
  expect(run.reply(7001, request, { kind: "positions", positions }).alerts).toMatchObject([
    { messageKey, values: { dir, lean: "E" }, durationMs: 6000 },
  ]);
});
