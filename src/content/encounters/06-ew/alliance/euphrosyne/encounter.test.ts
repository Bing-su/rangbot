import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";
import timeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const nophica = { id: "40000001", name: "Nophica" };
const althyk = { id: "40000002", name: "Althyk" };
const nymeia = { id: "40000003", name: "Nymeia" };
const halone = { id: "40000004", name: "Halone" };
const menphina = { id: "40000005", name: "Menphina" };
const me = { id: "10000001", name: "Player" };
const entry = encounter(loadEncounterAssets("./encounters/06-ew/alliance/euphrosyne"));

function pull() {
  const run = encounterDriver(entry, "euphrosyne");
  run.next({ kind: "zoneSnapshot", zoneId: "45E", elapsedMs: 0 });
  run.log(1, `ChangePrimaryPlayer 02:${me.id}:${me.name}`);
  return run;
}

function observeHydrostasis(run: ReturnType<typeof pull>, startMs: number, initial: boolean) {
  run.log(startMs, combatInput.action("7A3A", nymeia));
  const rows = [
    { abilityId: "7A3B", actor: "40000006", castSeconds: 16, x: 50, y: -751 },
    { abilityId: "7A3C", actor: "40000007", castSeconds: 19, x: 40, y: -730 },
    ...(initial ? [{ abilityId: "7A3D", actor: "40000008", castSeconds: 22, x: 60, y: -730 }] : []),
  ];
  for (const { abilityId, actor, castSeconds } of rows) {
    run.log(
      startMs + 1100,
      combatInput.cast(abilityId, { id: actor, name: nymeia.name }, undefined, {
        castTimeSeconds: castSeconds,
      }),
    );
  }
  for (const { actor, x, y } of rows) {
    run.log(startMs + 1200, `271 10F:${actor}:0:00:00:${x}:${y}:0`);
  }
}

it("anchors each arena independently and rebases Nophica's observed repeat", () => {
  const idle = timelineRuntime.create(timelineDocument.read(timeline));
  const opening = advance(idle, 100, "SystemLogMessage", { id: "7DC", param1: "10A9" });
  expect(opening.phaseId).toBe("nophica/main");
  const repeat = advance(opening, 322400, "Ability", { id: "7C08", source: "Nophica" });
  expect(timelineRuntime.project(repeat, { horizonMs: 12000, maxRows: 12 }).rows).toContainEqual(
    expect.objectContaining({ eventId: "nophica/main/floral-haze-11794", remainingMs: 9100 }),
  );
  const next = advance(repeat, 410000, "SystemLogMessage", { id: "7DC", param1: "10AB" });
  expect(next.phaseId).toBe("althyk-and-nymeia/main");
  expect(timelineRuntime.project(next, { horizonMs: 16000, maxRows: 6 }).rows).toContainEqual(
    expect.objectContaining({
      eventId: "althyk-and-nymeia/main/spinner-s-wheel-20135",
      remainingMs: 13500,
    }),
  );
});

it("uses Floral Haze only in the last ten seconds of the local debuff", () => {
  const run = pull();
  run.log(1000, combatInput.gain("DD4", nophica, me, "00", 16));
  expect(run.log(6999, combatInput.cast("801A", nophica)).alerts).toMatchObject([
    { messageKey: "global.getOut" },
  ]);
  expect(run.log(7000, combatInput.cast("801A", nophica)).alerts).toMatchObject([
    { messageKey: "marchLeftOut" },
  ]);
  expect(run.log(17000, combatInput.cast("8018", nophica)).alerts).toMatchObject([
    { messageKey: "global.getIn" },
  ]);
});

it("speaks the accelerated Spinner warning once at the tether deadline", () => {
  const run = pull();
  expect(run.log(2000, combatInput.gain("D3B", nymeia, me, "00", 20)).alerts).toMatchObject([
    { messageKey: "stopSoon", severity: "info" },
  ]);
  run.log(3000, `Tether 23:${me.id}:${me.name}:${althyk.id}:${althyk.name}:0000:0000:00DF:0:0:0`);
  expect(run.tick(14499).alerts).toEqual([]);
  expect(run.tick(14500).alerts).toMatchObject([{ messageKey: "global.stopEverything" }]);
  expect(run.tick(20000).alerts).toEqual([]);
});

it("keeps the initial and repeated Hydrostasis cue timing in a continuous pull", () => {
  const run = pull();
  observeHydrostasis(run, 144100, true);
  expect(run.tick(146699).alerts).toEqual([]);
  expect(run.tick(146700).alerts).toMatchObject([
    { messageKey: "hydrostasis", values: { first: "N", second: "SW", third: "SE" } },
  ]);

  observeHydrostasis(run, 247700, false);
  expect(run.tick(250299).alerts).toEqual([]);
  expect(run.tick(250300).alerts).toMatchObject([
    { messageKey: "hydrostasis", values: { first: "SE", second: "N", third: "SW" } },
  ]);
  expect(run.log(259800, combatInput.cast("7A3E", nymeia)).alerts).toEqual([]);
});

it("waits for the accelerated cast when the two observed Hydrostasis casters are ambiguous", () => {
  const run = pull();
  observeHydrostasis(run, 247700, false);
  expect(run.tick(250300).alerts).toEqual([]);
  expect(run.log(259800, combatInput.cast("7A3E", nymeia)).alerts).toMatchObject([
    { messageKey: "hydrostasis", values: { first: "SE", second: "N", third: "SW" } },
  ]);
});

it("uses the surviving initial third knockback to identify the first observed repeat", () => {
  const run = pull();
  run.log(167200, combatInput.action("7A3D", nymeia));
  observeHydrostasis(run, 247700, false);
  expect(run.tick(250300).alerts).toMatchObject([
    { messageKey: "hydrostasis", values: { first: "SE", second: "N", third: "SW" } },
  ]);
});

it("drops an incomplete initial sequence before the next Hydrostasis", () => {
  const run = pull();
  observeHydrostasis(run, 144100, false);
  expect(run.tick(146700).alerts).toEqual([]);
  run.log(247700, combatInput.action("7A3A", nymeia));
  expect(run.log(259800, combatInput.cast("7A3E", nymeia)).alerts).toEqual([]);
});

it("expires an unconfirmed route when only the next accelerated cast survives", () => {
  const run = pull();
  observeHydrostasis(run, 144100, false);
  expect(run.tick(146700).alerts).toEqual([]);
  expect(run.log(259800, combatInput.cast("7A3E", nymeia)).alerts).toEqual([]);

  observeHydrostasis(run, 401600, false);
  expect(run.tick(404200).alerts).toMatchObject([
    { messageKey: "hydrostasis", values: { first: "SE", second: "N", third: "SW" } },
  ]);
  expect(run.log(413600, combatInput.cast("7A3E", nymeia)).alerts).toEqual([]);
});

it("previews the complete Tetrapagos route then advances on each distinct hit", () => {
  const run = pull();
  run.log(1000, combatInput.cast("7D45", halone));
  for (const [id, time] of [
    ["7D46", 2000],
    ["7D49", 3000],
    ["7D47", 4000],
  ] as const) {
    run.log(time, combatInput.cast(id, halone));
  }
  expect(run.log(5000, combatInput.cast("7D48", halone)).alerts).toMatchObject([
    {
      messageKey: "tetraRoute",
      values: { first: "Out", second: "Right", third: "In", fourth: "Left" },
    },
  ]);
  const actionSequence = "3242";
  expect(
    run.log(6000, combatInput.action("7D4B", halone, { actionSequence })).alerts,
  ).toMatchObject([{ messageKey: "tetra.Right", durationMs: 1500 }]);
  expect(
    run.log(
      6010,
      combatInput.action("7D4B", halone, { actionSequence, targetIndex: 2, targetCount: 4 }),
    ).alerts,
  ).toEqual([]);
  expect(run.log(7500, combatInput.action("7D4D", halone)).alerts).toMatchObject([
    { messageKey: "tetra.In" },
  ]);
});

it("pairs attached Frost with the observed Claw and clears evidence before the next cast", () => {
  const run = pull();
  run.log(1000, combatInput.cast("7BD7", menphina));
  run.log(1100, combatInput.cast("7BE0", menphina));
  expect(run.tick(1299).alerts).toEqual([]);
  expect(run.tick(1300).alerts).toMatchObject([{ messageKey: "frostBackLeft" }]);
  run.log(8000, combatInput.cast("7BD7", menphina));
  expect(run.tick(8300).alerts).toEqual([]);
});

it("uses a surviving Tetrapagos effect to locate the next move after a missed earlier hit", () => {
  const run = pull();
  run.log(1000, combatInput.cast("7D45", halone));
  let atMs = 2000;
  for (const id of ["7D46", "7D49", "7D47", "7D48"]) {
    run.log(atMs, combatInput.cast(id, halone));
    atMs += 100;
  }
  expect(
    run.log(7500, combatInput.action("7D4D", halone, { targetIndex: 2, targetCount: 4 })).alerts,
  ).toMatchObject([{ messageKey: "tetra.In" }]);
});
