import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-raid-r12s");
if (registration === undefined) {
  throw new Error("Missing R12S registration");
}

const player = "ChangePrimaryPlayer 02:10FF0001:Player",
  cast = (ability: string, source = "Lindwurm") =>
    combatInput.cast(ability, { id: "40000001", name: source }),
  gain = (effect: string, count = "00", target = "10FF0001", seconds = 10) =>
    combatInput.gain(
      effect,
      { id: "40000001", name: "Lindwurm" },
      { id: target, name: "Player" },
      count,
      seconds,
    ),
  action = (ability: string, source = "Lindwurm") =>
    combatInput.action(ability, { id: "40000001", name: source }),
  run = (observations: readonly (readonly [number, string])[]) => {
    const sourceId = "r12s-test";
    return runEncounter(
      registration.encounter,
      [
        combatInput.zone(1, 0, "52F"),
        ...observations.map(([elapsedMs, body], index) =>
          combatInput.log(index + 2, elapsedMs, body),
        ),
      ],
      sourceId,
    );
  };

describe("R12S cut-start recovery", () => {
  it.each([
    { id: "B4F2", source: "Lindwurm", phase: "idyllic", vision: 3 },
    { id: "B51C", source: "Lindwurm", phase: "idyllic", vision: 5 },
    { id: "B51E", source: "Lindschrat", phase: "reenactment2", vision: 8 },
    { id: "B51E", source: "인간형 분열체", phase: "reenactment2", vision: 8 },
  ])(
    "recovers both timeline and trigger progress from a cut start at $id from $source",
    ({ id, source, phase, vision }) => {
      const { session: current } = run([[100, action(id, source)]]);
      expect(current.structured?.frame.phaseId).toBe("p2/main");
      expect(current.sharedState).toMatchObject({ phase, idyllic: { vision } });
      expect(current.alerts).toEqual([]);
      expect(current.contentFailures).toEqual([]);
    },
  );

  it("retains final progress and forecasts across duplicate and earlier recovery signals", () => {
    const recovered = run([[100, action("B51E", "Lindschrat")]]);
    const generation = recovered.session.structured?.frame.generation;
    const forecast = recovered
      .upcoming()
      .find((row) => row.id.endsWith("/clone-mana-burst-x2-occurrence-2"));
    expect(forecast?.remainingMs).toBe(1200);
    recovered.log(100, action("B51E", "Lindschrat"));
    recovered.log(200, action("B4F2"));
    const current = recovered.log(300, action("B51C"));
    expect(current.sharedState).toMatchObject({ phase: "reenactment2", idyllic: { vision: 8 } });
    expect(current.structured?.frame.generation).toBe(generation);
    expect(current.alerts).toEqual([]);
  });

  it("uses personal evidence received after a Meteor cut start for subsequent tower advice", () => {
    const recovered = run([
      [0, player],
      [100, action("B4F2")],
      [200, gain("1044")],
    ]);
    expect(recovered.session.alerts).toMatchObject([
      { messageKey: "idyllicFireEarthTowerLater", dueMs: 200, severity: "info" },
    ]);
    expect(recovered.tick(300).alerts).toEqual([]);
  });
});

it("opens the first Replication on its cast during an observed pull", () => {
  const fight = run([
    [0, "260 104:0:0:1:1"],
    [1, "260 104:0:1:0:1"],
    [450000, "Director 21:80000000:80000027:15:02:330A:00"],
    [460200, cast("B528")],
    [465200, action("B528")],
  ]);
  const first = fight.log(473500, cast("B4D8"));
  expect(first.sharedState).toMatchObject({ phase: "replication1", replicationCounter: 1 });
  const hit = fight.log(477500, action("B4D8"));
  expect(hit.sharedState).toMatchObject({ phase: "replication1", replicationCounter: 1 });
  fight.log(490000, action("B4DC"));
  const staging = fight.log(
    535000,
    "AddCombatant 03:400000AB:Understudy:00:64:0000:00::14381:19201:1:1:0:0:0:0:100:100:0:0",
  );
  expect(staging.sharedState).toMatchObject({ phase: "replication2", replicationCounter: 1 });
  const second = fight.log(550000, cast("B4D8"));
  expect(second.sharedState).toMatchObject({ phase: "replication2", replicationCounter: 2 });
  expect(fight.failures).toEqual([]);
});

describe("R12S partial reaction port", () => {
  it("keeps a bare repeated Replication unknown and recovers from Winged Scourge", () => {
    const { session: current, frames } = run([
      [100, cast("B4D8")],
      [1300, cast("B4D8")],
      [1400, action("B4DC")],
      [2500, cast("B4D8")],
      [2600, action("B4DC")],
    ]);
    expect(frames[2]?.sharedState).toMatchObject({ phase: "doorboss", replicationCounter: null });
    expect(frames[3]?.sharedState).toMatchObject({ phase: "replication1", replicationCounter: 1 });
    expect(current.sharedState).toMatchObject({ phase: "replication1", replicationCounter: 1 });
  });

  it("does not infer replication progress from Idyllic Dream or repeated Replication starts", () => {
    const { session: current } = run([
      [100, cast("B509")],
      [200, cast("B4D8")],
      [1300, cast("B4D8")],
    ]);
    expect(current.sharedState).toMatchObject({ phase: "idyllic", replicationCounter: null });
  });

  it("does not restart early replication tracking from Staging during Idyllic", () => {
    const { session: current } = run([
      [100, action("B509")],
      [150, cast("B4E1")],
      [200, cast("B4D8")],
      [300, cast("B509")],
      [1400, cast("B4D8")],
      [1500, action("B509")],
    ]);
    expect(current.sharedState).toMatchObject({ phase: "idyllic", replicationCounter: null });
  });

  it("does not assign an unobserved reenactment or advance twice on its cast and action", () => {
    const { session: current, frames } = run([
      [100, action("B4EC")],
      [200, cast("B4EC")],
      [300, action("B509")],
      [1400, cast("B4EC")],
      [1500, action("B4EC")],
      [2600, cast("B4EC")],
    ]);
    expect(frames[2]?.sharedState?.phase).toBe("doorboss");
    expect(frames[4]?.sharedState?.phase).toBe("reenactment2");
    expect(current.sharedState?.phase).toBe("reenactment2");
  });

  it.each([
    ["BEC0", "curtainCall"],
    ["B4C6", "slaughtershed"],
    ["B509", "idyllic"],
  ])("recovers %s from its action without repeating the cast warning", (ability, phase) => {
    for (const source of ["Lindwurm", "린드블룸"]) {
      const { session: current } = run([[100, action(ability, source)]]);
      expect(current.sharedState?.phase).toBe(phase);
      expect(current.alerts).toEqual([]);
    }
    expect(run([[100, action(ability, "Other")]]).session.sharedState?.phase).not.toBe(phase);
  });

  it("uses observed personal evidence after recovering curtain call", () => {
    const { session: current } = run([
      [0, player],
      [100, action("BEC0")],
      [200, gain("129B")],
      [300, action("B49A")],
    ]);
    expect(current.alerts).toMatchObject([{ messageKey: "getHitEast", dueMs: 300 }]);
  });

  it("collects a dodge after recovering slaughtershed and preserves it across duplicate transitions", () => {
    const { session: current } = run([
      [100, action("B4C6")],
      [200, action("B4CB")],
      [300, action("B4C6")],
      [400, action("BEC0")],
      [500, action("B4D4")],
    ]);
    expect(current.sharedState?.phase).toBe("slaughtershed");
    expect(current.alerts).toMatchObject([
      { messageKey: "global.rightThenLeft", dueMs: 500, durationMs: 5500 },
    ]);
  });

  it("keeps later progress across stale transitions and recovers anew after wipe", () => {
    const { session: current, frames } = run([
      [100, action("B509")],
      [200, cast("B4C6")],
      [300, action("BEC0")],
      [400, "Director 21:80000000:4000000F:00:00:00:00"],
      [500, action("BEC0")],
    ]);
    expect(frames[3]?.sharedState?.phase).toBe("idyllic");
    expect(frames[4]?.sharedState).toEqual({});
    expect(current.sharedState?.phase).toBe("curtainCall");
    expect(current.sharedState?.hasRot).toBeNull();
  });

  it.each([
    ["B4D7", "global.bigAoe", "alert", 4700],
    ["B9C3", "global.aoe", "info", 3000],
    ["B9C4", "global.aoe", "info", 3000],
    ["B4C6", "global.bigAoe", "alert", 3000],
    ["B4C3", "global.bigAoe", "alert", 3000],
    ["B528", "global.bigAoe", "alert", 3000],
    ["B509", "global.bigAoe", "alert", 4700],
    ["B529", "global.spread", "info", 3000],
    ["BEC0", "baitPuddles", "info", 3000],
    ["B533", "global.aoe", "info", 4700],
  ] as const)(
    "preserves %s filters, severity and duration",
    (ability, messageKey, severity, durationMs) => {
      for (const source of ["Lindwurm", "린드블룸"]) {
        const { session: current } = run([[100, cast(ability, source)]]);
        expect(current.alerts).toMatchObject([
          { messageKey, severity, durationMs, speechKey: messageKey },
        ]);
        expect(current.contentFailures).toEqual([]);
      }
      expect(run([[100, cast(ability, "Other")]]).session.alerts).toEqual([]);
    },
  );

  it("keeps the second Hell on the clone and suppresses each Hell independently", () => {
    const { session: current, frames } = run([
      [100, cast("B533")],
      [200, cast("B533")],
      [300, cast("B535", "Lindwurm")],
      [400, cast("B535", "인간형 분열체")],
      [500, cast("B535", "Lindschrat")],
    ]);
    expect(frames[2]?.alerts).toEqual([]);
    expect(frames[3]?.alerts).toEqual([]);
    expect(frames[4]?.alerts).toMatchObject([
      { messageKey: "global.bigAoe", severity: "info", durationMs: 4700 },
    ]);
    expect(current.alerts).toEqual([]);
  });

  it.each([
    ["436", "frontTower", "global.dirS", "global.dirSW"],
    ["437", "rightTower", "global.dirW", "global.dirNW"],
    ["438", "rearTower", "global.dirN", "global.dirNE"],
    ["439", "leftTower", "global.dirE", "global.dirSE"],
  ])(
    "uses personal DE6 count %s for both entrance patterns",
    (count, tower, cardinal, intercardinal) => {
      const { frames } = run([
        [0, player],
        [100, gain("DE6", count)],
        [200, cast("B4A1")],
        [5199, cast("B4A2")],
        [5200, cast("B4A2")],
      ]);
      expect(frames[2]?.alerts).toMatchObject([{ messageKey: tower, durationMs: 10000 }]);
      expect(frames[3]?.alerts).toMatchObject([{ messageKey: cardinal }]);
      expect(frames[4]?.alerts).toEqual([]);
      expect(frames[5]?.alerts).toMatchObject([{ messageKey: intercardinal }]);
    },
  );

  it("does not invent tower directions without known personal evidence", () => {
    for (const prefix of [
      [],
      [
        [0, player],
        [1, gain("DE6", "FFF")],
      ],
      [
        [0, player],
        [1, gain("DE6", "436", "10FF0002")],
      ],
    ] as const) {
      const { session: current } = run([...prefix, [100, cast("B4A1")]]);
      expect(current.alerts).toEqual([]);
      expect(current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
    }
    expect(run([[1, gain("DE6", "436")]]).session.alerts).toEqual([]);
  });

  it.each([
    ["B49A", false, "safeWest"],
    ["B49B", false, "safeEast"],
    ["B49A", true, "getHitEast"],
    ["B49B", true, "getHitWest"],
  ] as const)("selects Curtain Call cleave %s with rot=%s", (ability, rot, messageKey) => {
    const observations: [number, string][] = [
      [0, player],
      [100, cast("BEC0")],
    ];
    observations.push([200, gain(rot ? "129B" : "1299")]);
    observations.push([300, action(ability, "린드블룸")]);
    expect(run(observations).session.alerts).toMatchObject([{ messageKey, severity: "alert" }]);
    expect(run([[100, action(ability)]]).session.alerts).toMatchObject([
      { messageKey: ability === "B49A" ? "global.dirW" : "global.dirE" },
    ]);
    expect(
      run([
        [0, player],
        [100, cast("BEC0")],
        [200, gain("129B", "00", "10FF0002")],
        [300, action(ability)],
      ]).session.alerts,
    ).toMatchObject([{ messageKey: ability === "B49A" ? "rotUnknownEast" : "rotUnknownWest" }]);
  });

  it.each(["B49A", "B49B"])(
    "keeps conditional advice for %s when the personal debuff is missing",
    (ability) => {
      const { session: current } = run([
        [0, player],
        [50, gain("1299")],
        [1000, action("BEC0")],
        [1300, action(ability)],
      ]);
      expect(current.alerts).toMatchObject([
        { messageKey: ability === "B49A" ? "rotUnknownEast" : "rotUnknownWest", dueMs: 1300 },
      ]);
      expect(current.ruleTrace).toContainEqual(
        expect.objectContaining({ reason: "insufficientEvidence" }),
      );
    },
  );

  it.each(["en", "ko"])("renders conditional cleave advice in %s", async (language) => {
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "rotUnknownEast")).toMatchObject({
      text:
        language === "en"
          ? "Spread — East Cleave: Rot In, Others Out"
          : "산개 — 동쪽 부채꼴: 치사세포는 맞기, 나머지는 피하기",
    });
    expect(content.translate(i18n, "rotUnknownWest")).toMatchObject({
      text:
        language === "en"
          ? "Spread — West Cleave: Rot In, Others Out"
          : "산개 — 서쪽 부채꼴: 치사세포는 맞기, 나머지는 피하기",
    });
  });

  it.each(["12A1", "12A3"])("keeps %s display and speech separate", (effect) => {
    const prefix = effect === "12A1" ? "mutationAlpha" : "mutationBeta";
    expect(
      run([
        [0, player],
        [100, gain(effect)],
      ]).session.alerts,
    ).toMatchObject([{ messageKey: prefix, speechKey: `${prefix}Speech`, severity: "info" }]);
    expect(run([[100, gain(effect)]]).session.alerts).toEqual([]);
  });

  it("uses the observed Hot-blooded duration and alarm severity only on self", () => {
    expect(
      run([
        [0, player],
        [100, gain("12A0", "00", "10FF0001", 5)],
      ]).session.alerts,
    ).toMatchObject([{ messageKey: "global.stopMoving", severity: "alarm", durationMs: 5000 }]);
    expect(
      run([
        [0, player],
        [100, gain("12A0", "00", "10FF0002", 5)],
      ]).session.alerts,
    ).toEqual([]);
  });

  it("warns on the resolved Refreshing Overkill and permits it again after a wipe", () => {
    const { frames, session: current } = run([
      [0, cast("B538")],
      [100, action("B539")],
      [200, action("B539")],
      [300, "Director 21:80034E6C:4000000F:B5D:00:00:00"],
      [400, action("B539")],
    ]);
    expect(frames[1]?.alerts).toEqual([]);
    expect(frames[2]?.alerts).toMatchObject([{ messageKey: "global.bigAoe", durationMs: 5000 }]);
    expect(frames[3]?.alerts).toEqual([]);
    expect(current.alerts).toMatchObject([{ messageKey: "global.bigAoe" }]);
  });

  it("clears phase, personal evidence and suppression on lifecycle invalidation", () => {
    for (const kind of ["reset", "sourceLost", "wipe", "zone"] as const) {
      const result = run([
        [0, player],
        [100, cast("BEC0")],
        [200, gain("129B")],
        [300, gain("DE6", "436")],
      ]);
      const invalidation =
        kind === "wipe" || kind === "zone"
          ? {
              kind: "log",
              imported: false,
              line: `[12:00:00.000] ${kind === "wipe" ? "Director 21:80034E6C:4000000F:B5D:00:00:00" : "Territory 01:123:Other"}`,
            }
          : { kind };
      const cleared = result.next({
        ...invalidation,
        elapsedMs: 400,
      });
      expect(cleared.sharedState).toEqual({});
      expect(cleared.alerts).toEqual([]);
    }
  });

  it("translates Korean speech independently of the English UI", async () => {
    const instance = await content.createI18n("en", registration.catalogs);
    expect(content.translate(instance, "mutationAlpha", { language: "ko" })).toMatchObject({
      text: "변이세포 α 대상자",
    });
    expect(content.translate(instance, "mutationAlphaSpeech", { language: "ko" })).toMatchObject({
      text: "변이세포 알파 대상자",
    });
  });
});
