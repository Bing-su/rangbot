import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const encounterId = "ew-deep-dungeon-eureka-orthos-81-90";
const administrator = { id: "40000001", name: "Administrator" };
const alpha = { id: "40000011", name: "Interceptor α" };
const beta = { id: "40000012", name: "Interceptor β" };
const gamma = { id: "40000013", name: "Interceptor γ" };
const eastEgg = { ...alpha, id: "40000014" };

function registration() {
  const entry = registry.find(({ id }) => id === encounterId);
  if (entry === undefined) {
    throw new Error("Expected registered Eureka Orthos floor 81–90 triggers");
  }
  return entry;
}

function enter(logLanguage = "en") {
  const run = encounterDriver(registration(), encounterId, logLanguage);
  run.next(combatInput.zone(1, 0, "453"));
  return run;
}

function marker(id: string, target: typeof alpha) {
  return `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
}

function salvoEgg(source: typeof alpha, x: number | "", y: number, heading: number) {
  return `StartsCasting 14:${source.id}:${source.name}:8040:Salvo:E0000000::1.5:${x}:${y}:0:${heading}`;
}

const northInward = salvoEgg(alpha, -300, -310, 0);
const eastInward = salvoEgg(eastEgg, -290, -300, -Math.PI / 2);
const eastFacingNorth = salvoEgg(eastEgg, -290, -300, Math.PI);

it.each([
  ["7FF7", "Orthoiron Corse", "global.awayFromFront", "alert"],
  ["7FED", "Orthos Gourmand", "global.getBehind", "alert"],
  ["7FF9", "Orthos Catoblepas", "global.lookAway", "alert"],
  ["7FDB", "Orthos Hecteyes", "global.lookAway", "alert"],
  ["7FE1", "Orthos Deepeye", "global.lookAway", "alert"],
  ["7FE4", "Orthos Spartoi", "global.getBehind", "alert"],
  ["8008", "Orthos Specter", "global.goRight", "alert"],
  ["8009", "Orthos Specter", "global.goLeft", "alert"],
  ["8007", "Orthos Specter", "global.getIn", "alert"],
  ["8006", "Orthos Specter", "global.getOut", "alert"],
  ["8004", "Orthos Wraith", "global.getOut", "alert"],
  ["7FF4", "Orthos Ahriman", "global.awayFromFront", "alert"],
  ["8000", "Orthos Pegasus", "global.getOut", "alert"],
  ["7AD7", administrator.name, "global.getUnder", "alert"],
  ["7AE0", administrator.name, "global.bigAoe", "info"],
] as const)("calls floor 81–90 cast %s only for %s", (abilityId, name, messageKey, severity) => {
  const run = enter();
  const id = "40000001";
  expect(run.log(100, combatInput.cast(abilityId, { id, name: "Other" })).alerts).toEqual([]);
  expect(run.log(200, combatInput.cast(abilityId, { id, name })).alerts).toMatchObject([
    { messageKey, severity, dueMs: 200 },
  ]);
});

it("distinguishes the out-of-combat Demon Eye from the localized combat cast", () => {
  const run = enter("ko");
  const source = { id: "40000001", name: "오르토스 카토블레파스" };
  expect(run.log(100, combatInput.cast("7FFA", source)).alerts).toEqual([]);
  expect(run.log(200, combatInput.cast("7FF9", source)).alerts).toMatchObject([
    { messageKey: "global.lookAway", severity: "alert" },
  ]);
});

it("renders Cross Lasers relative to the boss in both languages", async () => {
  const run = enter();
  const { alerts } = run.log(100, combatInput.cast("7AD8", administrator));
  expect(alerts).toMatchObject([{ severity: "alert", dueMs: 100 }]);
  const alert = alerts[0];
  if (alert === undefined) {
    throw new Error("Expected Cross Lasers alert");
  }
  const i18n = await content.createI18n("en", registration().catalogs);
  expect(content.translate(i18n, alert.messageKey, { language: "en" })).toMatchObject({
    text: "Go Intercardinal of Boss",
  });
  expect(content.translate(i18n, alert.messageKey, { language: "ko" })).toMatchObject({
    text: "보스의 대각선 방향으로 피하기",
  });
});

it("reports Interception in marker order at the first observed component cast", () => {
  const run = enter();
  run.log(100, combatInput.cast("7ADA", administrator));
  run.log(1000, marker("0188", alpha));
  run.log(1001, marker("0186", beta));
  run.log(1002, marker("0187", gamma));
  expect(run.log(3000, combatInput.cast("7ADC", beta)).alerts).toMatchObject([
    {
      messageKey: "interceptionSequence",
      durationMs: 12000,
      severity: "info",
      dueMs: 3000,
      values: { first: "cube", second: "ball", third: "egg" },
    },
  ]);
  expect(run.log(5000, combatInput.cast("7ADD", gamma)).alerts).toEqual([]);
  expect(run.log(7000, combatInput.cast("7ADB", alpha)).alerts).toEqual([]);
});

it("keeps an Interception slot when distinct cubes agree on the same marker", () => {
  const run = enter();
  const secondCube = { ...beta, id: "40000015" };
  run.log(100, combatInput.cast("7ADA", administrator));
  run.log(1000, marker("0186", beta));
  run.log(1001, marker("0186", secondCube));
  run.log(1002, marker("0187", gamma));
  run.log(1003, marker("0188", alpha));
  expect(run.log(3000, combatInput.cast("7ADC", beta)).alerts).toMatchObject([
    { messageKey: "interceptionSequence", values: { first: "cube", second: "ball", third: "egg" } },
  ]);
});

it("rejects two Interception slots for a cube that already corroborated the first", () => {
  const run = enter();
  const secondCube = { ...beta, id: "40000015" };
  run.log(100, combatInput.cast("7ADA", administrator));
  run.log(1000, marker("0186", beta));
  run.log(1001, marker("0186", secondCube));
  run.log(1002, marker("0187", secondCube));
  run.log(1003, marker("0188", alpha));
  expect(run.log(3000, combatInput.cast("7ADC", beta)).alerts).toEqual([]);
});

it("does not announce the whole Interception route on a later cast after missing an opening marker", () => {
  const run = enter();
  run.log(100, combatInput.cast("7ADA", administrator));
  run.log(1000, marker("0186", beta));
  run.log(1002, marker("0188", alpha));
  expect(run.log(3000, combatInput.cast("7ADC", beta)).alerts).toEqual([]);
  run.log(3150, marker("0187", gamma));
  expect(run.log(5000, combatInput.cast("7ADD", gamma)).alerts).toEqual([]);
});

it.each(["0186", "0187", "0188"])("withholds Interception with marker %s missing", (omitted) => {
  const run = enter();
  run.log(100, combatInput.cast("7ADA", administrator));
  const markers = [
    ["0186", beta],
    ["0187", gamma],
    ["0188", alpha],
  ] as const;
  for (const [index, [id, target]] of markers.entries()) {
    if (id !== omitted) {
      run.log(1000 + index, marker(id, target));
    }
  }
  expect(run.log(3000, combatInput.cast("7ADC", beta)).alerts).toEqual([]);
});

it("never reuses the prior Interception order after a second start with cleanup omitted", () => {
  const run = enter();
  run.log(100, combatInput.cast("7ADA", administrator));
  run.log(1000, marker("0186", beta));
  run.log(1001, marker("0187", gamma));
  run.log(1002, marker("0188", alpha));
  expect(run.log(3000, combatInput.cast("7ADC", beta)).alerts).toHaveLength(1);

  run.log(31000, combatInput.cast("7ADA", administrator));
  run.log(32000, marker("0188", gamma));
  expect(run.log(34000, combatInput.cast("7ADC", beta)).alerts).toEqual([]);
});

it("does not complete Interception from marks across unobserved uses", () => {
  const run = enter();
  run.log(100, combatInput.cast("7ADA", administrator));
  run.log(1000, marker("0186", beta));
  run.log(1001, marker("0187", gamma));
  // The old third marker and component casts, cleanup, and the new opener are missing.
  run.log(31000, marker("0188", alpha));
  expect(run.log(33000, combatInput.cast("7ADC", beta)).alerts).toEqual([]);
});

it("withholds the full Interception route when the first observed component contradicts its start", () => {
  const run = enter();
  run.log(100, combatInput.cast("7ADA", administrator));
  run.log(1000, marker("0186", beta));
  run.log(1001, marker("0187", gamma));
  run.log(1002, marker("0188", alpha));
  expect(run.log(3000, combatInput.cast("7ADD", gamma)).alerts).toEqual([]);
  expect(run.log(5000, combatInput.cast("7ADC", beta)).alerts).toEqual([]);
});

it.each([
  [13599, [{ messageKey: "interceptionSequence" }]],
  [13600, []],
] as const)("checks the Interception evidence horizon at %s ms", (componentAtMs, alerts) => {
  const run = enter();
  run.log(100, combatInput.cast("7ADA", administrator, undefined, { castTimeSeconds: 1.5 }));
  run.log(1700, marker("0186", beta));
  run.log(1701, marker("0187", gamma));
  run.log(1702, marker("0188", alpha));
  expect(run.log(componentAtMs, combatInput.cast("7ADC", beta)).alerts).toMatchObject(alerts);
});

it("invalidates Salvo on the observed Parallel Execution even before the cast deadline", () => {
  const run = enter();
  run.log(100, combatInput.cast("7ADF", administrator));
  run.log(2000, northInward);
  run.log(2001, combatInput.cast("7ADE", administrator));
  expect(run.log(2002, eastInward).alerts).toEqual([]);
});

it.each([
  [
    "Northeast between inward eggs",
    northInward,
    eastInward,
    "betweenEggs",
    "NE",
    "Northeast, between eggs",
    "북동쪽, 알 사이",
  ],
  [
    "Northwest for opposed headings",
    northInward,
    eastFacingNorth,
    "safeCorner",
    "NW",
    "Northwest",
    "북서쪽",
  ],
  [
    "Northwest for the reverse arrival order",
    eastFacingNorth,
    northInward,
    "safeCorner",
    "NW",
    "Northwest",
    "북서쪽",
  ],
] as const)(
  "calls the Salvo corner %s",
  async (_label, first, second, messageKey, safe, enText, koText) => {
    const run = enter();
    run.log(100, combatInput.cast("7ADF", administrator));
    expect(run.log(2000, first).alerts).toEqual([]);
    const { alerts } = run.log(2001, second);
    expect(alerts).toMatchObject([
      {
        messageKey,
        speechKey: messageKey,
        durationMs: 8000,
        severity: "info",
        dueMs: 2001,
        values: { safe },
      },
    ]);
    const i18n = await content.createI18n("en", registration().catalogs);
    const values = alerts[0]?.values;
    expect(content.translate(i18n, messageKey, { language: "en", values })).toMatchObject({
      text: enText,
    });
    expect(content.translate(i18n, messageKey, { language: "ko", values })).toMatchObject({
      text: koText,
    });
  },
);

it("cannot pair a duplicate actor row or an egg with an unavailable cast coordinate", () => {
  const run = enter();
  run.log(100, combatInput.cast("7ADF", administrator));
  expect(run.log(2000, northInward).alerts).toEqual([]);
  expect(run.log(2001, salvoEgg(alpha, -290, -300, -Math.PI / 2)).alerts).toEqual([]);
  expect(run.log(2002, salvoEgg(eastEgg, "", -300, Math.PI)).alerts).toEqual([]);
});

it("retires a Salvo with incomplete evidence before the next pair without start or cleanup", () => {
  const run = enter();
  run.log(100, combatInput.cast("7ADF", administrator));
  expect(run.log(2000, northInward).alerts).toEqual([]);
  expect(run.log(2001, salvoEgg(eastEgg, "", -300, -Math.PI / 2)).alerts).toEqual([]);
  const newEastEgg = { ...alpha, id: "40000016" };
  const newNorthEgg = { ...alpha, id: "40000017" };
  expect(run.log(33000, salvoEgg(newEastEgg, -290, -300, -Math.PI / 2)).alerts).toEqual([]);
  expect(run.log(33001, salvoEgg(newNorthEgg, -300, -310, 0)).alerts).toEqual([]);
});

it("discards an unpaired egg when a second Salvo starts without cleanup", () => {
  const run = enter();
  run.log(100, combatInput.cast("7ADF", administrator));
  run.log(2000, northInward);

  run.log(31000, combatInput.cast("7ADF", administrator));
  expect(run.log(33000, eastInward).alerts).toEqual([]);
  expect(run.log(33001, northInward).alerts).toMatchObject([
    { messageKey: "betweenEggs", values: { safe: "NE" } },
  ]);
});

it("cannot pair an old Salvo egg with a later use when its opener and cleanup are missing", () => {
  const run = enter();
  run.log(100, combatInput.cast("7ADF", administrator));
  run.log(2000, northInward);
  const west = { ...alpha, id: "40000016" };
  const south = { ...alpha, id: "40000017" };
  expect(run.log(32000, salvoEgg(west, -310, -300, Math.PI / 2)).alerts).toEqual([]);
  expect(run.log(32001, salvoEgg(south, -300, -290, Math.PI)).alerts).toEqual([]);
});

it.each([
  [3499, [{ messageKey: "betweenEggs", values: { safe: "NE" } }]],
  [3500, []],
] as const)("requires two simultaneously active Salvo casts at %s ms", (secondAtMs, alerts) => {
  const run = enter();
  run.log(100, combatInput.cast("7ADF", administrator));
  run.log(2000, northInward);
  expect(run.log(secondAtMs, eastInward).alerts).toMatchObject(alerts);
});

it.each(["260 104:0:1:0:1", "Director 21:80034E6C:4000000F:B5D:00:00:00"])(
  "clears interrupted Salvo evidence on %s",
  (reset) => {
    const run = enter();
    run.log(50, "260 104:0:0:0:0");
    run.log(100, combatInput.cast("7ADF", administrator));
    run.log(2000, northInward);
    run.log(3000, reset);
    expect(run.log(4000, eastInward).alerts).toEqual([]);
    expect(run.log(4001, northInward).alerts).toEqual([]);
  },
);
