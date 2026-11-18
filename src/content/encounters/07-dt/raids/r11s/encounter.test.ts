import {
  action,
  cast,
  driver,
  extraCast,
  marker,
  position,
  registration,
  tether,
  wipe,
} from "$project/tests/helpers/r11s";
import { content } from "$src/engine/content";
import { session } from "$src/engine/session/session";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

it.each([
  { id: "B43F", phase: "arenaSplit" },
  { id: "B448", phase: "avalanche" },
  { id: "B452", phase: "ecliptic" },
])("recovers $phase from its action when the cast was missed", ({ id, phase }) => {
  const test = driver();
  expect(test.log(100, action(id)).sharedState).toMatchObject({
    phase,
    tethers: [],
    meteorain: null,
    stretch: null,
  });
  expect(test.log(200, action(id)).sharedState?.phase).toBe(phase);
  expect(test.log(300, cast(id)).sharedState?.phase).toBe(phase);
});

it("retains later progress across old phase signals and permits a new pull after wipe", () => {
  const test = driver();
  test.log(100, action("B452"));
  expect(test.log(1200, action("B43F")).sharedState?.phase).toBe("ecliptic");
  expect(test.log(2300, cast("B448")).sharedState?.phase).toBe("ecliptic");
  expect(test.log(2400, wipe).sharedState).toEqual({});
  expect(test.log(2500, action("B43F")).sharedState?.phase).toBe("arenaSplit");
});

it("uses an observed personal tether after ecliptic recovery for the subsequent stack", () => {
  const test = driver();
  const recovered = test.log(100, action("B452"));
  expect(recovered.structured?.frame.phaseId).toBe("fight/charybdistopia-onward");
  test.log(200, tether());
  expect(test.log(300, cast("B45A")).alerts).toMatchObject([{ messageKey: "fourWayBehind" }]);
});

it("accepts localized transition actions but excludes other actors", () => {
  const test = driver();
  test.log(100, cast("B448"));
  expect(test.log(200, action("B452").replace("The Tyrant", "Other")).sharedState?.phase).toBe(
    "avalanche",
  );
  expect(
    test.log(300, action("B452").replace("The Tyrant", "더 타이런트")).sharedState?.phase,
  ).toBe("ecliptic");
});

it.each([
  ["B406", "global.bigAoe", "info", 3000],
  ["B422", "rawSteelAxe", "info", 3000],
  ["B423", "rawSteelScythe", "info", 3000],
  ["B412", "baitPuddles", "info", 3000],
  ["B425", "hpTo1", "info", 3000],
  ["B429", "global.bigAoe", "info", 6000],
  ["B42B", "sharedTankbuster", "info", 3000],
  ["B42F", "goSides", "alert", 3000],
  ["B43C", "losMeteors", "alert", 3000],
  ["B43F", "flatliner", "info", 3000],
  ["B44E", "towerWest", "info", 3000],
  ["B450", "towerWest", "info", 3000],
  ["B44A", "towerEast", "info", 3000],
  ["B44C", "towerEast", "info", 3000],
  ["B456", "global.getTowers", "info", 3000],
] as const)("preserves %s callout", (id, messageKey, severity, durationMs) => {
  const result = driver().log(100, cast(id));
  expect(result.alerts).toMatchObject([
    { messageKey, severity, durationMs, speechKey: messageKey },
  ]);
  expect(result.contentFailures).toEqual([]);
});

it("matches localized boss names and excludes other sources", () => {
  expect(driver().log(100, cast("B406", 1.5, "더 타이런트")).alerts).toMatchObject([
    { messageKey: "global.bigAoe" },
  ]);
  expect(driver().log(100, cast("B406", 1.5, "Other")).alerts).toEqual([]);
});

it.each([
  ["10FF0001", "Player", "global.stackOnYou", undefined],
  ["10FF0002", "Other Player", "global.stackOnPlayer", { player: "Other Player" }],
  ["E0000000", "", "global.stackMarker", undefined],
] as const)("preserves Crushing Comet target guidance for %s", (id, name, messageKey, values) => {
  const result = driver().log(
    100,
    `StartsCasting 14:40000001:The Tyrant:B415:Crushing Comet:${id}:${name}:5:100:100:0:0`,
  );
  expect(result.alerts).toMatchObject([
    { messageKey, severity: "alert", durationMs: 3000, speechKey: messageKey },
  ]);
  expect(result.alerts[0]?.values).toEqual(values);
  expect(result.sharedState?.voidStardust).toBe("stack");
  expect(result.contentFailures).toEqual([]);
});

it("reminds gust bait only on the fourth Maelstrom", () => {
  const test = driver();
  const results = Array.from({ length: 5 }, (_, index) =>
    test.log(
      100 + index,
      `AddCombatant 03:4000001${index}:Maelstrom:00:64:0000:00::1:1:1:1:0:0:0:0:100:100:0:0`,
    ),
  );
  expect(results.map((result) => result.alerts.map((alert) => alert.messageKey))).toEqual([
    [],
    [],
    [],
    ["baitGust"],
    [],
  ]);
});

it.each(["008B", "00F4"])("only alerts the personal %s marker", (id) => {
  expect(driver().log(100, marker(id)).alerts).toHaveLength(1);
  expect(driver().log(100, marker(id, "10FF0002")).alerts).toEqual([]);
});

it.each(["spread", "stack"] as const)(
  "calls the opposite comet after the third assault (%s first)",
  (first) => {
    const test = driver();
    test.log(10, first === "spread" ? marker("008B") : cast("B415"));
    for (const [index, id] of ["B418", "B419", "B41A"].entries()) {
      test.log(100 + index * 2000, cast(id, 1));
    }
    expect(test.tick(5099).alerts).toEqual([]);
    expect(test.tick(5100).alerts).toMatchObject([
      {
        messageKey: first === "spread" ? "puddlesThenStack" : "puddlesThenSpread",
        severity: "info",
      },
    ]);
    expect(test.log(6100, cast("B418", 1)).alerts).toEqual([]);
    expect(test.tick(7100).alerts).toEqual([]);
  },
);

it("preserves delayed AoE and avalanche boundaries and cancels on wipe/source loss", () => {
  for (const end of [wipe, null]) {
    const test = driver();
    test.log(100, cast("B7BB"));
    expect(test.tick(3799).alerts).toEqual([]);
    expect(test.tick(3800).alerts).toMatchObject([{ messageKey: "danceAoe", durationMs: 5000 }]);
    test.log(4000, cast("B44B", 10));
    expect(test.tick(7999).alerts).toEqual([]);
    expect(test.tick(8000).alerts).toMatchObject([{ messageKey: "global.dirN" }]);
    test.log(9000, cast("B44D", 10));
    if (end === null) {
      test.next({ kind: "sourceLost", elapsedMs: 10000 });
    } else {
      test.log(10000, end);
    }
    expect(test.tick(14000).alerts).toEqual([]);
  }
});

it.each([19, 24])(
  "assigns meteor wild charges for job %s and cleans up personal meteors",
  (job) => {
    const test = driver({}, job);
    test.log(100, marker("020D"));
    expect(test.tick(200).alerts).toMatchObject([
      { messageKey: job === 19 ? "wildChargeFront" : "wildChargeBehindTank" },
    ]);
    test.log(300, marker("00F4"));
    test.log(400, marker("020D"));
    expect(test.tick(500).alerts).toEqual([]);
    const hit = action("B435").split("|");
    hit[3] = "Comet";
    hit[6] = "10FF0001";
    test.log(600, hit.join("|"));
    test.log(700, marker("020D"));
    expect(test.tick(800).alerts).toMatchObject([
      { messageKey: job === 19 ? "tetherBusters" : "wildChargeBehindMeteor" },
    ]);
  },
);

it.each(["en", "ko"])("keeps unknown Heartbreaker counts out of %s advice", async (language) => {
  const test = driver();
  test.log(0, "260 104:1:1:1:1");
  const locale = await content.createI18n(language, registration.catalogs);
  for (let count = 1; count <= 4; count += 1) {
    const at = count * 1000;
    expect(test.log(at, cast("B45D")).alerts).toMatchObject([
      { messageKey: "heartbreakerUnknown", severity: "info", dueMs: at, durationMs: 3000 },
    ]);
    test.log(at + 100, action("B452"));
  }
  expect(content.translate(locale, "heartbreakerUnknown", { language }).text).toBe(
    language === "ko" ? "탑 밟기 => 쉐어" : "Get Tower => Stack",
  );
  test.log(5000, wipe);
  expect(test.log(6000, cast("B45D")).alerts).toMatchObject([
    { messageKey: "heartbreakerUnknown" },
  ]);
});

it.each([cast, action])("establishes Heartbreaker history from the Ecliptic %s", (signal) => {
  const test = driver();
  test.log(100, signal("B452"));
  for (let count = 1; count <= 3; count += 1) {
    expect(test.log(count * 1000, cast("B45D")).alerts).toMatchObject([
      { messageKey: "heartbreaker", values: { count: count + 4 } },
    ]);
    test.log(count * 1000 + 100, signal("B452"));
  }
  expect(test.log(4000, cast("B45D")).alerts).toEqual([]);
  test.log(5000, wipe);
  test.log(5100, signal("B452"));
  expect(test.log(6000, cast("B45D")).alerts).toMatchObject([
    { messageKey: "heartbreaker", values: { count: 5 } },
  ]);
});

it("counts heartbreaker stacks and resets all encounter state", () => {
  const test = driver();
  test.log(0, "260 104:1:0:1:1");
  test.log(10, "260 104:1:1:1:1");
  for (let count = 1; count <= 3; count += 1) {
    expect(test.log(count * 1000, cast("B45D")).alerts).toMatchObject([
      { messageKey: "heartbreaker", values: { count: count + 4 } },
    ]);
  }
  expect(test.log(4000, cast("B45D")).alerts).toEqual([]);
  test.log(5000, wipe);
  test.log(5010, "260 104:1:0:1:1");
  test.log(5020, "260 104:1:1:1:1");
  expect(test.log(6000, cast("B45D")).alerts).toMatchObject([{ values: { count: 5 } }]);
});

it.each([
  ["ccw", "ns", "SW"],
  ["cw", "ew", "NW"],
] as const)("uses tether strategy %s and fireball axis %s", (tetherDirection, axis, direction) => {
  const test = driver({
    "dt-raid-r11s.majesticMeteowrathTetherDir": tetherDirection,
    "dt-raid-r11s.twoWayFireballBaitDir": axis,
  });
  test.log(100, cast("B452"));
  test.log(200, position("40000010", 120, 100));
  expect(test.log(300, tether()).alerts).toMatchObject([
    { messageKey: "stretchTether", values: { direction } },
  ]);
  expect(test.log(400, cast("B7BD")).alerts).toMatchObject([
    { messageKey: "twoWayBehind", values: { axis } },
  ]);
  expect(test.log(500, cast("B45A")).alerts).toMatchObject([{ messageKey: "fourWayBehind" }]);
  test.log(600, wipe);
  expect(test.log(700, cast("B7BD")).alerts).toMatchObject([{ messageKey: "twoWay" }]);
  expect(test.log(800, cast("B45A")).alerts).toMatchObject([{ messageKey: "fourWay" }]);
});

it("requires four distinct ecliptic targets before calling an untethered player to the front", () => {
  const test = driver();
  test.log(100, cast("B452"));
  for (let index = 2; index <= 4; index += 1) {
    test.log(index * 100, tether("40000010", `10FF000${index}`));
  }
  test.log(500, tether("40000010", "10FF0004", "00F9"));
  expect(test.log(600, cast("B7BD")).alerts).toMatchObject([
    { messageKey: "twoWay", values: { axis: "ew" } },
  ]);
  expect(test.log(700, cast("B45A")).alerts).toMatchObject([{ messageKey: "fourWay" }]);
  test.log(800, tether("40000011", "10FF0005"));
  test.log(900, action("B452"));
  test.log(1000, action("B43F"));
  expect(test.log(1100, cast("B7BD")).alerts).toMatchObject([{ messageKey: "twoWayFront" }]);
  expect(test.log(1200, cast("B45A")).alerts).toMatchObject([{ messageKey: "fourWayFront" }]);
  test.log(1300, tether("40000012", "10FF0006"));
  expect(test.log(1400, cast("B45A")).alerts).toMatchObject([{ messageKey: "fourWay" }]);
  test.log(1500, tether());
  expect(test.log(1600, cast("B45A")).alerts).toMatchObject([{ messageKey: "fourWayBehind" }]);
});

it("does not use arena split targets as ecliptic assignments", () => {
  const test = driver();
  test.log(100, cast("B43F"));
  test.log(200, tether());
  test.tick(300);
  test.log(350, action("B452"));
  expect(test.log(400, cast("B45A")).alerts).toMatchObject([{ messageKey: "fourWay" }]);
  test.log(500, tether());
  test.log(600, cast("B452"));
  expect(test.log(700, cast("B45A")).alerts).toMatchObject([{ messageKey: "fourWayBehind" }]);
});

it("keeps personal atomic impacts out of towers and selects opposite meteor corners", () => {
  const test = driver();
  test.log(100, extraCast("B453", 120, 80));
  test.log(150, marker("001E"));
  expect(test.tick(200).alerts).toMatchObject([{ messageKey: "mammothNorthwestSoutheast" }]);
  expect(test.log(300, cast("B456")).alerts).toEqual([]);
  expect(driver().log(100, marker("0131")).alerts).toMatchObject([{ messageKey: "stackFive" }]);
  const other = driver();
  other.log(100, extraCast("B453", 120, 120));
  expect(other.tick(200).alerts).toMatchObject([{ messageKey: "mammothMiddle" }]);
});

it("validates strategy defaults and rejects invalid values", () => {
  expect(session.create(registration.encounter).triggerContext.options).toEqual({
    majesticMeteowrathTetherDir: "cw",
    twoWayFireballBaitDir: "ew",
  });
  expect(() =>
    session.create(registration.encounter, {
      logLanguage: "en",
      options: { "dt-raid-r11s.majesticMeteowrathTetherDir": "invalid" },
    }),
  ).toThrow(/Invalid/);
});

it.each(["en", "ko"])("renders dynamic mechanics in %s", async (locale) => {
  const translator = await content.createI18n(locale, registration.catalogs);
  expect(
    content.translate(translator, "weaponOrder", {
      values: { first: "protean", second: "stack", third: "healerGroups" },
    }),
  ).toMatchObject({
    kind: "translated",
    text:
      locale === "en"
        ? "Protean => Stack Middle => Healer Groups"
        : "산개 => 중앙 쉐어 => 힐러 그룹 쉐어",
  });
  expect(content.translate(translator, "twoWayFront", { values: { axis: "ew" } })).toMatchObject({
    kind: "translated",
    text: locale === "en" ? "East/West Line Stack, Be in Front" : "동/서 직선 쉐어, 앞에 있기",
  });
  expect(content.translate(translator, "twoWay", { values: { axis: "ew" } })).toMatchObject({
    kind: "translated",
    text: locale === "en" ? "East/West Line Stack" : "동/서 직선 쉐어",
  });
  expect(content.translate(translator, "fourWay")).toMatchObject({
    kind: "translated",
    text: locale === "en" ? "Intercardinal Line Stack" : "대각선 쉐어",
  });
});
