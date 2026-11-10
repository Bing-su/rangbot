import { combatInput } from "$project/tests/helpers/combat-input";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { inputAdapter } from "$src/engine/input/input-adapter";
import { replay } from "$src/engine/replay";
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
    return replay.runOrdered(registration.encounter, sourceId, [
      { ...combatInput.zone(1, 0, "52F"), sourceId },
      ...observations.map(([elapsedMs, body], index) => ({
        ...combatInput.log(index + 2, elapsedMs, body),
        sourceId,
        sequence: index + 2,
        elapsedMs,
        imported: false,
      })),
    ]);
  };

describe("R12S partial reaction port", () => {
  it.each([
    ["B4D7", "global.bigAoe", "alert", 4700],
    ["B9C3", "global.aoe", "info", 3000],
    ["B9C4", "global.aoe", "info", 3000],
    ["B4C6", "global.bigAoe", "alert", 3000],
    ["B4C3", "global.bigAoe", "alert", 3000],
    ["B528", "global.bigAoe", "alert", 3000],
    ["B509", "global.bigAoe", "alert", 4700],
    ["B529", "global.spread", "alert", 3000],
    ["BEC0", "baitPuddles", "info", 3000],
    ["B533", "global.aoe", "info", 4700],
  ] as const)(
    "preserves %s filters, severity and duration",
    (ability, messageKey, severity, durationMs) => {
      for (const source of ["Lindwurm", "린드블룸"]) {
        const { current } = run([[100, cast(ability, source)]]);
        expect(current.session.alerts).toMatchObject([
          { messageKey, severity, durationMs, speechKey: messageKey },
        ]);
        expect(current.session.contentFailures).toEqual([]);
      }
      expect(run([[100, cast(ability, "Other")]]).current.session.alerts).toEqual([]);
    },
  );

  it("keeps the second Hell on the clone and suppresses each Hell independently", () => {
    const { current, frames } = run([
      [100, cast("B533")],
      [200, cast("B533")],
      [300, cast("B535", "Lindwurm")],
      [400, cast("B535", "인간형 분열체")],
      [500, cast("B535", "Lindschrat")],
    ]);
    expect(frames[2]?.state.session.alerts).toEqual([]);
    expect(frames[3]?.state.session.alerts).toEqual([]);
    expect(frames[4]?.state.session.alerts).toMatchObject([
      { messageKey: "global.bigAoe", severity: "info", durationMs: 4700 },
    ]);
    expect(current.session.alerts).toEqual([]);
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
      expect(frames[2]?.state.session.alerts).toMatchObject([
        { messageKey: tower, durationMs: 10000 },
      ]);
      expect(frames[3]?.state.session.alerts).toMatchObject([{ messageKey: cardinal }]);
      expect(frames[4]?.state.session.alerts).toEqual([]);
      expect(frames[5]?.state.session.alerts).toMatchObject([{ messageKey: intercardinal }]);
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
      const { current } = run([...prefix, [100, cast("B4A1")]]);
      expect(current.session.alerts).toEqual([]);
      expect(current.session.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
    }
    expect(run([[1, gain("DE6", "436")]]).current.session.alerts).toEqual([]);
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
    if (rot) {
      observations.push([200, gain("129B")]);
    }
    observations.push([300, action(ability, "린드블룸")]);
    expect(run(observations).current.session.alerts).toMatchObject([
      { messageKey, severity: "alert" },
    ]);
    expect(run([[100, action(ability)]]).current.session.alerts).toMatchObject([
      { messageKey: ability === "B49A" ? "global.dirW" : "global.dirE" },
    ]);
    expect(
      run([
        [0, player],
        [100, cast("BEC0")],
        [200, gain("129B", "00", "10FF0002")],
        [300, action(ability)],
      ]).current.session.alerts,
    ).toMatchObject([{ messageKey: ability === "B49A" ? "safeWest" : "safeEast" }]);
  });

  it.each(["12A1", "12A3"])("keeps %s display and speech separate", (effect) => {
    const prefix = effect === "12A1" ? "mutationAlpha" : "mutationBeta";
    expect(
      run([
        [0, player],
        [100, gain(effect)],
      ]).current.session.alerts,
    ).toMatchObject([{ messageKey: prefix, speechKey: `${prefix}Speech`, severity: "info" }]);
    expect(run([[100, gain(effect)]]).current.session.alerts).toEqual([]);
  });

  it("uses the observed Hot-blooded duration and alarm severity only on self", () => {
    expect(
      run([
        [0, player],
        [100, gain("12A0", "00", "10FF0001", 5)],
      ]).current.session.alerts,
    ).toMatchObject([{ messageKey: "global.stopMoving", severity: "alarm", durationMs: 5000 }]);
    expect(
      run([
        [0, player],
        [100, gain("12A0", "00", "10FF0002", 5)],
      ]).current.session.alerts,
    ).toEqual([]);
  });

  it("warns on the resolved Refreshing Overkill and permits it again after a wipe", () => {
    const { frames, current } = run([
      [0, cast("B538")],
      [100, action("B539")],
      [200, action("B539")],
      [300, "Director 21:80034E6C:4000000F:B5D:00:00:00"],
      [400, action("B539")],
    ]);
    expect(frames[1]?.state.session.alerts).toEqual([]);
    expect(frames[2]?.state.session.alerts).toMatchObject([
      { messageKey: "global.bigAoe", durationMs: 5000 },
    ]);
    expect(frames[3]?.state.session.alerts).toEqual([]);
    expect(current.session.alerts).toMatchObject([{ messageKey: "global.bigAoe" }]);
  });

  it("clears phase, personal evidence and suppression on lifecycle invalidation", () => {
    for (const kind of ["reset", "sourceLost", "wipe", "zone"] as const) {
      const { current } = run([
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
      const cleared = inputAdapter.step(current, {
        ...invalidation,
        sourceId: "r12s-test",
        sequence: 6,
        elapsedMs: 400,
      });
      expect(cleared.state.session.sharedState).toEqual({});
      expect(cleared.state.session.alerts).toEqual([]);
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
