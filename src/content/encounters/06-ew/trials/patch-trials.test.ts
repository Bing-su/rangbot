import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const boss = (name: string) => ({ id: "40000001", name });
const marker = (id: string, actor = player) =>
  `TargetIcon 1B:${actor.id}:${actor.name}:0000:0000:${id}:0000:0000:0000`;
const mapEffect = (location: string, flags: string) =>
  `257 101:800375A9:${flags}:${location}:00:0000`;
const wipe = "Director 21:80000000:4000000F:00:00:00:00";

function enter(name: string, zoneId: string, logLanguage = "en") {
  const registration = registry.find(({ id }) => id === `ew-trial-${name}`);
  if (registration === undefined) {
    throw new Error(`The ${name} trial is missing from the content registry`);
  }
  const driver = encounterDriver(registration, name, logLanguage);
  driver.next({ kind: "zoneSnapshot", zoneId, elapsedMs: 0 });
  driver.log(1, "ChangePrimaryPlayer 02:10000001:Player");
  return { driver, catalogs: registration.catalogs };
}

it("calls Knuckle Drum five seconds early and cancels Blow Away after leaving combat", () => {
  const { driver } = enter("barbariccia", "42F");
  driver.log(10, "260 104:0:0:0:0");
  driver.log(100, "260 104:0:1:0:1");
  driver.log(219600, combatInput.action("75B2", boss("Barbariccia")));
  driver.tick(290799);
  expect(driver.alerts).toEqual([]);
  expect(driver.tick(290800).alerts).toMatchObject([
    { messageKey: "global.bigAoe", dueMs: 290800 },
  ]);
  driver.tick(331400);
  driver.log(340000, "260 104:0:0:0:0");
  driver.tick(346400);
  expect(driver.alerts.some(({ messageKey }) => messageKey === "getTogether")).toBe(false);
});

it("withholds Trample's stack when a paired Bold Boulder targets the player", () => {
  const { driver } = enter("barbariccia", "42F");
  const source = boss("Barbariccia");
  driver.log(100, marker("0064", other));
  driver.log(200, combatInput.cast("75D6", source, player));
  expect(driver.tick(600).alerts).toEqual([]);
  driver.log(198400, marker("0064", other));
  expect(driver.tick(198900).alerts).toMatchObject([{ messageKey: "global.stackOnPlayer" }]);
  expect(driver.alerts.map(({ messageKey }) => messageKey)).toEqual([
    "flareOnYou",
    "global.stackOnPlayer",
  ]);
});

it("withholds Trample if the paired flare expires between marker receipt and the callout", () => {
  const { driver } = enter("barbariccia", "42F");
  driver.log(100, combatInput.cast("75D6", boss("Barbariccia"), player));
  driver.log(1400, marker("0064", other));
  expect(driver.tick(1900).alerts).toEqual([]);
});

it("warns for Barbariccia's Boulder Break cast", () => {
  const { driver } = enter("barbariccia", "42F");
  expect(driver.log(100, combatInput.cast("73CF", boss("Voidwalker"))).alerts).toEqual([]);
  expect(driver.log(200, combatInput.cast("73CF", boss("Barbariccia"))).alerts).toMatchObject([
    { messageKey: "tankbusters", dueMs: 200 },
  ]);
});

it.each([
  [
    "barbariccia",
    "42F",
    combatInput.action("75C6", boss("Barbariccia"), { target: player }),
    "info",
  ],
  ["endsinger", "3E5", combatInput.action("6649", boss("The Endsinger")), "info"],
  ["rubicante", "447", combatInput.action("7CE8", boss("Rubicante Mirage")), "alert"],
  ["sephirot-un", "442", combatInput.cast("76AB", boss("Sephirot")), "alarm"],
  ["zurvan-un", "485", combatInput.cast("8566", boss("Zurvan")), "info"],
])("tells players to move away in %s at the authored severity", (name, zone, line, severity) => {
  const { driver } = enter(name, zone);
  expect(driver.log(100, line).alerts).toMatchObject([{ messageKey: "global.moveAway", severity }]);
});

it("uses the Rubicante line and rotation flags and clears them for the next cast", async () => {
  const { driver, catalogs } = enter("rubicante", "447");
  const source = boss("Rubicante");
  driver.log(100, mapEffect("0C", "00010004"));
  driver.log(200, combatInput.cast("7CC4", source));
  expect(driver.tick(400).alerts).toMatchObject([{ values: { direction: "NW" } }]);

  driver.log(600, combatInput.cast("7CC4", source));
  driver.log(700, mapEffect("0C", "00020004"));
  expect(driver.tick(800).alerts).toMatchObject([{ values: { direction: "N" } }]);

  driver.log(1000, mapEffect("05", "00010004"));
  driver.log(1100, mapEffect("02", "00020001"));
  driver.log(1200, combatInput.cast("80E8", source));
  expect(driver.tick(1400).alerts).toMatchObject([{ values: { direction: "NW" } }]);
  driver.log(2000, combatInput.cast("80E8", source));
  expect(driver.tick(2200).alerts).toMatchObject([{ values: { direction: "unknown" } }]);

  expect(driver.failures).toEqual([]);
  const first = driver.alerts[0];
  const i18n = await content.createI18n("en", catalogs);
  expect(
    content.translate(i18n, first?.messageKey ?? "", { language: "en", values: first?.values })
      .text,
  ).toBe("Avoid cone (from Northwest)");
  expect(
    content.translate(i18n, first?.speechKey ?? "", { language: "ko", values: first?.values }).text,
  ).toBe("북서쪽의 삼각형 장판 피하기");
});

it.each([false, true])(
  "ends Rubicante's rotating Ordeal round on its effect with cast omitted = %s",
  (omitCast) => {
    const { driver } = enter("rubicante", "447");
    const source = boss("Rubicante");
    const cast = combatInput.cast("80E8", source, undefined, { castTimeSeconds: 8 });
    const impact = (actionSequence: string) =>
      combatInput.action("80E8", source, { actionSequence });
    const sibling = combatInput.action("80E8", source, {
      actionSequence: "000000a1",
      targetCount: 2,
      targetIndex: 1,
    });
    driver.log(150000, mapEffect("05", "00010004"));
    driver.log(151000, mapEffect("02", "00020001"));
    if (!omitCast) {
      driver.log(155100, cast);
    }
    expect(driver.tick(155300).alerts).toMatchObject(
      omitCast ? [] : [{ messageKey: "avoidCone", values: { direction: "NW" }, dueMs: 155300 }],
    );
    expect(driver.log(163100, impact("A1")).alerts).toEqual([]);

    // The next round's rotation arrived but its line did not.
    driver.log(177000, mapEffect("02", "00200010"));
    driver.log(179500, cast);
    expect(driver.tick(179700).alerts).toMatchObject([
      { messageKey: "avoidCone", values: { direction: "unknown" } },
    ]);
    expect(driver.log(187500, impact("A2")).alerts).toEqual([]);

    driver.log(195000, mapEffect("0C", "00010004"));
    driver.log(195100, mapEffect("02", "00020001"));
    expect(driver.log(195200, sibling).alerts).toEqual([]);
    driver.log(196000, cast);
    expect(driver.tick(196200).alerts).toMatchObject([
      { messageKey: "avoidCone", values: { direction: "W" } },
    ]);
  },
);

it("calls four distinct Gale Sphere shadows once and drops an incomplete prior set", () => {
  const { driver } = enter("golbez", "474", "ko");
  const source = boss("골베자");
  const shadow = { id: "40000002", name: "골베자의 환영" };
  driver.log(100, combatInput.action("844D", source));
  driver.log(200, combatInput.action("8450", shadow, { actionSequence: "A1" }));
  driver.log(300, combatInput.action("844F", shadow, { actionSequence: "A2" }));
  driver.log(2000, combatInput.action("844D", source));
  driver.log(2100, combatInput.action("8452", shadow, { targetIndex: 1, targetCount: 3 }));
  driver.log(2200, combatInput.action("8452", shadow, { targetIndex: 2, targetCount: 3 }));
  driver.log(2300, combatInput.action("844F", shadow));
  driver.log(2400, combatInput.action("8451", shadow));
  expect(driver.alerts).toEqual([]);
  driver.log(2500, combatInput.action("8450", shadow));
  driver.log(2600, combatInput.action("8450", shadow, { targetIndex: 2, targetCount: 3 }));
  expect(driver.failures).toEqual([]);
  expect(driver.alerts).toMatchObject([
    {
      messageKey: "galeSphere",
      dueMs: 2500,
      values: { first: "S", second: "N", third: "W", fourth: "E" },
    },
  ]);
});

const firstGaleSphere = {
  messageKey: "galeSphere",
  dueMs: 206300,
  values: { first: "N", second: "E", third: "W", fourth: "S" },
};
const secondGaleSphere = {
  messageKey: "galeSphere",
  dueMs: 299300,
  values: { first: "S", second: "W", third: "E", fourth: "N" },
};

it.each([
  { scenario: "all observations", omitted: [], expected: [firstGaleSphere, secondGaleSphere] },
  {
    scenario: "missing the first wave's last shadow",
    omitted: ["first-wave-last-shadow"],
    expected: [secondGaleSphere],
  },
  {
    scenario: "missing the second wave's setup",
    omitted: ["second-wave-setup"],
    expected: [firstGaleSphere, secondGaleSphere],
  },
  {
    scenario: "missing the last shadow and the next setup",
    omitted: ["first-wave-last-shadow", "second-wave-setup"],
    expected: [secondGaleSphere],
  },
])("keeps two Gale Sphere waves separate with $scenario", ({ omitted, expected }) => {
  const { driver } = enter("golbez", "474");
  const source = boss("Golbez");
  const shadow = { id: "40000002", name: "Golbez's Shadow" };
  const inputs = [
    [205600, combatInput.action("844D", source, { actionSequence: "A0" })],
    [206000, combatInput.action("844F", shadow, { actionSequence: "A1" })],
    [206100, combatInput.action("8450", shadow, { actionSequence: "A2" })],
    [206200, combatInput.action("8451", shadow, { actionSequence: "A3" })],
    [
      206300,
      combatInput.action("8452", shadow, { actionSequence: "A4", targetIndex: 0, targetCount: 2 }),
      "first-wave-last-shadow",
    ],
    [
      206320,
      combatInput.action("8452", shadow, { actionSequence: "A4", targetIndex: 1, targetCount: 2 }),
      "first-wave-last-shadow",
    ],
    [298500, combatInput.action("844D", source, { actionSequence: "B0" }), "second-wave-setup"],
    [299000, combatInput.action("8452", shadow, { actionSequence: "B1" })],
    [299100, combatInput.action("8451", shadow, { actionSequence: "B2" })],
    [299200, combatInput.action("8450", shadow, { actionSequence: "B3" })],
    [299300, combatInput.action("844F", shadow, { actionSequence: "B4" })],
  ] satisfies readonly [number, string, string?][];

  for (const [atMs, line, observation] of inputs) {
    if (observation === undefined || !omitted.includes(observation)) {
      driver.log(atMs, line);
    }
  }

  expect(driver.failures).toEqual([]);
  expect(driver.alerts).toMatchObject(expected);
});

it("accepts both Zeromus action formats and cancels a pending self-only Acceleration Bomb", () => {
  const { driver } = enter("zeromus", "490");
  const source = boss("Zeromus");
  driver.log(100, combatInput.action("8AF7", source, { targetIndex: 1, targetCount: 8 }));
  driver.log(150, combatInput.action("8AF7", source, { targetIndex: 2, targetCount: 8 }));
  driver.log(1000, combatInput.gain("A61", source, other, "00", 8));
  driver.log(6000, combatInput.action("8AF7", source));
  driver.log(7000, combatInput.gain("A61", source, player, "00", 8));
  expect(driver.tick(11999).alerts).toEqual([]);
  expect(driver.tick(12000).alerts).toMatchObject([
    { messageKey: "global.stopEverything", severity: "alarm" },
  ]);
  driver.log(14000, combatInput.gain("A61", source, player, "00", 8));
  driver.log(15000, wipe);
  driver.tick(19000);
  expect(driver.alerts.map(({ messageKey, dueMs }) => [messageKey, dueMs])).toEqual([
    ["healToFull", 100],
    ["healToFull", 6000],
    ["global.stopEverything", 12000],
  ]);
});

it.each(["observed", "timed"] as const)(
  "uses North in Asura's opening and the identified image after a %s rotation entry",
  (entry) => {
    const { driver } = enter("asura", "470");
    const source = boss("Asura");
    const image = { id: "40000002", name: "Asura Image" };
    driver.log(10, "260 104:0:0:0:0");
    driver.log(100, "260 104:0:1:0:1");
    driver.log(91000, combatInput.cast("8C81", source));
    driver.log(97300, combatInput.action("8C81", source));
    expect(driver.tick(99300).alerts).toMatchObject([
      { messageKey: "iconDirection", values: { direction: "S", icon: "out" } },
    ]);

    if (entry === "observed") {
      driver.log(238500, combatInput.action("8C7F", source));
    }
    driver.log(238600, combatInput.action("8C80", image));
    expect(driver.log(240000, combatInput.cast("8C83", source)).alerts).toMatchObject([
      { messageKey: "jump.in", speechKey: "jump.inSpeech" },
    ]);
    expect(driver.log(254100, "271 10F:40000003:0:00:00:120:100:0").alerts).toEqual([]);
    expect(driver.log(254400, "271 10F:40000002:0:00:00:120:100:0").alerts).toMatchObject([
      { messageKey: "iconDirection", values: { direction: "E", icon: "in" } },
    ]);
    expect(driver.log(254500, "271 10F:40000002:0:00:00:120:100:0").alerts).toEqual([]);
  },
);

it("uses the Khadga marker position only while the matching cast is pending", () => {
  const { driver } = enter("asura", "470");
  const source = boss("Asura");
  const clone = { id: "40000002", name: "Phantom Asura" };
  expect(driver.log(100, marker("01C7", clone)).positionRequests).toEqual([]);
  driver.log(1000, combatInput.cast("8C88", source));
  const request = driver.request(driver.log(4500, marker("01C7", clone)));
  driver.reply(4600, request, {
    kind: "positions",
    positions: [{ actorId: clone.id, x: 90, y: 100, sampledAtMs: 4550 }],
  });
  expect(driver.tick(5500).alerts).toMatchObject([
    {
      messageKey: "khadga",
      durationMs: 19500,
      values: { first: "SE", second: "SW", third: "E", fourth: "W" },
    },
  ]);
  driver.log(10000, combatInput.cast("8C88", source));
  expect(driver.tick(14500).alerts).toEqual([]);
});

it("changes Asura's Iconography wording after three distinct opening releases", () => {
  const { driver } = enter("asura", "470");
  const source = boss("Asura");
  driver.log(10, "260 104:0:0:0:0");
  driver.log(100, "260 104:0:1:0:1");
  driver.log(104400, combatInput.action("8CB1", source, { actionSequence: "A1" }));
  driver.log(
    104420,
    combatInput.action("8CB1", source, { actionSequence: "A1", targetIndex: 1, targetCount: 2 }),
  );
  driver.log(121600, combatInput.action("8CB1", source, { actionSequence: "A2" }));
  expect(driver.log(125000, combatInput.cast("8C85", source)).alerts).toMatchObject([
    { messageKey: "icon.sides" },
  ]);
  driver.log(139100, combatInput.action("8CB1", source, { actionSequence: "A3" }));
  expect(driver.log(242000, combatInput.cast("8C81", source)).alerts).toMatchObject([
    { messageKey: "jump.out", speechKey: "jump.outSpeech" },
  ]);
});
