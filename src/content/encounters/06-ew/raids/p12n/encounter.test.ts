import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p12n.txt?raw";
import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "ew-raid-p12n");
if (entry === undefined) {
  throw new Error("P12N is missing from the content registry");
}
const registration = entry;
const boss = { id: "40000001", name: "Athena" };
const document = timelineDocument.read(authored);
const combat = { inGameCombat: "1", isGameEntering: "1" };

function enter() {
  const driver = encounterDriver(registration, "p12n");
  driver.next({ kind: "zoneSnapshot", zoneId: "481", elapsedMs: 0 });
  return driver;
}

function marker(id: string) {
  return `TargetIcon 1B:40000001:Athena:0000:0000:${id}:0000:0000:0000`;
}

it("reads the three wing slots, calls their safe flanks and clears them on the next sequence", async () => {
  const driver = enter();
  driver.log(100, combatInput.cast("82C2", boss));
  expect(driver.log(200, marker("01A5")).alerts).toMatchObject([
    { messageKey: "rightFlank", dueMs: 200, durationMs: 7000 },
  ]);
  const middle = driver.log(300, marker("01A8"));
  const duplicate = driver.log(310, marker("01A8"));
  expect([middle.alerts, duplicate.alerts]).toEqual([[], []]);
  const { alerts } = driver.log(400, marker("01B1"));
  const values = { first: "right", second: "left", third: "right" };
  expect(alerts).toMatchObject([
    { messageKey: "threeWings", speechKey: "threeWings", durationMs: 5500, values },
  ]);
  const i18n = await content.createI18n("en", registration.catalogs);
  expect(content.translate(i18n, "threeWings", { language: "en", values })).toMatchObject({
    text: "Right => Left => Right",
  });
  expect(content.translate(i18n, "threeWings", { language: "ko", values })).toMatchObject({
    text: "오른쪽 => 왼쪽 => 오른쪽",
  });
  expect(driver.log(500, combatInput.action("82C2", boss)).alerts).toMatchObject([
    { messageKey: "leftFlank" },
  ]);
  expect(driver.log(600, combatInput.action("82C3", boss)).alerts).toMatchObject([
    { messageKey: "rightFlank" },
  ]);
  driver.log(10000, combatInput.cast("82C1", boss));
  driver.log(10100, marker("01A6"));
  expect(driver.log(10200, combatInput.action("82C1", boss)).alerts).toEqual([]);
});

it("follows area hits once and accepts new wing markers after the final hit without a new cast", () => {
  const driver = enter();
  const hit = (when: number, id: string, targetIndex = 0) =>
    driver.log(when, combatInput.action(id, boss, { targetIndex, targetCount: 2 }));
  driver.log(100, combatInput.cast("82C2", boss));
  driver.log(200, marker("01A5"));
  driver.log(300, marker("01A8"));
  driver.log(400, marker("01B1"));
  expect(hit(500, "82C2").alerts).toMatchObject([{ messageKey: "leftFlank" }]);
  expect(hit(501, "82C2", 1).alerts).toEqual([]);
  expect(hit(3000, "82C3").alerts).toMatchObject([{ messageKey: "rightFlank" }]);
  hit(5500, "82C6");

  expect(driver.log(20000, marker("01A6")).alerts).toMatchObject([{ messageKey: "leftFlank" }]);
  driver.log(20100, marker("01A7"));
  expect(driver.log(20200, marker("01B2")).alerts).toMatchObject([
    { messageKey: "threeWings", values: { first: "left", second: "right", third: "left" } },
  ]);
  expect(hit(21000, "82C1").alerts).toMatchObject([{ messageKey: "rightFlank" }]);
  expect(hit(23500, "82C4").alerts).toMatchObject([{ messageKey: "leftFlank" }]);
});

it("retains the opening Superchain orders and alternates the final orders", () => {
  const driver = enter();
  driver.log(0, "260|2026-11-27T00:00:00Z|0|0|0|0|0123456789abcdef");
  driver.log(1, "260|2026-11-27T00:00:00Z|0|1|0|1|0123456789abcdef");
  const cast = combatInput.cast("82BC", boss, undefined, { castTimeSeconds: 5 });
  expect(driver.log(99601, cast).alerts).toMatchObject([{ messageKey: "followDonut" }]);
  driver.log(104601, combatInput.action("82BC", boss));
  driver.log(119801, combatInput.action("82BD", boss));
  expect(driver.log(125801, cast).alerts).toMatchObject([{ messageKey: "shortThenLongDonuts" }]);

  driver.log(300001, combatInput.cast("82D1", boss));
  const actual = [332401, 409701, 498701, 576001].flatMap((time) =>
    driver.log(time, cast).alerts.map(({ messageKey }) => messageKey),
  );
  expect(actual).toEqual([
    "followDonutAvoidCleave",
    "avoidSpheres",
    "followDonutAvoidCleave",
    "avoidSpheres",
  ]);
});

it("uses the corrected opening clock for both Superchain orders", () => {
  const driver = enter();
  driver.log(0, "260|2026-11-27T00:00:00Z|0|0|0|0|0123456789abcdef");
  driver.log(1, "260|2026-11-27T00:00:00Z|0|1|0|1|0123456789abcdef");
  // On the Soul corrects the source's 7-second opening anchor by 13.1 seconds.
  driver.log(20101, combatInput.cast("82D9", boss, undefined, { castTimeSeconds: 5 }));
  driver.log(25101, combatInput.action("82D9", boss));
  driver.log(105601, combatInput.action("82D5", boss));
  const cast = combatInput.cast("82BC", boss, undefined, { castTimeSeconds: 5 });
  expect(driver.log(112701, cast).alerts).toMatchObject([
    { messageKey: "followDonut", dueMs: 112701 },
  ]);
  driver.log(117701, combatInput.action("82BC", boss));
  driver.log(132901, combatInput.action("82BD", boss));
  expect(driver.log(138901, cast).alerts).toMatchObject([
    { messageKey: "shortThenLongDonuts", dueMs: 138901 },
  ]);
});

it.each([false, true])(
  "counts the first final Superchain impact once (cast missing: %s)",
  (missingCast) => {
    const driver = enter();
    const cast = combatInput.cast("82BC", boss, undefined, { castTimeSeconds: 5 });
    driver.log(300000, combatInput.cast("82D1", boss));
    driver.log(310800, combatInput.cast("82D2", boss));
    if (!missingCast) {
      driver.log(332400, cast);
    }
    const impact = combatInput.action("82BC", boss, { actionSequence: "77" });
    const areaRow = combatInput.action("82BC", boss, {
      actionSequence: "77",
      targetIndex: 1,
      targetCount: 2,
    });
    expect(driver.log(337400, impact).alerts).toEqual([]);
    expect(driver.log(337401, areaRow).alerts).toEqual([]);
    driver.log(350500, combatInput.action("82BD", boss));
    expect(driver.log(409700, cast).alerts).toMatchObject([
      { messageKey: "avoidSpheres", dueMs: 409700 },
    ]);
  },
);

it("keeps the final Superchain order when an earlier impact target row arrives late", () => {
  const driver = enter();
  const cast = combatInput.cast("82BC", boss, undefined, { castTimeSeconds: 5 });
  driver.log(300000, combatInput.cast("82D1", boss));
  driver.log(310800, combatInput.cast("82D2", boss));
  expect(driver.log(332400, cast).alerts).toMatchObject([{ messageKey: "followDonutAvoidCleave" }]);
  driver.log(337400, combatInput.action("82BC", boss, { actionSequence: "1A" }));
  expect(driver.log(409700, cast).alerts).toMatchObject([{ messageKey: "avoidSpheres" }]);
  driver.log(414700, combatInput.action("82BC", boss, { actionSequence: "1B" }));
  driver.log(
    414701,
    combatInput.action("82BC", boss, {
      actionSequence: "001a",
      targetIndex: 1,
      targetCount: 8,
    }),
  );
  expect(driver.log(498700, cast).alerts).toMatchObject([
    { messageKey: "followDonutAvoidCleave", dueMs: 498700 },
  ]);
});

it.each([
  ["first impact only", "82BC", 104601],
  ["Burst only", "82BD", 119801],
  ["entire first group missing", undefined, 0],
] as const)("identifies the second opening Superchain with %s", (_name, action, atMs) => {
  const driver = enter();
  driver.log(0, "260|2026-11-27T00:00:00Z|0|0|0|0|0123456789abcdef");
  driver.log(1, "260|2026-11-27T00:00:00Z|0|1|0|1|0123456789abcdef");
  if (action !== undefined) {
    driver.log(atMs, combatInput.action(action, boss));
  }
  const cast = combatInput.cast("82BC", boss, undefined, { castTimeSeconds: 5 });
  // Recovery allows several seconds of drift from the source's 130.8s impact.
  driver.log(130801, cast);
  expect(driver.alerts).toMatchObject([{ messageKey: "shortThenLongDonuts" }]);
  driver.log(135801, combatInput.action("82BC", boss));
  // The confirmed second opener establishes which Superchain comes next even if both final entry casts are missing.
  expect(driver.log(332401, cast).alerts).toMatchObject([{ messageKey: "followDonutAvoidCleave" }]);
});

it("withholds Superchain directions when joining an already-active pull without an anchor", () => {
  const driver = enter();
  driver.log(100, "260|2026-11-27T00:00:00Z|0|1|0|1|0123456789abcdef");
  const cast = combatInput.cast("82BC", boss, undefined, { castTimeSeconds: 5 });
  expect(driver.log(1000, cast).alerts).toEqual([]);
  expect(driver.log(1500, combatInput.action("82BC", boss)).alerts).toEqual([]);
  expect(driver.log(2000, cast).alerts).toEqual([]);
  driver.log(3000, combatInput.cast("82D2", boss));
  expect(driver.log(4000, cast).alerts).toMatchObject([{ messageKey: "followDonutAvoidCleave" }]);
  expect(driver.log(5000, cast).alerts).toMatchObject([{ messageKey: "avoidSpheres" }]);
  driver.log(6000, "260|2026-11-27T00:00:00Z|0|0|0|1|0123456789abcdef");
  driver.log(7000, "260|2026-11-27T00:00:00Z|0|1|0|1|0123456789abcdef");
  expect(driver.log(106600, cast).alerts).toMatchObject([{ messageKey: "followDonut" }]);
});

it.each(["82D1", "82D2"])("recovers the final Superchain count from %s", (id) => {
  const driver = enter();
  driver.log(100, combatInput.cast(id, boss));
  expect(driver.log(1000, combatInput.cast("82BC", boss)).alerts).toMatchObject([
    { messageKey: "followDonutAvoidCleave" },
  ]);
});

it.each([
  ["fight/opening", 0, 500000],
  ["fight/reentry", 500000, 537400],
  ["fight/rotation", 537400, Infinity],
] as const)("preserves the schedule for %s with local timestamps", (id, origin, end) => {
  const parsed = parseTimeline({ path: "p12n.txt", source });
  expect(parsed.diagnostics).toEqual([]);
  const step = document.phases.find((phase) => phase.id === id);
  if (step === undefined) {
    throw new Error(`Missing P12N step ${id}`);
  }
  const rows = parsed.rows
    .filter((row) => row.kind === "event")
    .filter((row) => row.atMs >= origin && row.atMs < end && row.jump?.target !== 0)
    .flatMap((row) => {
      if (row.atMs === 500000) {
        return [];
      }
      return row.atMs === 537400 || row.jump !== undefined
        ? [{ ...row, signal: undefined }]
        : [row];
    });
  scheduleMatches(rows, step, origin);
});

it("enters the final phase only from its observed casts and repeats only on observed Superchain", () => {
  const idle = timelineRuntime.create(document);
  const pull = advance(idle, 0, "InCombat", combat);
  expect(advance(pull, 500000).phaseId).toBe("fight/opening");
  const palladion = advance(pull, 310000, "StartsUsing", { id: "82D1", source: boss.name });
  expect(palladion.phaseId).toBe("fight/reentry");
  const repeat = advance(palladion, 514000, "Ability", { id: "82BC", source: boss.name });
  expect(timelineRuntime.project(repeat, { horizonMs: 15000, maxRows: 10 }).rows).toContainEqual(
    expect.objectContaining({
      eventId: "fight/rotation/superchain-burst-5505",
      remainingMs: 13100,
    }),
  );
  const ultima = advance(idle, 500000, "StartsUsing", { id: "82D2", source: boss.name });
  expect(timelineRuntime.project(ultima, { horizonMs: 8000, maxRows: 10 }).rows).toEqual([
    expect.objectContaining({ eventId: "fight/reentry/theos-s-ultima-5178", remainingMs: 7000 }),
  ]);
});
