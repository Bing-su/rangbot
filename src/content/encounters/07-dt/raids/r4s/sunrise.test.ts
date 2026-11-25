import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import {
  r4sBoss,
  r4sInputs,
  r4sSunriseEvents,
  r4sSunrisePositions,
  r4sSunriseSecond,
} from "$project/tests/helpers/r4s";
import { registry } from "$src/content/registry";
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
  runEncounter(encounter, r4sInputs(events), "r4s", {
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
            const tower = seconds > 30 ? first : result.session;
            const cannon = seconds > 30 ? result.session : first;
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
  return run(r4sSunriseEvents("FA0", 23, 23, false));
}
it("queries missing clone heading and cannon positions together without extending expiry", () => {
  const result = pending();
  expect(result.session.positionRequests).toMatchObject([
    { actorIds: ["40000010", "40000011", "40000012", "40000013", "40000020"] },
  ]);
  expect(
    result.reply(700, result.request(), { kind: "positions", positions: r4sSunrisePositions })
      .alerts,
  ).toMatchObject([
    {
      messageKey: "sunriseCannons",
      durationMs: 4900,
      values: { bait: "EW", first: "NE", second: "SW" },
    },
  ]);
});
it("keeps known cannon colors when position lookup times out", () => {
  expect(pending().tick(1604).alerts).toMatchObject([
    {
      messageKey: "sunriseCannon",
      values: { color: "blue", first: "unknown", second: "unknown", bait: "unknown" },
    },
  ]);
});
it.each(["olderPhase", "wipe", "sourceLost"] as const)(
  "handles a sunrise query after %s",
  (reason) => {
    const result = pending();
    const request = result.request();
    if (reason === "sourceLost") {
      result.next({ kind: "sourceLost", elapsedMs: 650 });
    } else {
      result.log(
        650,
        reason === "olderPhase"
          ? combatInput.cast("9AB9", r4sBoss)
          : "Director 21:80034E6C:4000000F:4D0:00:00:00",
      );
    }
    expect(
      result.reply(700, request, { kind: "positions", positions: r4sSunrisePositions }).alerts,
    ).toMatchObject(reason === "olderPhase" ? [{ messageKey: "sunriseCannons", dueMs: 700 }] : []);
  },
);
it("does not choose a support cannon when the player's job is unavailable", () => {
  expect(run(r4sSunriseEvents("FA0", 23, 0), "snakePrio").session.alerts).toMatchObject([
    { messageKey: "sunriseCannons", values: { first: "NE", second: "SW", bait: "EW" } },
  ]);
});
it("does not reuse the first tower axis without the watched clone's move", () => {
  expect(
    run([...r4sSunriseEvents("FA0", 23), ...r4sSunriseSecond().slice(1)]).session.alerts,
  ).toMatchObject([{ messageKey: "sunriseTower", values: { direction: "unknown" } }]);
});

it("advances past an incomplete first cannon wave without treating the second as first", () => {
  const first = r4sSunriseEvents("FA0", 23).filter(([atMs]) => atMs !== 403);
  const result = run([...first, ...r4sSunriseSecond()]);
  expect(result.frames.find((frame) => frame.elapsedMs === 603)?.alerts).toEqual([]);
  expect(result.session.alerts).toMatchObject([
    { messageKey: "sunriseTower", values: { direction: "EW" } },
  ]);
});
it("deduplicates cannon statuses and ignores late repeats from a resolved wave", () => {
  const first = r4sSunriseEvents();
  const cannon = first.find(([atMs]) => atMs === 400)?.[1];
  if (cannon === undefined || cannon === null) {
    throw new Error("Missing cannon status");
  }
  first.splice(first.length - 1, 0, [404, cannon]);
  const result = run([...first, [700, cannon], ...r4sSunriseSecond()]);
  expect(result.session.alerts).toMatchObject([
    { messageKey: "sunriseTower", values: { direction: "EW" } },
  ]);
});
it("retains known cannon locations when the queried clone heading is absent", () => {
  const result = pending();
  const positions = r4sSunrisePositions.map(({ heading: _heading, ...point }) => point);
  expect(
    result.reply(700, result.request(), { kind: "positions", positions }).alerts,
  ).toMatchObject([
    { messageKey: "sunriseCannons", values: { first: "NE", second: "SW", bait: "unknown" } },
  ]);
});
it("rejects a recycled cannon's pending coordinates", () => {
  const result = pending();
  const request = result.request();
  result.log(650, "261 105:Remove:40000010");
  result.log(660, "261 105:Add:40000010");
  expect(
    result.reply(700, request, { kind: "positions", positions: r4sSunrisePositions }).alerts,
  ).toMatchObject([{ messageKey: "sunriseCannon", values: { first: "unknown", bait: "EW" } }]);
});
it.each([
  [30, "Short"],
  [30.01, "Long"],
] as const)("uses the source duration boundary at %s seconds", (seconds, duration) => {
  expect(
    run(r4sSunriseEvents("FA0", seconds).filter(([atMs]) => atMs <= 200)).session.alerts,
  ).toMatchObject([{ messageKey: `sunriseDebuffyellow${duration}` }]);
});
it("rounds the second jumping clone's off-cardinal landing as the source does", () => {
  const point = { x: 120, y: 150, heading: 0 };
  expect(sunriseTowerAxis(point)).toBeUndefined();
  expect(sunriseTowerAxis(point, true)).toBe("EW");
});
