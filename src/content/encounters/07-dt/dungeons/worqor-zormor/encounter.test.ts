import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-dungeon-worqor-zormor");
if (entry === undefined) {
  throw new Error("Missing Worqor Zormor registration");
}
const registration = entry;
const ryoqor = { id: "40000001", name: "Ryoqor Terteh" };
const gurfurlur = { id: "40000003", name: "Gurfurlur" };
const mapEffect = (location: string) => `257 101:800375A9:00020001:${location}:00:0000`;
const castAt = (
  actorId: string,
  actor: string,
  ability: string,
  x: number,
  y: number,
  heading: number,
) => `StartsCasting 14:${actorId}:${actor}:${ability}:Action:E0000000::2.00:${x}:${y}:0:${heading}`;
const tether = (id: string) =>
  `Tether 23:${id}:Rorrloh Teh:${ryoqor.id}:${ryoqor.name}:0000:0000:0110:0000:0000:0000`;

it.each([
  ["1188", "ryoqor/arena"],
  ["118D", "kahderyor/arena"],
  ["118E", "gurfurlur/opening"],
])("recovers the sealed arena %s and drops the old schedule on unseal", (seal, phaseId) => {
  const run = encounterDriver(registration, "worqor-zormor");
  run.next(combatInput.zone(1, 0, "4A9"));
  expect(
    run.log(16000, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`).structured?.frame.phaseId,
  ).toBe(phaseId);
  run.log(17000, "SystemLogMessage 29:80000001:7DE:0:0:0");
  expect(run.upcoming()).toEqual([]);
});

it.each([
  ["1A", "fire-first", "towardFireThenSpread", 47900],
  ["1B", "water-first", "knockbackFromWest", 48800],
])(
  "selects the observed tile %s and joins both orders on Sledgehammer",
  (location, route, messageKey, duration) => {
    const run = encounterDriver(registration, "worqor-zormor");
    run.next(combatInput.zone(1, 0, "4A9"));
    run.log(1000, "SystemLogMessage 29:80000001:7DC:0:118E:F");
    const selected = run.log(20800, mapEffect(location));
    expect(selected.structured?.frame.phaseId).toBe("gurfurlur/opening/tiles/" + route);
    run.log(20900, mapEffect(location));
    expect(run.tick(22799).alerts).toEqual([]);
    expect(run.tick(22800).alerts).toMatchObject([{ messageKey, dueMs: 22800 }]);
    expect(run.tick(22900).alerts).toEqual([]);
    run.log(49000, mapEffect(location === "1A" ? "1B" : "1A"));
    expect(run.tick(51000).alerts).toMatchObject([
      {
        messageKey: location === "1A" ? "knockbackFromWest" : "towardFireThenSpread",
        dueMs: 51000,
      },
    ]);
    const joinAt = 20800 + duration;
    expect(
      run.upcoming().find(({ id }) => id.endsWith("/sledgehammer-x3-35050"))?.remainingMs,
    ).toBe(joinAt + 5000 - 51000);
    const joined = run.log(joinAt, combatInput.action("8DDB", gurfurlur));
    expect(joined.structured?.frame.phaseId).toBe("gurfurlur/arena");
    expect(run.log(21000 + duration, mapEffect("1A")).alerts).toMatchObject([
      { messageKey: "fireKnockbackFromWest" },
    ]);
  },
);

it("recovers at Arcane Stomp without assuming a recurring Sledgehammer is the opening", () => {
  const run = encounterDriver(registration, "worqor-zormor");
  run.next(combatInput.zone(1, 0, "4A9"));
  expect(run.log(1000, combatInput.action("8DDB", gurfurlur)).structured?.frame.running).toBe(
    false,
  );
  expect(run.log(2000, combatInput.action("8DDF", gurfurlur)).structured?.frame.phaseId).toBe(
    "gurfurlur/arena",
  );
  expect(run.upcoming().find(({ id }) => id.endsWith("/enduring-glory-35507"))?.remainingMs).toBe(
    34000,
  );
  expect(run.log(3000, mapEffect("19")).alerts).toMatchObject([
    { messageKey: "fireKnockbackFromEast" },
  ]);
});

it("keeps both original wind tile warning deadlines", () => {
  const run = encounterDriver(registration, "worqor-zormor");
  run.next(combatInput.zone(1, 0, "4A9"));
  run.log(1000, mapEffect("1D"));
  expect(run.tick(4999).alerts).toEqual([]);
  expect(run.tick(5000).alerts).toMatchObject([{ messageKey: "knockbackAndAoe", dueMs: 5000 }]);
  expect(run.tick(21399).alerts).toEqual([]);
  expect(run.tick(21400).alerts).toMatchObject([
    { messageKey: "knockbackAndTornadoes", dueMs: 21400 },
  ]);
});

it.each([
  ["1A", 47900],
  ["1B", 48800],
])(
  "joins the %s route on schedule and corrects when the join signal arrives late",
  (location, duration) => {
    const run = encounterDriver(registration, "worqor-zormor");
    run.next(combatInput.zone(1, 0, "4A9"));
    run.log(1000, "SystemLogMessage 29:80000001:7DC:0:118E:F");
    run.log(20800, mapEffect(location));
    const joinAt = 20800 + duration;
    expect(run.tick(joinAt).structured?.frame.phaseId).toBe("gurfurlur/arena");
    expect(
      run.upcoming().find(({ id }) => id.endsWith("/sledgehammer-x3-35050"))?.remainingMs,
    ).toBe(5000);
    run.log(joinAt + 1000, combatInput.action("8DDB", gurfurlur));
    expect(
      run.upcoming().find(({ id }) => id.endsWith("/sledgehammer-x3-35050"))?.remainingMs,
    ).toBe(5000);
  },
);

it.each(["1A", "1B"])(
  "corrects the %s route at Arcane Stomp after missing the join signal",
  (location) => {
    const run = encounterDriver(registration, "worqor-zormor");
    run.next(combatInput.zone(1, 0, "4A9"));
    run.log(1000, "SystemLogMessage 29:80000001:7DC:0:118E:F");
    run.log(20800, mapEffect(location));
    const recovered = run.log(85000, combatInput.action("8DDF", gurfurlur));
    expect(recovered.structured?.frame.phaseId).toBe("gurfurlur/arena");
    expect(run.upcoming().find(({ id }) => id.endsWith("/enduring-glory-35507"))?.remainingMs).toBe(
      34000,
    );
  },
);

it("uses the cardinal add positions and tethers for the first Cold Feat", async () => {
  const run = encounterDriver(registration, "worqor-zormor");
  run.next(combatInput.zone(1, 0, "4A9"));
  run.log(16000, "SystemLogMessage 29:80000001:7DD:0:1188:0");
  run.log(20000, combatInput.cast("8DA9", ryoqor));
  run.log(20100, castAt("40000002", "Rorrloh Teh", "8DAE", -108, 109, Math.PI / 2));
  run.log(20200, castAt("40000003", "Rorrloh Teh", "8DAE", -98, 119, 0));
  run.log(20210, tether("40000002"));
  run.log(20220, tether("40000002"));
  run.log(20230, tether("40000003"));
  const call = run.log(22000, combatInput.cast("8DAA", ryoqor)).alerts[0];
  expect(call).toMatchObject({
    messageKey: "startEither",
    durationMs: 9500,
    values: { first: "NE", second: "SE" },
  });
  const i18n = await content.createI18n("ko", registration.catalogs);
  expect(content.translate(i18n, "startEither", { values: call?.values })).toMatchObject({
    text: "북동 또는 남동쪽 시작",
  });
  expect(run.tick(31499).alerts).toEqual([]);
  expect(run.tick(31500).alerts).toMatchObject([
    { messageKey: "moveEither", values: { first: "SW", second: "NW" }, dueMs: 31500 },
  ]);
});

it("uses a generic dodge and clears the previous reminder when the next wave starts", () => {
  const run = encounterDriver(registration, "worqor-zormor");
  run.next(combatInput.zone(1, 0, "4A9"));
  run.log(1000, combatInput.cast("8DA9", ryoqor));
  run.log(1100, tether("40000002"));
  expect(run.log(1200, combatInput.cast("8DAA", ryoqor)).alerts).toMatchObject([
    { messageKey: "avoidUntethered" },
  ]);
  expect(run.tick(10700).alerts).toMatchObject([{ messageKey: "avoidRemaining", dueMs: 10700 }]);
  run.log(11000, combatInput.cast("8DAA", ryoqor));
  run.log(11200, combatInput.cast("8DA9", ryoqor));
  expect(run.tick(20500).alerts).toEqual([]);
});

it.each([
  [2, "N", "S"],
  [3, "NW", "NE"],
])("uses the distinct Cold Feat layout on round %s", (round, first, second) => {
  const run = encounterDriver(registration, "worqor-zormor");
  run.next(combatInput.zone(1, 0, "4A9"));
  run.log(1000, "SystemLogMessage 29:80000001:7DC:0:1188:F");
  for (let n = 0; n < round; n += 1) {
    run.log(2000 + n * 1000, combatInput.cast("8DA9", ryoqor));
  }
  const casts =
    round === 2
      ? [
          castAt("40000010", "Qorrloh Teh", "8DAF", -118, 109, 0),
          castAt("40000011", "Qorrloh Teh", "8DAF", -98, 109, 0),
        ]
      : [
          castAt("40000010", "Qorrloh Teh", "8DAF", -118, 109, 0),
          castAt("40000011", "Qorrloh Teh", "8DAF", -98, 129, 0),
          castAt("40000012", "Qorrloh Teh", "8DAF", -118, 129, 0),
          castAt("40000013", "Rorrloh Teh", "8DAE", -108, 109, Math.PI / 2),
          castAt("40000014", "Rorrloh Teh", "8DAE", -98, 119, 0),
          castAt("40000015", "Rorrloh Teh", "8DAE", -108, 129, -Math.PI / 2),
        ];
  for (const [index, cast] of casts.entries()) {
    run.log(5000 + index, cast);
  }
  for (const id of ["40000010", "40000011", ...(round === 3 ? ["40000012"] : [])]) {
    run.log(5100, tether(id));
  }
  expect(run.log(5200, combatInput.cast("8DAA", ryoqor)).alerts).toMatchObject([
    { messageKey: "startDirection", values: { first } },
  ]);
  expect(run.tick(14700).alerts).toMatchObject([
    { messageKey: "moveDirection", values: { first: second } },
  ]);
});
