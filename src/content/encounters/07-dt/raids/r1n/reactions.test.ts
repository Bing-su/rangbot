import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import type { InputFixture } from "$project/tests/helpers/input-fixture";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { assert, integer, property } from "fast-check";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-raid-r1n");
if (registration === undefined) {
  throw new Error("Missing R1N registration");
}
const log = combatInput.log,
  cast = (
    sequence: number,
    elapsedMs: number,
    ability: string,
    source = "Black Cat",
    targetId = "E0000000",
    target = "",
  ) =>
    log(
      sequence,
      elapsedMs,
      combatInput.cast(ability, { id: "40000001", name: source }, { id: targetId, name: target }),
    ),
  position = (sequence: number, elapsedMs: number, x: number, y = 105, id = "40000001") =>
    log(sequence, elapsedMs, `271 10F:${id}:0:00:00:${x}:${y}:0`),
  heading = (sequence: number, elapsedMs: number, angle: number) =>
    log(sequence, elapsedMs, `263 107:40000001:9311:100:100:0:${angle}`),
  tick = combatInput.tick,
  run = (inputs: readonly Record<string, InputFixture>[]) =>
    runEncounter(registration.encounter, [combatInput.zone(1, 0, "4C9"), ...inputs]),
  player = log(2, 0, "ChangePrimaryPlayer 02:10FF0001:Player");

describe("R1N reaction source parity", () => {
  it.each([
    ["9309", "global.leftThenRight", "alert", 9500],
    ["930C", "global.rightThenLeft", "alert", 9500],
    ["9340", "global.aoe", "info", 3000],
    ["931D", "global.knockback", "alert", 3000],
    ["931F", "leapingWestWestEast", "info", 10500],
    ["9320", "leapingWestEastWest", "info", 10500],
    ["9321", "leapingEastWestEast", "info", 10500],
    ["9322", "leapingEastEastWest", "info", 10500],
  ] as const)("ports %s in both log languages", (ability, messageKey, severity, durationMs) => {
    for (const source of ["Black Cat", "블랙 캣"]) {
      expect(run([cast(2, 100, ability, source)]).session.alerts).toMatchObject([
        { messageKey, severity, durationMs, speechKey: messageKey },
      ]);
    }
    expect(run([cast(2, 100, ability, "Other")]).session.alerts).toEqual([]);
  });

  it.each(["Black Cat", "Copy Cat", "블랙 캣", "카피 캣"])(
    "calls Elevate only for the identified local target (%s)",
    (source) => {
      expect(
        run([player, cast(3, 100, "9317", source, "10FF0001", "Player")]).session.alerts,
      ).toMatchObject([{ messageKey: "uncrackedTile", severity: "info" }]);
      expect(run([cast(2, 100, "9317", source, "10FF0001", "Player")]).session.alerts).toEqual([]);
      expect(
        run([player, cast(3, 100, "9317", source, "10FF0002", "Player")]).session.alerts,
      ).toEqual([]);
    },
  );

  it.each(["934A", "933C", "9319"])("preserves targeted response branches for %s", (ability) => {
    const prefix = ability === "934A" ? "tankBuster" : "stack",
      self = run([player, cast(3, 100, ability, "Black Cat", "10FF0001", "Player")]),
      other = run([player, cast(3, 100, ability, "Black Cat", "10FF0002", "Other Player")]);
    expect(self.session.alerts).toMatchObject([
      { messageKey: `global.${prefix}OnYou`, severity: "alert" },
    ]);
    expect(other.session.alerts).toMatchObject([
      {
        messageKey: `global.${prefix}OnPlayer`,
        severity: ability === "934A" ? "info" : "alert",
        values: { player: "Other Player" },
      },
    ]);
  });

  it.each([
    ["19", "alert"],
    ["24", "alert"],
    ["20", "info"],
  ] as const)("uses job %s for an untargeted tankbuster", (job, severity) => {
    const stats = log(
      3,
      0,
      `PlayerStats 0C:${job}:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6`,
    );
    expect(run([player, stats, cast(4, 100, "934A")]).session.alerts).toMatchObject([
      { messageKey: "global.tankBuster", severity },
    ]);
    expect(
      run([player, stats, cast(4, 100, "934A", "Black Cat", "40000001", "Black Cat")]).session
        .alerts,
    ).toMatchObject([{ messageKey: "global.tankBuster", severity }]);
  });

  it("keeps generic warnings when target or role evidence is unavailable", () => {
    expect(run([cast(2, 100, "934A")]).session.alerts).toMatchObject([
      { messageKey: "global.tankBuster", severity: "info" },
    ]);
    expect(run([cast(2, 100, "933C")]).session.alerts).toMatchObject([
      { messageKey: "global.stackMarker", severity: "alert" },
    ]);
  });

  it.each([
    [95, "mouserStay"],
    [105, "mouserReturn"],
  ] as const)("reads tile %s at the 200 ms deadline", (x, messageKey) => {
    const result = run([cast(2, 100, "996B"), position(3, 299, x), tick(4, 299), tick(5, 300)]);
    expect(result.frames[3]?.alerts).toEqual([]);
    expect(result.session.alerts).toMatchObject([
      { messageKey, dueMs: 300, severity: "info", durationMs: 11000 },
    ]);
    expect(
      run([position(2, 1, x), cast(3, 100, "996B"), tick(4, 300)]).session.alerts,
    ).toMatchObject([{ messageKey }]);
  });

  it.each([
    [94, 105],
    [96, 105],
    [95, 104],
    [95, 106],
    [100, 105],
    [85, 115],
  ])("rejects a tile outside the strict tolerance (%s,%s)", (x, y) => {
    const { session: current } = run([position(2, 1, x, y), cast(3, 100, "996B"), tick(4, 300)]);
    expect(current.alerts).toEqual([]);
    expect(current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
  });

  it("does not use another actor's position or retain a previous matched tile", () => {
    expect(
      run([position(2, 1, 95, 105, "40000002"), cast(3, 100, "996B"), tick(4, 300)]).session.alerts,
    ).toEqual([]);
    expect(
      run([
        position(2, 1, 95),
        cast(3, 100, "996B"),
        tick(4, 300),
        position(5, 400, 100),
        cast(6, 500, "996B"),
        tick(7, 700),
      ]).session.alerts,
    ).toEqual([]);
    expect(
      run([
        position(2, 1, 95, 105, "10000001"),
        log(3, 100, combatInput.cast("996B", { id: "10000001", name: "Player" })),
        tick(4, 300),
      ]).session.alerts,
    ).toEqual([]);
  });

  it.each([
    "261 105:Remove:40000001",
    "261 105:Add:40000001:BNpcID:1",
    "RemoveCombatant 04:40000001:Black Cat:0:64:0000:0::0:0:1:1:0:0:0:0:95:105:0:0",
    "AddCombatant 03:40000001:Black Cat:0:64:0000:0::0:0:1:1:0:0:0:0:95:105:0:0",
  ])("does not reuse a former actor's Mouser tile after %s", (change) => {
    const result = run([
      position(2, 1, 95),
      cast(3, 100, "996B"),
      log(4, 150, change),
      tick(5, 300),
    ]);
    expect(result.session.alerts).toEqual([]);
    result.next(cast(6, 350, "996B"));
    expect(result.tick(550).alerts).toEqual([]);
    result.next(position(8, 600, 105));
    result.next(cast(9, 700, "996B"));
    expect(result.tick(900).alerts).toMatchObject([{ messageKey: "mouserReturn", dueMs: 900 }]);
    expect(result.failures).toEqual([]);
  });

  it("retains the teleport tile rather than replacing it with a later movement sample", () => {
    const result = run([
      position(2, 1, 95),
      cast(3, 100, "996B"),
      log(4, 150, "270 10E:40000001:0:0002:0014:100:100:0"),
      log(5, 160, "261 105:Change:40000001:PosX:105:PosY:105:PosZ:0:Heading:0"),
      tick(6, 300),
    ]);
    expect(result.session.alerts).toMatchObject([
      { messageKey: "mouserStay", dueMs: 300, durationMs: 11000 },
    ]);
    expect(result.failures).toEqual([]);
  });

  it("does not let a cancelled cast consume a replacement actor's newly observed tile", () => {
    const result = run([
      position(2, 1, 95),
      cast(3, 100, "996B"),
      cast(4, 110, "996B"),
      log(5, 150, "261 105:Remove:40000001"),
      position(6, 200, 105),
      tick(7, 310),
    ]);
    expect(result.alerts).toEqual([]);
    expect(result.session.logRuleTasks).toEqual([]);
    result.next(cast(8, 400, "996B"));
    expect(result.tick(600).alerts).toMatchObject([{ messageKey: "mouserReturn", dueMs: 600 }]);
    expect(result.failures).toEqual([]);
  });

  it("cancels only the removed actor's work within the shared Mouser group", () => {
    const result = run([
      position(2, 1, 95),
      position(3, 2, 105, 105, "40000002"),
      cast(4, 100, "996B"),
      log(5, 110, combatInput.cast("996B", { id: "40000002", name: "Copy Cat" })),
      log(6, 150, "261 105:Remove:40000001"),
      tick(7, 310),
    ]);
    expect(result.alerts).toMatchObject([{ messageKey: "mouserReturn", dueMs: 310 }]);
    expect(result.session.logRuleTasks).toEqual([]);
    expect(result.failures).toEqual([]);
  });

  it.each([
    [0, "intercardsCards"],
    [Math.PI / 2, "intercardsCards"],
    [Math.PI, "intercardsCards"],
    [-Math.PI / 2, "intercardsCards"],
    [Math.PI / 4, "cardsIntercards"],
    [-Math.PI / 4, "cardsIntercards"],
    [(3 * Math.PI) / 4, "cardsIntercards"],
    [(-3 * Math.PI) / 4, "cardsIntercards"],
  ] as const)(
    "keeps heading sector %s across full rotations and offsets within the sector",
    (center, messageKey) => {
      assert(
        property(
          integer({ min: -3, max: 3 }),
          integer({ min: -3926, max: 3926 }),
          (turns, offset) => {
            // Stay strictly inside the 22.5-degree boundary; exact crossings have a separate regression below.
            const angle = center + turns * 2 * Math.PI + offset / 10_000;
            expect(run([heading(2, 100, angle)]).session.alerts).toMatchObject([{ messageKey }]);
          },
        ),
        {
          numRuns: 25,
          examples: [
            [0, 0],
            [1, 0],
          ],
        },
      );
    },
  );

  it("rounds crossing sectors and suppresses duplicates for exactly five seconds", () => {
    expect(run([heading(2, 100, Math.PI / 8 - 0.0001)]).session.alerts).toMatchObject([
      { messageKey: "intercardsCards" },
    ]);
    expect(run([heading(2, 100, Math.PI / 8 + 0.0001)]).session.alerts).toMatchObject([
      { messageKey: "cardsIntercards" },
    ]);
    const { frames } = run([
      heading(2, 100, 0),
      heading(3, 5099, Math.PI / 4),
      heading(4, 5100, Math.PI / 4),
    ]);
    expect(frames[2]?.alerts).toEqual([]);
    expect(frames[3]?.alerts).toMatchObject([{ messageKey: "cardsIntercards" }]);
  });

  it.each(["wipe", "reset", "sourceLost", "zone"])(
    "clears delayed Mouser work and observations on %s",
    (kind) => {
      let invalidation = { kind, sequence: 4, elapsedMs: 150 };
      if (kind === "wipe") {
        invalidation = log(4, 150, "Director 21:80034E6C:4000000F:B5D:00:00:00");
      }
      if (kind === "zone") {
        invalidation = log(4, 150, "Territory 01:123:Other");
      }
      const { session: current } = run([
        position(2, 1, 95),
        cast(3, 100, "996B"),
        invalidation,
        tick(5, 300),
      ]);
      expect(current.alerts).toEqual([]);
      expect(current.sharedState).toEqual({});
    },
  );

  it("localizes nested global directions independently of log and UI language", async () => {
    const instance = await content.createI18n("en", registration.catalogs);
    expect(content.translate(instance, "mouserStay", { language: "ko" })).toMatchObject({
      text: "남서  =>  남동 (그대로)",
    });
    expect(content.translate(instance, "mouserReturn", { language: "ko" })).toMatchObject({
      text: "남서 => 남동 => 남서",
    });
    expect(content.translate(instance, "mouserReturn", { language: "en" })).toMatchObject({
      text: "SW => SE => SW",
    });
    expect(content.translate(instance, "uncrackedTile", { language: "ko" })).toMatchObject({
      text: "부서지지 않은 칸으로 유도",
    });
  });
});
