import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { definitions } from "$src/resources/protocol/log-lines";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";

vi.setConfig({ testTimeout: 5000 });

const registration = encounter(loadEncounterAssets("./encounters/06-ew/raids/p5s"));
const boss = { id: "40000001", name: "Proto-Carbuncle" };
const effect = definitions.find(({ type }) => type === "21");
if (effect === undefined || !("targetX" in effect.fields) || !("targetY" in effect.fields)) {
  throw new Error("Missing Ability schema");
}
const { targetX, targetY } = effect.fields;

function enter() {
  const driver = encounterDriver(registration, "p5s");
  driver.next({ kind: "zoneSnapshot", zoneId: "43A", elapsedMs: 0 });
  return driver;
}

function stone(x: number, y: number, row?: { targetIndex: number; targetCount: number }) {
  const fields = combatInput
    .action("76FE", boss, { actionSequence: "70000001", ...row })
    .split("|");
  fields[targetX] = String(x);
  fields[targetY] = String(y);
  return fields.join("|");
}

it("waits 300ms and announces the Ruby Glow 1 quadrant from the stone targets", () => {
  const run = enter();
  run.log(29100, stone(92.5, 99));
  run.log(29101, stone(107.5, 99));
  run.log(29102, stone(107.5, 101));
  expect(run.tick(29399).alerts).toEqual([]);
  expect(run.tick(29400).alerts).toMatchObject([
    { messageKey: "safeQuadrant", severity: "info", values: { dir: "SW" } },
  ]);
  expect(run.log(122700, stone(96, 96)).alerts).toEqual([]);
  expect(run.tick(123000).alerts).toEqual([]);
});

it.each([false, true])(
  "does not count poison as a Ruby Glow 1 magic stone, missing magic=%s",
  (omitted) => {
    const run = enter();
    run.log(29100, stone(92.5, 99));
    run.log(29101, stone(107.5, 99, { targetIndex: 1, targetCount: 4 }));
    if (!omitted) {
      run.log(29102, stone(107.5, 101, { targetIndex: 2, targetCount: 4 }));
    }
    run.log(29103, stone(96, 104, { targetIndex: 3, targetCount: 4 }));
    expect(run.tick(29400).alerts).toMatchObject(
      omitted ? [] : [{ messageKey: "safeCorner", severity: "info", values: { dir: "SW" } }],
    );
  },
);

it.each([false, true])(
  "queries the observed stones and requires a complete Ruby Glow 3 route, partial=%s",
  (partial) => {
    const run = enter();
    const casts = [
      {
        spell: "7703",
        quadrants: [
          [92, 92],
          [108, 92],
        ],
      },
      {
        spell: "7704",
        quadrants: [
          [92, 92],
          [92, 108],
        ],
      },
      {
        spell: "7705",
        quadrants: [
          [92, 92],
          [108, 92],
          [92, 108],
        ],
      },
      {
        spell: "7706",
        quadrants: [
          [108, 92],
          [92, 108],
          [108, 108],
        ],
      },
    ];
    const positions = casts.flatMap(({ spell, quadrants }, wave) =>
      quadrants.map(([x, y], index) => {
        if (x === undefined || y === undefined) {
          throw new Error("Incomplete stone fixture");
        }
        const actorId = (0x40000010 + wave * 4 + index).toString(16).toUpperCase();
        run.log(164000 + wave * 100 + index, combatInput.cast(spell, { ...boss, id: actorId }));
        return { actorId, x, y, sampledAtMs: 165710 };
      }),
    );
    const request = run.request(run.log(165700, combatInput.action("7702", boss)));
    expect(request).toMatchObject({ actorIds: positions.map(({ actorId }) => actorId) });
    const alerts = run.reply(165720, request, {
      kind: "positions",
      positions: partial ? positions.slice(0, -1) : positions,
    }).alerts;
    const expected = partial
      ? []
      : [
          {
            messageKey: "topazRoute",
            durationMs: 12000,
            values: { first: "SE", second: "SE", third: "SE", fourth: "NW" },
          },
        ];
    expect(alerts).toMatchObject(expected);
  },
);

it("counts Claw to Tail hits once across Ability rows", () => {
  const run = enter();
  run.log(228000, combatInput.cast("770E", boss));
  for (const n of [0, 1, 2, 3, 4]) {
    const actionSequence = (0x70000000 + n).toString(16);
    expect(
      run.log(233000 + n * 100, combatInput.action("7710", boss, { actionSequence })).alerts,
    ).toEqual([]);
    expect(
      run.log(
        233001 + n * 100,
        combatInput.action("7710", boss, { actionSequence, targetIndex: 1, targetCount: 2 }),
      ).alerts,
    ).toEqual([]);
  }
  expect(
    run.log(233500, combatInput.action("7710", boss, { targetIndex: 1, targetCount: 2 })).alerts,
  ).toMatchObject([{ messageKey: "moveFront", severity: "info" }]);
});

it("warns once per Raging Tail even when target rows interleave", () => {
  const run = enter();
  expect(
    run.log(236700, combatInput.action("7A0C", boss, { actionSequence: "1A" })).alerts,
  ).toMatchObject([{ messageKey: "moveBehind", severity: "info" }]);
  expect(
    run.log(
      414900,
      combatInput.action("7A0C", boss, {
        actionSequence: "1B",
        targetIndex: 1,
        targetCount: 8,
      }),
    ).alerts,
  ).toMatchObject([{ messageKey: "moveBehind", severity: "info" }]);
  expect(
    run.log(
      414901,
      combatInput.action("7A0C", boss, {
        actionSequence: "001a",
        targetIndex: 1,
        targetCount: 8,
      }),
    ).alerts,
  ).toEqual([]);
});

it("does not bring an old Raging Claw target row into the next six-hit count", () => {
  const run = enter();
  run.log(228000, combatInput.cast("770E", boss));
  run.log(233000, combatInput.action("7710", boss, { actionSequence: "1A" }));
  run.log(398000, combatInput.cast("770E", boss));
  run.log(
    405000,
    combatInput.action("7710", boss, {
      actionSequence: "001a",
      targetIndex: 1,
      targetCount: 8,
    }),
  );
  for (const at of [405100, 405200, 405300, 405400, 405500]) {
    expect(run.log(at, combatInput.action("7710", boss)).alerts).toEqual([]);
  }
  expect(run.log(405600, combatInput.action("7710", boss)).alerts).toMatchObject([
    { messageKey: "moveFront", severity: "info" },
  ]);
});
