import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";

vi.setConfig({ testTimeout: 5000 });
const registration = encounter(loadEncounterAssets("./encounters/06-ew/raids/p6s"));
const boss = { id: "40000001", name: "Hegemone" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };

function enter() {
  const run = encounterDriver(registration, "p6s");
  run.next({ kind: "zoneSnapshot", zoneId: "43C", elapsedMs: 0 });
  run.log(1, `ChangePrimaryPlayer 02:${player.id}:${player.name}`);
  return run;
}

function mapEffect(location: string, flags: string) {
  return `257|2023-05-01T12:00:00.000Z|800375A9|${flags}|${location}|F3|0000|dd76513d3dd59f5a`;
}

it.each(["7869", "788B"])("tells players to move away after %s resolves", (id) => {
  const run = enter();
  expect(run.log(100, combatInput.action(id, boss)).alerts).toMatchObject([
    { messageKey: "global.moveAway", severity: "info" },
  ]);
});

it("waits two seconds for the first Polyominoid flags and counts the mixed Ability rows once", () => {
  const run = enter();
  const actionSequence = "00007001";
  run.log(42000, combatInput.action("7866", boss, { actionSequence }));
  run.log(
    42001,
    combatInput.action("7866", boss, { actionSequence, targetIndex: 1, targetCount: 2 }),
  );
  run.log(43830, mapEffect("0C", "00020001"));
  run.log(43831, mapEffect("05", "00400020"));
  expect(run.tick(43999).alerts).toEqual([]);
  expect(run.tick(44000).alerts).toMatchObject([
    {
      messageKey: "polyPair",
      severity: "info",
      durationMs: 10000,
      values: { dir1: "insideEast", dir2: "outsideWest" },
    },
  ]);
});

it("includes a side effect delivered after Aetheronecrosis but before its reminder", () => {
  const run = enter();
  run.log(324000, combatInput.gain("CF9", boss, player, "00", 12));
  run.log(324030, combatInput.gain("CF7", boss, player, "00", 30));
  expect(run.tick(324099).alerts).toEqual([]);
  expect(run.tick(324100).alerts).toMatchObject([
    {
      messageKey: "baitOrder",
      severity: "info",
      durationMs: 24300,
      values: { side: "left", num: 3 },
    },
  ]);
});

it("counts Predation hits across interleaved rows after the suppression interval", () => {
  const run = enter();
  run.log(324000, combatInput.gain("CF9", boss, player, "00", 16));
  run.log(335800, combatInput.action("787A", boss, { actionSequence: "1A" }));
  run.log(339900, combatInput.action("787B", boss, { actionSequence: "1B" }));
  expect(
    run.log(
      341000,
      combatInput.action("787A", boss, {
        actionSequence: "001a",
        targetIndex: 1,
        targetCount: 8,
      }),
    ).alerts,
  ).toEqual([]);
  expect(run.log(343900, combatInput.action("787A", boss)).alerts).toMatchObject([
    { messageKey: "inBait.4", dueMs: 343900 },
  ]);
});

it("checks every Dark Sphere recipient and discards the completed group", () => {
  const run = enter();
  run.log(530000, combatInput.cast("7880", boss, other));
  run.log(530100, combatInput.cast("7880", boss, player));
  expect(run.tick(530499).alerts).toEqual([]);
  expect(run.tick(530500).alerts).toMatchObject([{ messageKey: "global.spread" }]);
  run.log(533000, combatInput.cast("7880", boss, other));
  expect(run.tick(533500).alerts).toMatchObject([{ messageKey: "global.stackMarker" }]);
});

function replayThroughCachexiaOne(run: ReturnType<typeof enter>) {
  for (const [at, abilityId] of [
    [42000, "7866"],
    [185700, "7868"],
    [268700, "7868"],
  ] as const) {
    run.log(at, combatInput.action(abilityId, boss));
    run.tick(at + 2000);
  }
  run.log(317600, combatInput.action("7876", boss, { actionSequence: "1C" }));
  run.log(324000, combatInput.gain("CF7", boss, player, "00", 30));
  run.log(395000, combatInput.action("7866", boss));
  run.tick(397000);
  run.log(456600, combatInput.action("7868", boss, { actionSequence: "1A" }));
  run.tick(458600);
}

it.each([
  { omitted: false, late: "none" },
  { omitted: true, late: "none" },
  { omitted: false, late: "cachexia" },
  { omitted: false, late: "polyominoid" },
])(
  "uses only the current Cachexia side, missing second debuff=$omitted, late action=$late",
  ({ omitted, late }) => {
    const run = enter();
    replayThroughCachexiaOne(run);

    run.log(509700, combatInput.action("7876", boss));
    if (!omitted) {
      run.log(516000, combatInput.gain("CF8", boss, player, "00", 30));
    }
    if (late === "cachexia") {
      run.log(
        516001,
        combatInput.action("7876", boss, {
          actionSequence: "001c",
          targetIndex: 1,
          targetCount: 8,
        }),
      );
    }
    run.log(531800, combatInput.action("7868", boss, { actionSequence: "1B" }));
    if (late === "polyominoid") {
      run.log(
        531801,
        combatInput.action("7868", boss, {
          actionSequence: "001a",
          targetIndex: 1,
          targetCount: 8,
        }),
      );
    }
    run.log(533630, mapEffect("01", "00400020"));
    run.log(533631, mapEffect("0F", "00020001"));
    run.log(533632, mapEffect("08", "00020001"));
    run.log(533633, "Tether 23:40000051:Tile:40000052:Tile:0000:0000:00CF:0:0:0");
    const request = run.request(run.tick(533800));
    const tiles = run.reply(533820, request, {
      kind: "positions",
      positions: [
        { actorId: "40000051", x: 85, y: 85, sampledAtMs: 533810 },
        { actorId: "40000052", x: 85, y: 95, sampledAtMs: 533810 },
      ],
    });
    expect(tiles.alerts).toMatchObject(
      omitted
        ? []
        : [
            {
              messageKey: "polySix",
              values: { side: "right", dir1: "cornerSE", dir2: "outsideENE" },
            },
          ],
    );
    run.log(540000, combatInput.cast("7880", boss, player));
    expect(run.tick(540500).alerts).toMatchObject([
      omitted
        ? { messageKey: "global.spread" }
        : { messageKey: "sphereSpread", values: { side: "right" } },
    ]);
  },
);
