import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";

vi.setConfig({ testTimeout: 5000 });

const registration = encounter(loadEncounterAssets("./encounters/06-ew/dungeons/mount-rokkon"));
const yozakura = { id: "40000001", name: "Yozakura the Fleeting" };
const moko = { id: "40000002", name: "Moko the Restless" };
const gorai = { id: "40000003", name: "Gorai the Uncaged" };

function createRun() {
  const run = encounterDriver(registration, "mount-rokkon-test");
  run.next(combatInput.zone(1, 0, "471"));
  run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
  run.log(0, "260 104:0:0:1:0");
  return run;
}

it("uses the remaining pair of flower seals even if the first 21 target row is absent", () => {
  const run = createRun();
  for (const [index, ability] of ["837A", "837C", "837B", "837D"].entries()) {
    run.log(
      index * 1000 + 100,
      combatInput.action(ability, yozakura, {
        targetIndex: 1,
        targetCount: 2,
      }),
    );
  }
  expect(run.log(4000, combatInput.cast("8374", yozakura)).alerts).toEqual([]);
  run.log(5000, combatInput.cast("8375", yozakura));
  run.log(6000, combatInput.cast("8378", yozakura));
  expect(run.log(7000, combatInput.cast("8374", yozakura)).alerts).toMatchObject([
    { messageKey: "inAndCards" },
  ]);
});

it("needs distinct shaking locations before calling a safe Tatami spot", () => {
  const run = createRun();
  function shake(at: number, location: string) {
    run.log(
      at,
      `257|2021-04-26T14:21:48.0400000-04:00|800375A5|00020001|${location}|0|0|0123456789abcdef`,
    );
  }
  run.log(1000, combatInput.cast("8394", yozakura));
  shake(4000, "37");
  shake(4001, "37");
  expect(run.log(17000, combatInput.cast("8395", yozakura)).alerts).toMatchObject([
    { messageKey: "avoidShakenTatami" },
  ]);
  run.log(68000, combatInput.cast("8394", yozakura));
  shake(71000, "37");
  shake(71001, "38");
  expect(run.log(98000, combatInput.cast("8395", yozakura)).alerts).toMatchObject([
    { messageKey: "insideSouth" },
  ]);
});

it("pairs two Kasumi directions and clears them before the next single cleave", () => {
  const run = createRun();
  run.log(1000, combatInput.cast("858C", moko));
  expect(run.log(1100, combatInput.gain("B9A", moko, moko, "249")).alerts).toMatchObject([
    { messageKey: "kasumiFirst", severity: "info", values: { direction: "left" } },
  ]);
  expect(run.log(1300, combatInput.gain("B9A", moko, moko, "24A")).alerts).toMatchObject([
    {
      messageKey: "kasumiCombo",
      values: { direction: "left", followup: "front" },
      durationMs: 6000,
    },
  ]);
  run.log(10000, combatInput.cast("8587", moko));
  expect(run.log(10200, combatInput.gain("B9A", moko, moko, "248")).alerts).toMatchObject([
    { messageKey: "kasumiDirection", values: { direction: "back" } },
  ]);
});

it("consumes each summon on either Gorai follow-up before giving the next instruction", () => {
  const run = createRun();
  run.log(1000, combatInput.cast("84D7", gorai));
  expect(run.log(2000, combatInput.cast("84D8", gorai)).alerts).toMatchObject([
    { messageKey: "avoidExpandingRocksAndLines" },
  ]);
  expect(run.log(3000, combatInput.cast("84D9", gorai)).alerts).toEqual([]);
  run.log(4000, combatInput.cast("84D6", gorai));
  expect(run.log(5000, combatInput.cast("84D9", gorai)).alerts).toMatchObject([
    { messageKey: "standOnRock" },
  ]);
});

it("uses the two outward swipes for Shishio's safe side and skips a partial formation", () => {
  const run = createRun();
  const poses = [
    [-40, -312, 0],
    [-28, -300, -Math.PI / 2],
    [-40, -288, Math.PI / 2],
    [-52, -300, Math.PI],
  ] as const;
  const replay = (start: number, count: number) => {
    for (const [index, [x, y, heading]] of poses.slice(0, count).entries()) {
      const actor = { id: `4000001${index}`, name: "Devilish Thrall" };
      run.log(start + index * 25, combatInput.cast("83F0", actor));
      run.log(start + index * 25 + 1, `271 10F:${actor.id}:${heading}:00:00:${x}:${y}:0`);
    }
  };
  replay(1000, 4);
  expect(run.tick(1499).alerts).toEqual([]);
  expect(run.tick(1500).alerts).toMatchObject([{ messageKey: "global.direction.SW" }]);
  replay(3000, 3);
  expect(run.tick(3500).alerts).toEqual([]);
});
