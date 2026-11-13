import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r8n");
if (registration === undefined) {
  throw new Error("Missing r8n");
}
const entry = registration;
const player = { id: "10FF0001", name: "Player" };
function driver(job = 24) {
  const run = encounterDriver(entry, "r8n");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4EE" });
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

const boss = { id: "40000001", name: "Howling Blade" };

it("rejects a landing reply that violates its required heading contract", () => {
  const run = driver();
  run.log(100, combatInput.cast("A96D", boss));
  const request = run.request(run.tick(2800));
  run.reply(2850, request, {
    kind: "positions",
    positions: [{ actorId: boss.id, sampledAtMs: 2840, x: 100, y: 85 }],
  });
  expect(run.current.alerts).toEqual([]);
  expect(run.current.ruleTrace).toMatchObject([
    { stage: "query", reason: "unavailable" },
    { stage: "resolve", reason: "position.unobserved" },
  ]);
  expect(run.current.logRuleTasks).toEqual([]);
});

it("requests landing heading at cast end plus 1.2 seconds and uses the reply", () => {
  const run = driver();
  run.log(50, "271 10F:40000001:0:00:00:100:100:0");
  expect(run.log(100, combatInput.cast("A96D", boss)).alerts).toMatchObject([
    { messageKey: "inLater", dueMs: 100 },
  ]);
  expect(run.tick(2799).positionRequests).toEqual([]);
  const [request] = run.tick(2800).positionRequests;
  if (request === undefined) {
    throw new Error("Missing landing query");
  }
  expect(request).toMatchObject({ actorIds: [boss.id], required: ["heading"], notBeforeMs: 1600 });
  const resolved = run.next({
    kind: "positionQueryResult",
    elapsedMs: 2850,
    requestId: request.requestId,
    result: {
      kind: "positions",
      positions: [{ actorId: boss.id, sampledAtMs: 2840, x: 100, y: 85, heading: 0 }],
    },
  });
  expect(resolved.alerts).toMatchObject([{ messageKey: "inDirection", values: { dir: "N" } }]);
});

it("combines four clone positions in receipt order and resets the next Moonlight", () => {
  const run = driver();
  run.log(100, combatInput.cast("A97B", boss));
  const setup = [
    ["40000010", "A97E", 100, 85],
    ["40000011", "A97F", 115, 100],
    ["40000012", "A97E", 115, 100],
    ["40000013", "A97F", 100, 115],
  ] as const;
  for (const [index, [id, , x, y]] of setup.entries()) {
    run.log(200 + index, `271 10F:${id}:0:00:00:${x}:${y}:0`);
  }
  for (const [index, [id, ability]] of setup.entries()) {
    run.log(300 + index, combatInput.action(ability, { id, name: "Moonlit Shadow" }));
  }
  expect(run.tick(401).alerts).toMatchObject([{ messageKey: "quadrant", values: { dir: "NE" } }]);
  expect(run.tick(403).alerts).toMatchObject([
    { messageKey: "quadrants", values: { first: "NE", second: "SE" } },
  ]);
  run.log(500, combatInput.cast("A375", boss));
  expect(run.session.sharedState).toMatchObject({ received: 0, cleaves: {}, dash: 0 });
});
