import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";
import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Rubicante" };
const innerRing = { id: "40000006", name: "Inner ring" };
const middleRing = { id: "40000007", name: "Middle ring" };
const you = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const document = timelineDocument.read(authored);

function enter() {
  const run = encounterDriver(
    encounter(loadEncounterAssets("./encounters/06-ew/trials/rubicante-ex")),
    "rubicante-ex",
  );
  run.next({ kind: "zoneSnapshot", zoneId: "448", elapsedMs: 0 });
  run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
  return run;
}

it("resumes the same Blazing Rapture clock from a cast or surviving impact", () => {
  const waiting = timelineRuntime.create(document);
  const frame = advance(waiting, 320000, "StartsUsing", { source: boss.name, id: "7D06" });
  const recovered = advance(waiting, 324000, "Ability", { source: boss.name, id: "7D06" });
  expect(frame.phaseId).toBe("fight/final");
  expect(recovered.phaseId).toBe("fight/final");
  const window = { horizonMs: 20000, maxRows: 10 };
  expect(timelineRuntime.project(advance(frame, 324000), window).rows).toEqual(
    timelineRuntime.project(recovered, window).rows,
  );
});

it("counts the first surviving Claw target row once and reminds the matching player", () => {
  const run = enter();
  run.log(900, `TargetIcon 1B:${other.id}:${other.name}:0000:0000:0156:0000:0000:0000`);
  expect(
    run.log(1000, `TargetIcon 1B:${you.id}:${you.name}:0000:0000:004F:0000:0000:0000`).alerts,
  ).toMatchObject([{ messageKey: "clawOrder", values: { number: 1 }, durationMs: 8300 }]);
  const row = combatInput.action("7D29", boss, {
    target: other,
    targetIndex: 1,
    targetCount: 2,
    actionSequence: "1",
  });
  expect(run.log(9200, row).alerts).toMatchObject([
    { messageKey: "clawCounter", values: { number: 1 } },
  ]);
  expect(run.log(9201, row).alerts).toEqual([]);
  expect(run.log(9202, combatInput.action("7E73", boss, { target: you })).alerts).toMatchObject([
    { messageKey: "getTether" },
  ]);
});

it("counts Claw executions once when their target batches interleave", () => {
  const run = enter();
  run.log(900, `TargetIcon 1B:${other.id}:${other.name}:0000:0000:0156:0000:0000:0000`);
  run.log(1000, `TargetIcon 1B:${you.id}:${you.name}:0000:0000:0050:0000:0000:0000`);
  const first = combatInput.action("7D29", boss, { actionSequence: "A1" });
  const second = combatInput.action("7D29", boss, { actionSequence: "A2" });
  const trailing = combatInput.action("7D29", boss, {
    actionSequence: "0000a1",
    target: other,
    targetIndex: 1,
    targetCount: 2,
  });
  expect(run.log(9200, first).alerts).toMatchObject([
    { messageKey: "clawCounter", values: { number: 1 } },
  ]);
  expect(run.log(11600, second).alerts).toMatchObject([
    { messageKey: "clawCounter", values: { number: 2 } },
  ]);
  expect(run.log(11601, trailing).alerts).toEqual([]);
  expect(run.log(11602, combatInput.action("7E73", boss, { target: you })).alerts).toMatchObject([
    { messageKey: "getTether" },
  ]);
});

const spin = (location: string) => `257 101:800375A9:00020001:${location}:00:0000`;
const ordealCast = combatInput.cast("80E9", boss, undefined, { castTimeSeconds: 8 });
const ordealImpact = (actionSequence: string, trailing = false) =>
  combatInput.action(
    "80E9",
    boss,
    trailing ? { actionSequence, targetCount: 2, targetIndex: 1 } : { actionSequence },
  );

function resolveOrdeal(run: ReturnType<typeof enter>, atMs: number, ring: typeof innerRing) {
  const request = run.request(run.log(atMs, ordealCast));
  expect(request).toMatchObject({ actorIds: [ring.id] });
  const response = run.reply(atMs + 1, request, {
    kind: "positions",
    positions: [{ actorId: ring.id, x: 100, y: 100, heading: Math.PI, sampledAtMs: atMs }],
  });
  return response.alerts;
}

it.each([
  { omittedCast: null, firstRow: "21", omitFirstImpact: false },
  { omittedCast: 1, firstRow: "21", omitFirstImpact: false },
  { omittedCast: 1, firstRow: "22", omitFirstImpact: false },
  { omittedCast: 2, firstRow: "22", omitFirstImpact: true },
])(
  "keeps Ordeal directions with omitted cast $omittedCast, first row $firstRow, and first impact omitted = $omitFirstImpact",
  ({ omittedCast, firstRow, omitFirstImpact }) => {
    const run = enter();
    run.log(26000, combatInput.gain("808", boss, innerRing, "21E"));
    run.log(26001, combatInput.gain("808", boss, middleRing, "221"));
    run.log(40000, spin("01"));
    run.log(40001, spin("03"));
    if (omittedCast !== 1) {
      run.log(41000, ordealCast);
    }
    if (!omitFirstImpact) {
      run.log(49000, ordealImpact("A1", firstRow === "22"));
      run.log(49001, ordealImpact("0000a1", firstRow === "21"));
    }
    expect(run.alerts).toMatchObject(
      omittedCast === 1 ? [] : [{ messageKey: "maxMelee", values: { dir: "N" }, dueMs: 41000 }],
    );

    const second = omittedCast === 2 ? [] : resolveOrdeal(run, 67800, innerRing);
    expect(second).toMatchObject(
      omittedCast === 2 ? [] : [{ messageKey: "global.dirSW", dueMs: 67801 }],
    );
    expect(run.log(75800, ordealImpact("A2", true)).alerts).toEqual([]);
    expect(run.log(75801, ordealImpact("0000a2")).alerts).toEqual([]);

    expect(resolveOrdeal(run, 182300, innerRing)).toMatchObject([
      { messageKey: "maxMeleeShort", values: { dir: "NNE" }, dueMs: 182301 },
    ]);
    expect(run.log(190300, ordealImpact("A3")).alerts).toEqual([]);

    run.log(207000, spin("02"));
    expect(run.log(207001, ordealImpact("A2")).alerts).toEqual([]);
    expect(resolveOrdeal(run, 209200, middleRing)).toMatchObject([
      { messageKey: "global.dirWSW", dueMs: 209201 },
    ]);
  },
);
