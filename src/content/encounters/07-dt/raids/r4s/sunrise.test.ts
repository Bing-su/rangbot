import { combatInput } from "$project/tests/helpers/combat-input";
import {
  r4sBoss,
  r4sInputs,
  r4sSunriseEvents,
  r4sSunrisePositions,
  r4sSunriseSecond,
} from "$project/tests/helpers/r4s";
import { registry } from "$src/content/registry";
import { replay } from "$src/engine/replay";
import { session } from "$src/engine/session/session";
import { expect, it, vi } from "vite-plus/test";

import { sunriseTowerAxis } from "./sunrise";
vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r4s");
if (registration === undefined) {
  throw new Error("Missing R4S");
}
const encounter = registration.encounter;
const run = (
  events: readonly (readonly [number, string | null])[],
  strategy = "none",
  uptime = false,
) =>
  replay.run(encounter, r4sInputs(events), {
    logLanguage: "unknown",
    options: { "dt-raid-r4s.sunrise": strategy, "dt-raid-r4s.sunriseUptime": String(uptime) },
  });

it.each([
  [100, 145, 0, "NS"],
  [100, 185, Math.PI, "NS"],
  [120, 165, Math.PI / 2, "EW"],
  [80, 165, -Math.PI / 2, "EW"],
  [100, 145, Math.PI / 4, "EW"],
  [120, 165, -Math.PI / 4, "NS"],
] as const)("derives tower axis from (%s,%s) heading %s", (x, y, heading, expected) => {
  expect(sunriseTowerAxis({ x, y, heading })).toBe(expected);
});
it("does not invent an axis from missing heading or a central clone", () => {
  expect(sunriseTowerAxis({ x: 100, y: 145 })).toBeUndefined();
  expect(sunriseTowerAxis({ x: 100, y: 165, heading: 0 })).toBeUndefined();
});
function expectedCannon(
  color: "blue" | "yellow",
  baitAxis: string,
  strategy: string,
  uptime: boolean,
  job: number,
) {
  if (strategy === "none") {
    return [
      {
        messageKey: "sunriseCannons",
        values: {
          color,
          first: color === "blue" ? "NE" : "SE",
          second: color === "blue" ? "SW" : "NW",
          bait: baitAxis,
        },
      },
    ];
  } else {
    const choices = color === "blue" ? ["NE", "SW"] : ["SE", "NW"];
    const selected = job === 23 ? choices[0] : choices[1];
    let bait = selected === "NE" || selected === "NW" ? "N" : "S";
    if (baitAxis === "EW") {
      bait = selected === "NE" || selected === "SE" ? "E" : "W";
    }
    return [
      {
        messageKey: "sunriseCannon",
        values: { color, first: selected, bait, mode: uptime ? "Uptime" : "Normal" },
      },
    ];
  }
}
for (const effect of ["FA0", "FA1"]) {
  for (const seconds of [23, 38]) {
    for (const strategy of ["none", "snakePrio"]) {
      for (const uptime of [false, true]) {
        it.each([19, 24, 23])(
          `resolves both ${effect}/${seconds}/${strategy}/${uptime} rounds for job %s`,
          (job) => {
            const result = run(
              [...r4sSunriseEvents(effect, seconds, job), ...r4sSunriseSecond()],
              strategy,
              uptime,
            );
            const first = result.frames.find((frame) => frame.elapsedMs === 603);
            const tower = seconds > 30 ? first : result.current;
            const cannon = seconds > 30 ? result.current : first;
            const axis = seconds > 30 ? "NS" : "EW";
            let direction: string = axis;
            if (strategy === "snakePrio") {
              direction = job === 23 ? "N" : "S";
              if (axis === "EW") {
                direction = job === 23 ? "E" : "W";
              }
            }
            expect(tower?.alerts).toMatchObject([
              { messageKey: "sunriseTower", values: { direction } },
            ]);
            const color = effect === "FA0" ? "blue" : "yellow";
            const cannonAxis = seconds > 30 ? "EW" : "NS";
            const opposite = cannonAxis === "NS" ? "EW" : "NS";
            const baitAxis = uptime ? cannonAxis : opposite;
            expect(cannon?.alerts).toMatchObject(
              expectedCannon(color, baitAxis, strategy, uptime, job),
            );
          },
        );
      }
    }
  }
}
function pending() {
  return run(r4sSunriseEvents("FA0", 23, 23, false)).current;
}
function reply(frame: ReturnType<typeof pending>, positions = r4sSunrisePositions) {
  const request = frame.positionRequests[0];
  if (request === undefined) {
    throw new Error("Missing sunrise position query");
  }
  return {
    kind: "positionQueryResult",
    sequence: 100,
    elapsedMs: 700,
    requestId: request.requestId,
    result: { kind: "positions", positions },
  };
}
it("queries missing clone heading and cannon positions together without extending expiry", () => {
  const frame = pending();
  expect(frame.positionRequests).toMatchObject([
    { actorIds: ["40000010", "40000011", "40000012", "40000013", "40000020"] },
  ]);
  expect(session.step(frame, reply(frame)).alerts).toMatchObject([
    {
      messageKey: "sunriseCannons",
      durationMs: 4900,
      values: { bait: "EW", first: "NE", second: "SW" },
    },
  ]);
});
it("keeps known cannon colors when position lookup times out", () => {
  expect(session.step(pending(), combatInput.tick(100, 1604)).alerts).toMatchObject([
    {
      messageKey: "sunriseCannon",
      values: { color: "blue", first: "unknown", second: "unknown", bait: "unknown" },
    },
  ]);
});
it.each(["phase", "wipe", "sourceLost"] as const)("ignores a sunrise query after %s", (reason) => {
  const frame = pending();
  const input =
    reason === "sourceLost"
      ? { kind: "sourceLost", sequence: 50, elapsedMs: 650 }
      : combatInput.log(
          50,
          650,
          reason === "phase"
            ? combatInput.cast("9AB9", r4sBoss)
            : "Director 21:80034E6C:4000000F:4D0:00:00:00",
        );
  expect(session.step(session.step(frame, input), reply(frame)).alerts).toEqual([]);
});
it("does not choose a support cannon when the player's job is unavailable", () => {
  expect(run(r4sSunriseEvents("FA0", 23, 0), "snakePrio").current.alerts).toMatchObject([
    { messageKey: "sunriseCannons", values: { first: "NE", second: "SW", bait: "EW" } },
  ]);
});
it("does not reuse the first tower axis without the watched clone's move", () => {
  expect(
    run([...r4sSunriseEvents("FA0", 23), ...r4sSunriseSecond().slice(1)]).current.alerts,
  ).toMatchObject([{ messageKey: "sunriseTower", values: { direction: "unknown" } }]);
});

it("advances past an incomplete first cannon wave without treating the second as first", () => {
  const first = r4sSunriseEvents("FA0", 23).filter(([atMs]) => atMs !== 403);
  const result = run([...first, ...r4sSunriseSecond()]);
  expect(result.frames.find((frame) => frame.elapsedMs === 603)?.alerts).toEqual([]);
  expect(result.current.alerts).toMatchObject([
    { messageKey: "sunriseTower", values: { direction: "EW" } },
  ]);
});
it("deduplicates cannon statuses and ignores late repeats from a resolved wave", () => {
  const first = r4sSunriseEvents();
  const cannon = first.find(([atMs]) => atMs === 400)?.[1];
  if (typeof cannon !== "string") {
    throw new Error("Missing cannon status");
  }
  first.splice(first.length - 1, 0, [404, cannon]);
  const result = run([...first, [700, cannon], ...r4sSunriseSecond()]);
  expect(result.current.alerts).toMatchObject([
    { messageKey: "sunriseTower", values: { direction: "EW" } },
  ]);
});
it("retains known cannon locations when the queried clone heading is absent", () => {
  const frame = pending();
  const input = reply(frame);
  const positions = input.result.positions.map(({ heading: _heading, ...point }) => point);
  expect(
    session.step(frame, { ...input, result: { kind: "positions", positions } }).alerts,
  ).toMatchObject([
    { messageKey: "sunriseCannons", values: { first: "NE", second: "SW", bait: "unknown" } },
  ]);
});
it("rejects a recycled cannon's pending coordinates", () => {
  const frame = pending();
  const removed = session.step(frame, combatInput.log(50, 650, "261 105:Remove:40000010"));
  const replaced = session.step(removed, combatInput.log(51, 660, "261 105:Add:40000010"));
  expect(session.step(replaced, reply(frame)).alerts).toMatchObject([
    { messageKey: "sunriseCannon", values: { first: "unknown", bait: "EW" } },
  ]);
});
it.each([
  [30, "Short"],
  [30.01, "Long"],
] as const)("uses the source duration boundary at %s seconds", (seconds, duration) => {
  expect(
    run(r4sSunriseEvents("FA0", seconds).filter(([atMs]) => atMs <= 200)).current.alerts,
  ).toMatchObject([{ messageKey: `sunriseDebuffyellow${duration}` }]);
});
it("rounds the second jumping clone's off-cardinal landing as the source does", () => {
  const point = { x: 120, y: 150, heading: 0 };
  expect(sunriseTowerAxis(point)).toBeUndefined();
  expect(sunriseTowerAxis(point, true)).toBe("EW");
});
