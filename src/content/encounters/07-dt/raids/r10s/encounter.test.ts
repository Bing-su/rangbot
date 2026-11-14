import {
  action,
  blue,
  cast,
  driver,
  gain,
  lose,
  marker,
  red,
  registration,
  wipe,
} from "$project/tests/helpers/r10s";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

it.each([
  ["B381", red, "global.bigAoe", "info"],
  ["B5AE", red, "global.bigAoe", "info"],
  ["B5D4", red, "flameFloaterSplit", "alert"],
  ["B5E3", blue, "getTower", "info"],
] as const)("preserves %s static guidance", (id, source, messageKey, severity) => {
  const result = driver().log(100, cast(id, source));
  expect(result.alerts).toMatchObject([
    { messageKey, severity, durationMs: 3000, speechKey: messageKey },
  ]);
  expect(result.contentFailures).toEqual([]);
});

it.each([
  ["B381", "proteanMove", 3000],
  ["B5BF", "splitReverse", 8000],
  ["B5AE", "proteanStay", 3000],
] as const)("recovers phase-dependent guidance from action %s", (id, messageKey, durationMs) => {
  const test = driver();
  test.log(100, action(id, red));
  expect(test.log(200, cast("B5E0", blue)).alerts).toMatchObject([
    { messageKey, durationMs, dueMs: 200 },
  ]);
});

it.each([
  ["B381", "snaking-alley-oop-inferno-1", 12000],
  ["B5AE", "insane-air-2-insane-air-1", 14900],
] as const)("recovers the timeline from %s without its cast", (id, next, delay) => {
  const test = driver();
  test.log(100, action(id, red));
  expect(test.upcoming().find((row) => row.id.endsWith(`/${next}`))?.remainingMs).toBe(delay);
});

it.each([
  ["en", "Out + Spread => Stack Near Blue"],
  ["ko", "밖으로 + 산개 => 블루 가까이 모이기"],
])(
  "retains recovered final-phase guidance in %s despite duplicate and earlier signals",
  async (language, text) => {
    const test = driver();
    test.log(100, action("B5AE", red));
    test.log(110, cast("B381"));
    test.log(120, action("B5BF", red));
    test.log(130, cast("B5AE"));
    const alert = test.log(200, marker("0294")).alerts[0];
    if (alert === undefined) {
      throw new Error("Missing recovered final spread");
    }
    expect(alert).toMatchObject({ messageKey: "finalSpreadStack", dueMs: 200, severity: "alert" });
    const locale = await content.createI18n(language, registration.catalogs);
    expect(content.translate(locale, alert.messageKey)).toMatchObject({ text });
    test.log(300, wipe);
    expect(test.log(400, marker("0294")).alerts).toMatchObject([{ messageKey: "global.spread" }]);
  },
);

it("accepts distinct phase casts within a second and rejects the wrong source", () => {
  const test = driver();
  test.log(100, action("B5AE", blue));
  expect(test.log(200, marker("0294")).alerts).toMatchObject([{ messageKey: "global.spread" }]);
  test.log(300, cast("B381"));
  test.log(400, cast("B5D4"));
  expect(test.log(500, cast("B5E0", blue)).alerts).toMatchObject([{ messageKey: "splitReverse" }]);
  test.log(600, cast("B5AE"));
  expect(test.log(700, marker("0294")).alerts).toMatchObject([{ messageKey: "finalSpreadStack" }]);
});

it("collects both Divers' Dare casts before the delayed warning and resets the count", () => {
  const test = driver();
  test.log(100, cast("B5B8"));
  test.log(150, cast("B5B9", blue));
  expect(test.tick(199).alerts).toEqual([]);
  expect(test.tick(200).alerts).toMatchObject([
    { messageKey: "global.bigAoe", severity: "alert", dueMs: 200 },
  ]);
  test.log(2000, cast("B5B9", blue));
  expect(test.tick(2100).alerts).toMatchObject([{ messageKey: "global.aoe", severity: "info" }]);
  expect(test.tick(3000).alerts).toEqual([]);
});

it.each(["BBC", "BBD", "BBE", "D7B"])("announces personal bait order %s", (id) => {
  expect(driver().log(100, gain(id)).alerts).toMatchObject([
    { messageKey: `baitOrder${id}`, severity: "info" },
  ]);
  expect(driver().log(100, gain(id, "00", "10FF0002")).alerts).toEqual([]);
});

it("moves only the player who gains fire resistance down", () => {
  expect(driver().log(100, gain("B79")).alerts).toMatchObject([
    { messageKey: "moveAway", severity: "info" },
  ]);
  expect(driver().log(100, gain("B79", "00", "10FF0002")).alerts).toEqual([]);
});

it.each([
  [19, "10FF0001", "global.sharedTankBusterOnYou", "alert"],
  [19, "10FF0002", "global.sharedTankBusterOnPlayer", "alert"],
  [24, "10FF0002", "global.sharedTankBusterOnPlayer", "alert"],
  [22, "10FF0002", "global.avoidTankCleave", "info"],
] as const)("handles Hot Impact for job %s / target %s", (job, target, messageKey, severity) => {
  expect(driver(job).log(100, marker("0103", target)).alerts).toMatchObject([
    { messageKey, severity },
  ]);
});

it.each([
  [24, "global.spread", "finalSpreadStack", "alert"],
  [22, "global.spread", "finalSpreadStack", "alert"],
  [19, "global.spread", "finalSpreadBuster", "info"],
] as const)(
  "changes personal spread guidance in the final phase for job %s",
  (job, normal, final, severity) => {
    const test = driver(job);
    expect(test.log(100, marker("0294")).alerts).toMatchObject([
      { messageKey: normal, severity: "info" },
    ]);
    test.log(1000, cast("B5AE"));
    expect(test.log(1100, marker("0294")).alerts).toMatchObject([{ messageKey: final, severity }]);
    expect(test.log(1200, marker("0294", "10FF0002")).alerts).toEqual([]);
  },
);

it.each([
  ["10FF0001", "Player", "Self"],
  ["10FF0002", "Other Player", "Target"],
  ["E0000000", "", "Marker"],
] as const)(
  "preserves normal and final Pyrotation target wording for %s",
  (targetId, name, suffix) => {
    const test = driver();
    expect(test.log(100, marker("029A", targetId, name)).alerts).toMatchObject([
      { messageKey: `pyrotation${suffix}`, severity: "alert", values: { player: name } },
    ]);
    test.log(1000, cast("B5AE"));
    expect(test.log(1100, marker("029A", targetId, name)).alerts).toMatchObject([
      { messageKey: `pyrotationFinal${suffix}` },
    ]);
    const tank = driver(19);
    tank.log(1000, cast("B5AE"));
    expect(tank.log(1100, marker("029A", targetId, name)).alerts).toEqual([]);
  },
);

it.each([
  ["3ED", null, "global.healerGroups"],
  ["3EE", null, "global.spread"],
  ["3EF", null, "waterStack"],
  ["3EF", "136E", "waterStack"],
  ["3F0", null, "global.spread"],
  ["3F0", "136E", "avoidWaterPlayers"],
  ["3F0", "136F", "global.spread"],
] as const)(
  "uses Take-off count %s / debuff %s without a personal-target filter",
  (count, debuff, messageKey) => {
    const test = driver();
    if (debuff !== null) {
      test.log(100, gain(debuff));
    }
    expect(test.log(200, gain("808", count, "10FF0002")).alerts).toMatchObject([
      { messageKey, severity: "info", durationMs: 9000 },
    ]);
    expect(test.log(300, gain("808", "3F1")).alerts).toEqual([]);
  },
);

it.each([
  ["B5E0", null, "proteanStay", "stay", 3000],
  ["B5DD", null, "proteanMove", "moveAway", 3000],
  ["B5E0", "B381", "proteanMove", "moveAway", 3000],
  ["B5DD", "B381", "proteanMove", "moveAway", 3000],
  ["B5E0", "B5D4", "splitReverse", null, 8000],
  ["B5DD", "B5D4", "splitDoubleDip", null, 8000],
  ["B5E0", "B5AE", "proteanStay", "stay", 3000],
  ["B5DD", "B5AE", "proteanMove", "moveAway", 3000],
] as const)("preserves Alley-oop %s in phase %s", (id, phase, first, second, durationMs) => {
  for (const debuff of [null, "136E", "136F"]) {
    const test = driver();
    if (phase !== null) {
      test.log(100, cast(phase));
    }
    if (debuff !== null) {
      test.log(200, gain(debuff));
    }
    expect(test.log(300, cast(id, blue)).alerts).toMatchObject(
      debuff === "136E" ? [] : [{ messageKey: first, severity: "info", durationMs }],
    );
    const expected =
      debuff === "136E" || second === null ? [] : [{ messageKey: second, severity: "info" }];
    expect(test.log(400, action(id)).alerts).toMatchObject(expected);
  }
});

it.each([19, 24, 22])("filters Deep Impact by job %s, debuff and final phase", (job) => {
  for (const final of [false, true]) {
    for (const debuff of [null, "136E", "136F"]) {
      const test = driver(job);
      if (final) {
        test.log(100, cast("B5AE"));
      }
      if (debuff !== null) {
        test.log(200, gain(debuff));
      }
      const expected =
        debuff === "136E" || (final && job !== 19)
          ? []
          : [{ messageKey: job === 19 ? "baitBlueBuster" : "beNearBlue", severity: "info" }];
      expect(test.log(300, cast("B5B7", blue)).alerts).toMatchObject(expected);
    }
  }
});

it.each(["136E", "136F"])("collects and clears only personal %s targeting", (id) => {
  const test = driver();
  expect(test.log(100, gain(id, "00", "10FF0002")).alerts).toEqual([]);
  expect(test.log(200, gain(id)).alerts).toMatchObject([
    { messageKey: id === "136E" ? "redTarget" : "blueTarget" },
  ]);
  expect(test.log(300, cast("B5C4")).alerts).toMatchObject(
    id === "136E" ? [{ messageKey: "baitHotAerial" }] : [],
  );
  expect(test.log(400, cast("B5C9")).alerts).toMatchObject(
    id === "136F" ? [] : [{ messageKey: "cutbackBlaze" }],
  );
  test.log(500, lose(id));
  expect(test.log(600, cast("B5C4")).alerts).toEqual([]);
  expect(test.log(700, cast("B5C9")).alerts).toMatchObject([{ messageKey: "cutbackBlaze" }]);
});

it.each(["12DB", "12DC"])("announces %s without changing the normal snaking filter", (id) => {
  const test = driver();
  expect(test.log(100, gain(id)).alerts).toMatchObject([
    { messageKey: id === "12DB" ? "redDebuff" : "blueDebuff", severity: "info" },
  ]);
  expect(test.log(200, cast("B5B7", blue)).alerts).toMatchObject([{ messageKey: "beNearBlue" }]);
  expect(test.log(300, cast("B5C4")).alerts).toEqual([]);
});

it.each(["027B", "027C"])("announces only the personal %s tether marker", (id) => {
  expect(driver().log(100, marker(id)).alerts).toMatchObject([
    { messageKey: id === "027B" ? "blueTether" : "redTether", severity: "info" },
  ]);
  expect(driver().log(100, marker(id, "10FF0002")).alerts).toEqual([]);
});

it("waits for Xtreme Spectacular's cast completion and cancels it on wipe", () => {
  const test = driver();
  test.log(100, cast("B5D9", red, 8));
  expect(test.tick(8099).alerts).toEqual([]);
  expect(test.tick(8100).alerts).toMatchObject([{ messageKey: "xtremeSpectacular", dueMs: 8100 }]);
  test.log(9000, cast("B5D9", red, 8));
  test.log(10000, wipe);
  expect(test.tick(18000).alerts).toEqual([]);
});

it("does not guess a role-dependent assignment when the player job is unavailable", () => {
  for (const log of [marker("0294"), marker("029A"), cast("B5B7", blue)]) {
    const test = driver(255);
    test.log(100, cast("B5AE"));
    const result = test.log(200, log);
    expect(result.alerts).toEqual([]);
    expect(result.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
  }
});

it("matches localized bosses and rejects an unrelated source", () => {
  expect(
    driver(24, "ko").log(100, cast("B5E3", { ...blue, name: "딥 블루" })).alerts,
  ).toMatchObject([{ messageKey: "getTower" }]);
  expect(driver().log(100, cast("B5E3", red)).alerts).toEqual([]);
});

it.each(["en", "ko"] as const)(
  "interpolates player names and dynamic mechanics in %s",
  async (language) => {
    const locale = await content.createI18n(language, registration.catalogs);
    for (const alert of [
      { messageKey: "pyrotationFinalTarget", values: { player: "Other Player" } },
      {
        messageKey: "snakingPair",
        values: {
          firstElement: "water",
          firstMechanic: "protean",
          secondElement: "fire",
          secondMechanic: "stack",
        },
      },
      { messageKey: "snakingSwap", values: { mechanic: "buster", role: "tank" } },
      { messageKey: "sickSwell", values: { wave: "N", avoid: "middle" } },
    ]) {
      const translated = content.translate(locale, alert.messageKey, {
        language,
        values: alert.values,
      });
      expect(translated.kind).toBe("translated");
      expect(translated.text).not.toMatch(/\{\{|\$t\(/);
    }
  },
);

it.each([
  ["en", "pyrotationSelf", "Stack on YOU"],
  ["en", "pyrotationTarget", "Stack on Other Player"],
  ["en", "pyrotationMarker", "Stack"],
  ["ko", "pyrotationSelf", "쉐어징 대상자"],
  ["ko", "pyrotationTarget", "Other Player 쉐어징"],
  ["ko", "pyrotationMarker", "쉐어"],
])("preserves %s/%s text through global reuse", async (language, messageKey, text) => {
  const i18n = await content.createI18n(language, registration.catalogs);
  expect(content.translate(i18n, messageKey, { values: { player: "Other Player" } })).toMatchObject(
    {
      kind: "translated",
      text,
    },
  );
});
