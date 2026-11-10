import { combatInput } from "$project/tests/helpers/combat-input";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { replay } from "$src/engine/replay";
import { session } from "$src/engine/session/session";
import { expect, it, vi } from "vite-plus/test";

import {
  actOneSafeSpots,
  curtainSafeSpot,
  initialDoorboss,
  observeBlob,
  observeOrb,
} from "./doorboss-model";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find((entry) => entry.id === "dt-raid-r12s");
if (registration === undefined) {
  throw new Error("Missing R12S registration");
}
const boss = { id: "40000001", name: "Lindwurm" };
const player = { id: "10000001", name: "Player" };
const blob = (x: string, y: string, extras = "") =>
  `261 105:Add:40000010:BNpcID:1EBF29:PosX:${x}:PosY:${y}${extras}`;
const cast = (ability: string) => combatInput.cast(ability, boss);
const log = combatInput.log;

it("collects stage-specific blob geometry and refuses missing or duplicate coordinates", () => {
  const first = observeBlob(initialDoorboss(), { x: 113, y: 88.5 });
  const curtainPattern = observeBlob(first, { x: 110, y: 87 });
  const stack = observeBlob(curtainPattern, { x: 111, y: 96.5 });
  expect(stack).toMatchObject({ act1Corner: "NW", curtainCorner: "NW", stackCorner: "NE" });
  expect(observeBlob(initialDoorboss(), { x: 113, y: 87.9 }).act1Corner).toBeNull();
  const { current } = replay.run(registration.encounter, [
    combatInput.zone(1, 0, "52F"),
    log(2, 0, blob("", "88.5")),
    log(3, 1, blob("113", "88.5", ":PosX:88")),
  ]);
  expect(current.sharedState).toMatchObject({ doorboss: { act1Corner: null } });
  expect(current.alerts).toEqual([]);
});

it("uses distinct orb actors rather than duplicate lines to infer the purple side", () => {
  let state = initialDoorboss();
  for (const id of ["one", "one", "two", "three"]) {
    state = observeOrb(state, id, "green", 90);
  }
  expect(state.purpleSide).toBeNull();
  state = observeOrb(state, "four", "green", 90);
  expect(state.purpleSide).toBe("right");
  expect(observeOrb(state, "purple", "purple", 90).conflictingOrbs).toBe(true);
});

it("assigns opposite Act 1 safe positions to tanks and party without assuming an unobserved side", () => {
  const state = { ...initialDoorboss(), act1Corner: "NW" as const };
  expect(actOneSafeSpots(state, true)).toEqual(["NW", "E"]);
  expect(actOneSafeSpots({ ...state, reach: "E" }, true)).toEqual(["NW"]);
  expect(actOneSafeSpots({ ...state, reach: "E" }, false)).toEqual(["E"]);
  expect(actOneSafeSpots({ ...state, reach: "W" }, true)).toEqual(["E"]);
  expect(actOneSafeSpots({ ...state, reach: "W" }, false)).toEqual(["NW"]);
});

it.each(["NE", "NW"] as const)("solves every Curtain Call quadrant for %s", (corner) => {
  expect(curtainSafeSpot(corner, { x: 90, y: 100 })).toBe(corner);
  expect(curtainSafeSpot(corner, { x: 110, y: 90 })).toBe(corner);
  expect(curtainSafeSpot(corner, { x: 90, y: 110 })).toBe(corner === "NE" ? "SW" : "NW");
  expect(curtainSafeSpot(corner, { x: 100, y: 110 })).toBe(corner === "NE" ? "NE" : "SE");
  expect(curtainSafeSpot(null, { x: 90, y: 110 })).toBeUndefined();
});

const curtain = (strategy: "none" | "ns") => {
  return replay.run(
    registration.encounter,
    [
      combatInput.zone(1, 0, "52F"),
      log(2, 0, `ChangePrimaryPlayer 02:${player.id}:${player.name}`),
      log(3, 1, blob("113", "88.5")),
      log(4, 2, blob("110", "87")),
      log(5, 100, cast("BEC0")),
      log(6, 200, combatInput.gain("1291", boss, player)),
      log(
        7,
        300,
        `StatusRemove 1E:1291:Chains:0.00:${boss.id}:${boss.name}:${player.id}:${player.name}:00:50000:50000`,
      ),
    ],
    { logLanguage: "unknown", options: { "dt-raid-r12s.curtainCallStrat": strategy } },
  ).current;
};

it("keeps basic Curtain Call guidance independent of host position support", () => {
  const current = curtain("none");
  expect(current.positionRequests).toEqual([]);
  expect(current.alerts).toMatchObject([
    { messageKey: "curtainSafeTwo", values: { first: "NW", second: "SE" } },
  ]);
  expect(current.contentFailures).toEqual([]);
});

it.each(["positions", "unavailable", "timeout", "stale"] as const)(
  "handles a self-position query outcome %s without guessing a location",
  (kind) => {
    let current = curtain("ns");
    const request = current.positionRequests[0];
    if (request === undefined) {
      throw new Error("Missing self-position query");
    }
    if (kind === "timeout") {
      current = session.step(current, combatInput.tick(8, 1300));
    } else {
      current = session.step(current, {
        kind: "positionQueryResult",
        sequence: 8,
        elapsedMs: 400,
        requestId: request.requestId,
        result:
          kind === "unavailable"
            ? { kind }
            : {
                kind: "positions",
                positions: [
                  { actorId: player.id, sampledAtMs: kind === "stale" ? 0 : 400, x: 110, y: 110 },
                ],
              },
      });
    }
    expect(current.alerts).toMatchObject([
      { messageKey: kind === "positions" ? "global.dirSE" : "avoidBlobs" },
    ]);
    expect(current.contentFailures).toEqual([]);
  },
);

it.each(["40C", "40D", "40E", "40F"])(
  "combines personal %s cleave evidence with the delayed spread call",
  async (count) => {
    const { current } = replay.run(registration.encounter, [
      combatInput.zone(1, 0, "52F"),
      log(2, 0, `ChangePrimaryPlayer 02:${player.id}:${player.name}`),
      log(3, 1, combatInput.gain("1299", boss, player)),
      log(4, 100, combatInput.gain("DE6", boss, player, count)),
      combatInput.tick(5, 201),
    ]);
    expect(current.alerts).toMatchObject([
      { messageKey: "grotesquerieSpreadCleave", durationMs: 17000 },
    ]);
    const i18n = await content.createI18n("ko", registration.catalogs);
    expect(
      content.translate(i18n, "grotesquerieSpreadCleave", { values: current.alerts[0]?.values }),
    ).toMatchObject({ kind: "translated" });
    expect(current.contentFailures).toEqual([]);
  },
);
