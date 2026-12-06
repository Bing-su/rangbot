import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const boss = { id: "40000001", name: "Zodiark" };
const timestamp = "2026-11-27T00:00:00.0000000+00:00";
const checksum = "0123456789abcdef";

function cast(ability: string, source = boss, x = 100, y = 100) {
  return `20|${timestamp}|${source.id}|${source.name}|${ability}|Action|E0000000||5.000|${x}|${y}|0|0|${checksum}`;
}

function mapEffect(location: string, flags = "00200010") {
  return `257|${timestamp}|800375A9|${flags}|${location}|F3|0000|${checksum}`;
}

function tether(id: "00A4" | "00AB", portalId: string) {
  return `35|${timestamp}|${boss.id}|${boss.name}|${portalId}|Arcane Sigil|0000|0000|${id}|0000|0000|0000|${checksum}`;
}

function sigil(id: string) {
  return { id, name: "Arcane Sigil" };
}

const westSigil = sigil("40000002");
const eastSigil = sigil("40000003");
const middleSigil = sigil("40000004");

function registered() {
  const encounter = registry.find(({ id }) => id === "ew-trial-zodiark-ex");
  if (encounter === undefined) {
    throw new Error("Missing Zodiark Extreme");
  }
  return encounter;
}

function driver(observedPull = true) {
  const run = encounterDriver(registered(), "zodiark-ex");
  run.next(combatInput.zone(1, 0, "3E1"));
  if (observedPull) {
    run.log(0, "260 104:0:0:1:0");
  }
  return run;
}

it("keeps the current Paradeigma animals when an earlier target row arrives", () => {
  const run = driver();
  run.log(1000, combatInput.action("67BF", boss, { actionSequence: "A1" }));
  run.log(2000, combatInput.action("67BF", boss, { actionSequence: "A2" }));
  run.log(2001, mapEffect("09"));
  const trailing = combatInput.action("67BF", boss, {
    actionSequence: "0000a1",
    targetIndex: 1,
    targetCount: 2,
  });
  expect(run.log(2002, trailing).sharedState).toMatchObject({
    paradeigmaNumber: 2,
    animalLocations: ["09"],
  });
});

type ReplayCase = {
  name: string;
  observedPull?: boolean;
  inputs: readonly (readonly [atMs: number, line?: string])[];
  expected: readonly (readonly [
    atMs: number,
    en: string,
    ko: string,
    severity: "alert" | "info",
    durationMs?: number,
  ])[];
};

const cases: ReplayCase[] = [
  {
    name: "rotates the third Paradeigma immediately and waits for the fifth Paradeigma firebar",
    inputs: [
      [21000, combatInput.action("67BF", boss)],
      [81800, combatInput.action("67BF", boss)],
      [116300, combatInput.action("67BF", boss)],
      [116400, mapEffect("0D")],
      [116500, mapEffect("0F")],
      [130000, cast("6662")],
      [155900, combatInput.action("67BF", boss)],
      [390900, combatInput.action("67BF", boss)],
      [391000, mapEffect("15")],
      [391050, mapEffect("18")],
      [391100, mapEffect("0A")],
      [391150, mapEffect("0B")],
      [400400, cast("6662")],
      [401100, mapEffect("05", "00400020")],
      [401399],
      [401400],
    ],
    expected: [
      [21000, "Under NW Quetzalcoatl", "북동쪽 새 밑으로", "alert"],
      [130000, "Inside North", "북쪽 안", "alert"],
      [401400, "NE bird (lean SE)", "북동쪽 새, (약간 남동쪽으로)", "alert"],
    ],
  },
  {
    name: "batches front lasers and switches direction only at the first impact",
    inputs: [
      [369300, cast("67E4", westSigil, 80, 90)],
      [369350, cast("67E4", eastSigil, 120, 90)],
      [369370, cast("67E4", middleSigil, 100, 120)],
      [369499],
      [369500],
      [374100, cast("67E4", middleSigil, 100, 90)],
      [374300],
      [374900, combatInput.action("67E4", westSigil)],
      [374950, combatInput.action("67E4", eastSigil)],
      [377900, combatInput.action("67E4", middleSigil)],
    ],
    expected: [
      [369500, "middle (for laser)", "중앙 (레이저 피하기)", "alert", 4000],
      [374900, "sides (for laser)", "양옆 (레이저 피하기)", "alert"],
    ],
  },
  {
    name: "recovers the fifth Paradeigma and seven-hit Styx after joining at the adds clear",
    observedPull: false,
    inputs: [
      [214400, combatInput.action("67E9", boss)],
      [290900, combatInput.action("67BF", boss)],
      [291000, mapEffect("15")],
      [291050, mapEffect("18")],
      [291100, mapEffect("0A")],
      [291150, mapEffect("0B")],
      [300400, cast("6662")],
      [301100, mapEffect("05", "00400020")],
      [301399],
      [301400],
      [381900, cast("67F3")],
      [415500, cast("63A9")],
    ],
    expected: [
      [301400, "NE bird (lean SE)", "북동쪽 새, (약간 남동쪽으로)", "alert"],
      [381900, "Stack x7", "쉐어 7번", "alert"],
      [415500, "Double fists", "양 옆 큰 원형 장판", "alert"],
    ],
  },
  {
    name: "predicts two different Eclipse routes and advances once per explosion",
    inputs: [
      [340000, cast("67C3")],
      [350000, mapEffect("06", "00020001")],
      [351000, mapEffect("07", "00200010")],
      [352000, mapEffect("08", "00800040")],
      [364700, combatInput.action("67E7", boss)],
      [364710, combatInput.action("67E7", boss)],
      [368700, combatInput.action("67E7", boss)],
      [372700, combatInput.action("67E7", boss)],
      [530000, cast("67C3")],
      [540000, mapEffect("06", "10000800")],
      [541000, mapEffect("07", "00800040")],
      [552800, combatInput.action("67E7", boss)],
      [556800, combatInput.action("67E7", boss)],
      [560800, combatInput.action("67E7", boss)],
    ],
    expected: [
      [350000, "West", "서쪽", "alert"],
      [351000, "West > Middle > Northeast", "서쪽 > 중앙 > 북동쪽", "info", 19000],
      [364700, "Middle", "중앙", "alert"],
      [368700, "Northeast", "북동쪽", "alert"],
      [540000, "Northwest", "북서쪽", "alert"],
      [541000, "Northwest > West > North", "북서쪽 > 서쪽 > 북쪽", "info", 19000],
      [552800, "West", "서쪽", "alert"],
      [556800, "North", "북쪽", "alert"],
    ],
  },
];

it.each(cases)("$name", async ({ observedPull, inputs, expected }) => {
  const run = driver(observedPull);
  for (const [atMs, line] of inputs) {
    if (line === undefined) {
      run.tick(atMs);
    } else {
      run.log(atMs, line);
    }
  }
  expect(run.failures).toEqual([]);

  const translator = await content.createI18n("en", registered().catalogs);
  const rendered = run.alerts.map(
    ({ dueMs, messageKey, speechKey, values, severity, durationMs }) => {
      const en = content.translate(translator, messageKey, { values, language: "en" }).text;
      const ko = content.translate(translator, messageKey, { values, language: "ko" }).text;
      expect(content.translate(translator, speechKey ?? "", { values, language: "en" }).text).toBe(
        en,
      );
      expect(content.translate(translator, speechKey ?? "", { values, language: "ko" }).text).toBe(
        ko,
      );
      return { atMs: dueMs, en, ko, severity, durationMs };
    },
  );
  expect(rendered).toEqual(
    expected.map(([atMs, en, ko, severity, durationMs = 3000]) => ({
      atMs,
      en,
      ko,
      severity,
      durationMs,
    })),
  );
});

it("does not reuse the previous portal's direction when the tether target is unavailable", async () => {
  const run = driver();
  const first = run.log(1000, tether("00A4", westSigil.id));
  run.reply(1000, run.request(first), {
    kind: "positions",
    positions: [{ actorId: westSigil.id, sampledAtMs: 1000, x: 80, y: 100 }],
  });
  expect(run.alerts).toHaveLength(1);
  const alert = run.alerts[0];
  const translator = await content.createI18n("en", registered().catalogs);
  expect(
    content.translate(translator, alert?.messageKey ?? "", { values: alert?.values }).text,
  ).toBe("West Cone");

  const second = run.log(2000, tether("00AB", eastSigil.id));
  expect(second.alerts).toEqual([]);
  run.reply(2000, run.request(second), { kind: "unavailable" });
  expect(run.alerts).toHaveLength(1);
  expect(run.failures).toEqual([]);
});

it.each([westSigil, eastSigil])(
  "keeps the early center cast separate when only the outside ray from $id is observed",
  (outer) => {
    const run = driver();
    run.log(369300, cast("67E4", outer, outer === westSigil ? 80 : 120, 90));
    expect(run.tick(369500).alerts).toEqual([]);
    run.log(374100, cast("67E4", middleSigil, 100, 90));
    expect(run.tick(374300).alerts).toEqual([]);
    expect(run.log(374900, combatInput.action("67E4", outer)).alerts).toEqual([]);
    expect(run.log(377900, combatInput.action("67E4", middleSigil)).alerts).toEqual([]);

    run.log(643000, cast("67E4", middleSigil, 100, 90));
    expect(run.tick(643200).alerts).toMatchObject([{ messageKey: "laserSides" }]);
    run.log(647700, cast("67E4", westSigil, 80, 90));
    run.log(647720, cast("67E4", eastSigil, 120, 90));
    expect(run.tick(647900).alerts).toEqual([]);
    expect(run.log(648500, combatInput.action("67E4", middleSigil)).alerts).toMatchObject([
      { messageKey: "laserMiddle" },
    ]);
    expect(run.failures).toEqual([]);
  },
);
