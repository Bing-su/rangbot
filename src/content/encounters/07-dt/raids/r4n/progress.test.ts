import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import {
  r4nBoss as boss,
  r4nCleave as cleave,
  r4nPosition as position,
} from "$project/tests/helpers/r4n";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-raid-r4n");
if (registration === undefined) {
  throw new Error("Missing R4N");
}
const entry = registration;
function driver() {
  const run = encounterDriver(entry, "r4n-progress");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4CF" });
  return run;
}

it.each(["en", "ko"])(
  "keeps unknown clone order explicit in %s at the original warning time",
  async (language) => {
    const run = driver();
    run.log(0, "260 104:1:1:1:1");
    run.log(100, cleave("40000002", "left"));
    run.log(200, position("40000002", Math.PI));
    expect(run.tick(599).alerts).toEqual([]);
    const frame = run.tick(600);
    expect(frame.alerts).toMatchObject([
      {
        messageKey: "cloneSequenceUnknown",
        speechKey: "cloneSequenceUnknown",
        dueMs: 600,
        durationMs: 7300,
        severity: "info",
      },
    ]);
    expect(frame.positionRequests).toEqual([]);
    const locale = await content.createI18n(language, entry.catalogs);
    expect(content.translate(locale, "cloneSequenceUnknown").text).toBe(
      language === "en" ? "Watch cleaves (sequence unknown)" : "측면 공격 확인 (순서 불명)",
    );
  },
);

it("discards pre-checkpoint clones when recovering progress", () => {
  const run = driver();
  for (const [index, side, heading] of [
    [2, "left", Math.PI],
    [3, "right", Math.PI / 2],
    [4, "left", Math.PI],
    [5, "right", Math.PI],
  ] as const) {
    const id = `4000000${index}`;
    run.log(index * 100, position(id, heading));
    run.log(index * 100 + 1, cleave(id, side));
  }
  expect(run.tick(701).alerts).toMatchObject([{ messageKey: "cloneSequenceUnknown" }]);
  run.log(800, combatInput.action("9B56", boss));
  run.log(900, position(boss.id, 0));
  expect(run.log(1000, combatInput.cast("92BC", boss)).alerts).toMatchObject([
    {
      messageKey: "cloneSequenceUnknown",
      dueMs: 1000,
      durationMs: 7300,
    },
  ]);
  expect(run.failures).toEqual([]);
});

it("cancels an unknown preview invalidated by a progress checkpoint", () => {
  const run = driver();
  run.log(100, cleave("40000002", "left"));
  run.log(200, combatInput.action("9B56", boss));
  expect(run.tick(600).alerts).toEqual([]);
});

it("preserves a pending grouped preview across duplicate and earlier milestones", () => {
  const run = driver();
  run.log(100, combatInput.action("9B56", boss));
  run.log(200, position("40000002", Math.PI));
  run.log(210, cleave("40000002", "left"));
  run.log(300, position("40000003", Math.PI / 2));
  run.log(310, cleave("40000003", "right"));
  run.log(400, combatInput.action("9B56", boss));
  run.log(500, combatInput.action("92AD", boss));
  expect(run.tick(810).alerts).toMatchObject([
    { messageKey: "twice", dueMs: 810, values: { dir: "NE" } },
  ]);
});

it.each([0, 1, 2, 3])(
  "does not present an incomplete grouped combo with %i observed clones",
  (count) => {
    const run = driver();
    run.log(100, combatInput.action("9B56", boss));
    for (let index = 0; index < count; index += 1) {
      const id = `4000000${index + 2}`;
      run.log(200 + index * 10, position(id, Math.PI));
      run.log(201 + index * 10, cleave(id, "left"));
    }
    const frame = run.log(300, combatInput.cast("92BC", boss));
    expect(frame.alerts).toMatchObject([
      { messageKey: "cloneSequenceUnknown", dueMs: 300, durationMs: 7300 },
    ]);
    expect(frame.positionRequests).toEqual([]);
  },
);

it("establishes grouped progress after two observed boss casts even without the opening", () => {
  const run = driver();
  for (const atMs of [100, 2000]) {
    expect(run.log(atMs, combatInput.cast("92BC", boss)).alerts).toMatchObject([
      { messageKey: "cloneSequenceUnknown", dueMs: atMs, durationMs: 7300 },
    ]);
    run.tick(atMs + 1000);
  }
  run.log(3100, position("40000002", Math.PI));
  run.log(3200, cleave("40000002", "left"));
  expect(run.tick(3700).alerts).toEqual([]);
  run.log(3800, position("40000003", Math.PI / 2));
  run.log(3900, cleave("40000003", "right"));
  expect(run.tick(4400).alerts).toMatchObject([{ messageKey: "twice", values: { dir: "NE" } }]);
});

it("does not use a previous pull's opening or progress after wipe", () => {
  const run = driver();
  run.log(0, "260 104:1:0:1:1");
  run.log(0, "260 104:1:1:1:1");
  run.log(100, combatInput.action("9B56", boss));
  run.log(200, "Director 21:80000000:4000000F:00:00:00:00");
  run.log(300, cleave("40000002", "left"));
  expect(run.tick(800).alerts).toMatchObject([{ messageKey: "cloneSequenceUnknown" }]);
});

it("cancels the unknown clone preview when the boss cast takes over", () => {
  const run = driver();
  run.log(100, cleave("40000002", "left"));
  expect(run.log(200, combatInput.cast("92BC", boss)).alerts).toMatchObject([
    { messageKey: "cloneSequenceUnknown", dueMs: 200 },
  ]);
  expect(run.tick(600).alerts).toEqual([]);
  expect(run.session.positionRequests).toEqual([]);
});
