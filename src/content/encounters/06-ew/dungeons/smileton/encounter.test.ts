import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import sourceTimeline from "$project/tests/fixtures/cactbot/smileton.txt?raw";
import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import timeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "ew-dungeon-smileton");
if (registration === undefined) {
  throw new Error("Missing Smileton registration");
}

const entry = registration;
const document = timelineDocument.read(timeline);
const baseline = timelineRuntime.create(document);
const face = { id: "40000001", name: "Face" };
const smallFace = { id: "40000002", name: "Relatively Small Face" };
const cheese = { id: "40000003", name: "The Big Cheese" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Party Member" };
const mix = combatInput.cast("6738", face);
const seal = (id: string) => `SystemLogMessage 29:80000001:7DC:0:${id}:F`;
const begin = (id: string) => advance(baseline, 0, "SystemLogMessage", { id: "7DC", param1: id });
const upcoming = (frame: typeof baseline) =>
  timelineRuntime.project(frame, { horizonMs: 20_000, maxRows: 25 }).rows;
const delayTo = (frame: typeof baseline, id: string) =>
  upcoming(frame).find(({ eventId }) => eventId === id)?.remainingMs;

function startReplay(language = "en") {
  const driver = encounterDriver(entry, "smileton", language);
  driver.next(combatInput.zone(1, 0, "3D0"));
  driver.next({ kind: "playerSnapshot", elapsedMs: 1, playerId: player.id, job: 24 });
  driver.log(10, "260 104:0:0:0:0");
  driver.log(20, "260 104:0:1:0:1");
  return driver;
}

it("preserves source timings, visible rows, and clock-only syncs in each step", () => {
  const parsed = parseTimeline({ path: "smileton.txt", source: sourceTimeline });
  expect(parsed.diagnostics).toEqual([]);
  const rows = parsed.rows.filter((row) => row.kind === "event");
  const schedule = [
    { id: "face/opening", start: 1_000_000, end: 1_063_800, replaced: [1_000_000] },
    { id: "face/rotation", start: 1_063_800, end: 2_000_000, replaced: [1_063_800, 1_150_400] },
    { id: "frameworker/opening", start: 2_000_000, end: 3_000_000, replaced: [2_000_000] },
    { id: "big-cheese/opening", start: 3_000_000, end: 3_124_700, replaced: [3_000_000] },
    {
      id: "big-cheese/rotation",
      start: 3_124_700,
      end: Infinity,
      replaced: [3_124_700, 3_235_100],
    },
  ];
  for (const { id, start, end, replaced } of schedule) {
    const step = document.phases.find((phase) => phase.id === id);
    if (step === undefined) {
      throw new Error("Missing Smileton step " + id);
    }
    const body = rows.filter((row) => row.atMs >= start && row.atMs < end);
    for (const row of body) {
      if (replaced.includes(row.atMs)) {
        row.signal = undefined;
      }
    }
    scheduleMatches(body, step, start);
  }
});

it("keeps Face's same-ID mid-rotation and late forecast separate from the repeat", () => {
  const upsideDown = { id: "6739", source: face.name };
  expect(advance(baseline, 63800, "Ability", upsideDown).running).toBe(false);
  const opening = begin("EBE");
  expect(advance(opening, 63799).phaseId).toBe("face/opening");
  expect(advance(opening, 63799, "Ability", { ...upsideDown, source: "Other Actor" }).phaseId).toBe(
    "face/opening",
  );
  expect(
    delayTo(advance(opening, 63700, "Ability", upsideDown), "face/rotation/lines-of-fire-10720"),
  ).toBe(8200);
  const rotation = advance(opening, 63800);
  expect(rotation.phaseId).toBe("face/rotation");
  expect(
    delayTo(advance(rotation, 91300, "Ability", upsideDown), "face/rotation/lines-of-fire-10995"),
  ).toBe(8200);
  expect(
    delayTo(advance(rotation, 150400, "Ability", upsideDown), "face/rotation/lines-of-fire-10720"),
  ).toBe(8200);
  expect(
    delayTo(advance(rotation, 177900, "Ability", upsideDown), "face/rotation/lines-of-fire-11861"),
  ).toBe(8200);
  for (const atMs of [100400, 175399]) {
    expect(
      delayTo(advance(rotation, atMs, "Ability", upsideDown), "face/rotation/lines-of-fire-10720"),
    ).toBe(8200);
  }
  for (const atMs of [100399, 175400]) {
    const ignored = advance(rotation, atMs, "Ability", upsideDown);
    expect(ignored.scopes.map(({ id }) => id)).toEqual(rotation.scopes.map(({ id }) => id));
  }
});

it("corrects Frameworker's clock on the hidden sync and restarts even after the forecast ends", () => {
  const opening = begin("EBF");
  const synced = advance(opening, 18400, "Ability", { id: "674A", source: "Frameworker" });
  expect(delayTo(synced, "frameworker/opening/leap-forward-20228")).toBe(5200);
  const restarted = advance(synced, 160000, "SystemLogMessage", { id: "7DC", param1: "EBF" });
  expect(delayTo(restarted, "frameworker/opening/circular-saw-20110")).toBe(11000);
});

it.each([
  [combatInput.action("6739", face), "lines-of-fire-10720"],
  [combatInput.action("6739", face, { targetIndex: 0, targetCount: 4 }), "lines-of-fire-10720"],
  [combatInput.action("6739", face, { targetIndex: 1, targetCount: 4 }), "lines-of-fire-10720"],
])("synchronizes Upside Down from the first received action row", (line, nextId) => {
  const driver = startReplay();
  driver.log(100, seal("EBE"));
  driver.log(150500, line);
  expect(driver.upcoming()).toContainEqual(
    expect.objectContaining({ id: `face/rotation/${nextId}`, remainingMs: 8200 }),
  );
});

it.each(["674F", "6750"])(
  "uses Big Cheese %s only at the scheduled opening and repeat boundaries",
  (id) => {
    const cleave = { id, source: cheese.name };
    expect(advance(baseline, 124700, "Ability", cleave).running).toBe(false);
    const opening = begin("EC0");
    expect(advance(opening, 77100, "Ability", cleave).phaseId).toBe("big-cheese/opening");
    expect(advance(opening, 124699).phaseId).toBe("big-cheese/opening");
    expect(
      delayTo(advance(opening, 124500, "Ability", cleave), "big-cheese/rotation/iron-kiss-31378"),
    ).toBe(13100);
    const rotation = advance(opening, 124700);
    expect(rotation.phaseId).toBe("big-cheese/rotation");
    expect(
      delayTo(
        advance(rotation, 186500, "Ability", cleave),
        "big-cheese/rotation/dispense-explosives-31966",
      ),
    ).toBe(10100);
    for (const atMs of [205100, 235100, 265099]) {
      expect(
        delayTo(advance(rotation, atMs, "Ability", cleave), "big-cheese/rotation/iron-kiss-31378"),
      ).toBe(13100);
    }
    for (const atMs of [205099, 265100]) {
      const ignored = advance(rotation, atMs, "Ability", cleave);
      expect(ignored.scopes.map((scope) => scope.id)).toEqual(
        rotation.scopes.map((scope) => scope.id),
      );
    }
    expect(delayTo(advance(rotation, 235100), "big-cheese/rotation/iron-kiss-32483")).toBe(13200);
  },
);

it.each([45_000, 160_000])("uses a retry seal at %sms when both exit rows were lost", (atMs) => {
  const driver = startReplay();
  driver.log(100, seal("EBE"));
  driver.log(18300, combatInput.gain("ACB", smallFace, player, "00", 200));
  driver.log(atMs, seal("EBE"));
  expect(driver.upcoming()).toContainEqual(
    expect.objectContaining({ id: "face/opening/lines-of-fire-10090", remainingMs: 9000 }),
  );
  expect(driver.log(atMs + 16600, mix).alerts.map(({ messageKey }) => messageKey)).toEqual([
    "eitherFace",
  ]);
});

it.each(["SystemLogMessage 29:80000001:7DE:0:EBE:F", "260 104:0:0:0:0"])(
  "clears the arena clock on %s",
  (exit) => {
    const driver = startReplay();
    driver.log(100, seal("EBE"));
    driver.log(250, exit);
    expect(driver.upcoming()).toEqual([]);
  },
);

it("uses each observed color once and ignores other players and late removal of the old color", () => {
  const driver = startReplay();
  driver.log(100, seal("EBE"));
  expect(driver.log(16700, mix).alerts.map(({ messageKey }) => messageKey)).toEqual(["eitherFace"]);
  expect(driver.log(16701, mix).alerts).toEqual([]);
  driver.log(18300, combatInput.gain("ACB", smallFace, player, "00", 40));
  driver.log(18301, combatInput.gain("ACC", smallFace, other, "00", 40));
  expect(driver.log(30900, mix).alerts.map(({ messageKey }) => messageKey)).toEqual(["redFace"]);
  driver.log(32400, combatInput.gain("ACC", smallFace, player, "00", 100));
  driver.log(
    32401,
    `StatusRemove 1E:ACB:Effect:0.00:${smallFace.id}:${smallFace.name}:${player.id}:${player.name}:00:50000:50000`,
  );
  driver.log(72100, combatInput.action("6735", face));
  expect(driver.log(79700, mix).alerts.map(({ messageKey }) => messageKey)).toEqual(["blueFace"]);
  expect(driver.log(107300, mix).alerts.map(({ messageKey }) => messageKey)).toEqual([
    "checkFaceColor",
  ]);
});

it.each([
  combatInput.action("6738", face, { actionSequence: "A1" }),
  combatInput.action("6738", face, { actionSequence: "A1", targetIndex: 1, targetCount: 3 }),
])("clears stale color on either effect line when the cast log is missing", (resolution) => {
  const driver = startReplay();
  driver.log(18100, combatInput.action("6738", face, { actionSequence: "B1" }));
  driver.log(18300, combatInput.gain("ACB", smallFace, player, "00", 100));
  driver.log(32300, resolution);
  driver.log(32301, combatInput.gain("ACC", smallFace, player, "00", 100));
  driver.log(
    32302,
    combatInput.action("6738", face, {
      actionSequence: "000000a1",
      targetIndex: 2,
      targetCount: 3,
    }),
  );
  driver.log(
    32303,
    combatInput.action("6738", face, { actionSequence: "B1", targetIndex: 1, targetCount: 3 }),
  );
  driver.log(72000, combatInput.action("6735", face));
  expect(driver.log(79600, mix).alerts.map(({ messageKey }) => messageKey)).toEqual(["blueFace"]);

  const missingGain = startReplay();
  missingGain.log(18300, combatInput.gain("ACB", smallFace, player, "00", 100));
  missingGain.log(32300, resolution);
  expect(missingGain.log(79600, mix).alerts.map(({ messageKey }) => messageKey)).toEqual([
    "checkFaceColor",
  ]);
});

it("prefers the replacement gain when the old color's removal row is missing", () => {
  const driver = startReplay();
  driver.log(18300, combatInput.gain("ACB", smallFace, player, "00", 60));
  driver.log(32400, combatInput.gain("ACC", smallFace, player, "00", 60));
  driver.log(72100, combatInput.action("6735", face));
  expect(driver.log(79700, mix).alerts.map(({ messageKey }) => messageKey)).toEqual(["blueFace"]);
});

it.each([
  { time: 30800, expected: "redFace" },
  { time: 34899, expected: "redFace" },
  { time: 34900, expected: "checkFaceColor" },
  { time: 79600, expected: "checkFaceColor" },
])("limits color evidence to the prepared Mixed Feelings at $time", ({ time, expected }) => {
  const driver = startReplay();
  driver.log(18100, combatInput.gain("ACB", smallFace, player, "00", 90));
  driver.log(
    23200,
    combatInput.action("6735", face, { actionSequence: "B1", targetIndex: 1, targetCount: 3 }),
  );
  driver.log(
    23201,
    combatInput.action("6735", face, { actionSequence: "B1", targetIndex: 2, targetCount: 3 }),
  );
  expect(driver.log(time, mix).alerts.map(({ messageKey }) => messageKey)).toEqual([expected]);
});

it.each([
  { gain: 18100, nextPreparation: 72000, cast: 79600 },
  { gain: 81100, nextPreparation: 112700, cast: 120300 },
  { gain: 81100, nextPreparation: undefined, cast: 120300 },
])(
  "uses neutral guidance after a lost round before the cast at $cast",
  ({ gain, nextPreparation, cast }) => {
    const driver = startReplay();
    driver.log(gain, combatInput.gain("ACB", smallFace, player, "00", 90));
    if (nextPreparation !== undefined) {
      driver.log(nextPreparation, combatInput.action("6735", face));
    }
    expect(driver.log(cast, mix).alerts.map(({ messageKey }) => messageKey)).toEqual([
      "checkFaceColor",
    ]);
  },
);

it("uses neutral guidance after the opening expires or a color expires without a removal row", () => {
  const driver = startReplay();
  expect(driver.log(16600, mix).alerts.map(({ messageKey }) => messageKey)).toEqual([
    "checkFaceColor",
  ]);
  driver.log(16700, seal("EBE"));
  driver.log(35000, combatInput.gain("ACB", smallFace, player, "00", 10));
  expect(driver.log(47600, mix).alerts.map(({ messageKey }) => messageKey)).toEqual([
    "checkFaceColor",
  ]);

  const missedOpening = startReplay();
  missedOpening.log(100, seal("EBE"));
  expect(missedOpening.log(30900, mix).alerts.map(({ messageKey }) => messageKey)).toEqual([
    "checkFaceColor",
  ]);
});

it("uses the Korean actors and preserves cast responses with no timeline running", () => {
  const driver = startReplay("ko");
  const koreanFace = { ...face, name: "얼굴" };
  const koreanSmallFace = { ...smallFace, name: "작은 얼굴" };
  const koreanCheese = { ...cheese, name: "빅치즈" };
  driver.log(18300, combatInput.gain("ACB", koreanSmallFace, player, "00", 40));
  expect(
    driver
      .log(30800, combatInput.cast("6738", koreanFace))
      .alerts.map(({ messageKey }) => messageKey),
  ).toEqual(["redFace"]);
  expect(
    driver
      .log(43500, combatInput.cast("673E", koreanFace))
      .alerts.map(({ messageKey }) => messageKey),
  ).toEqual(["oneRowKnockback"]);
  expect(
    driver
      .log(70000, combatInput.cast("674F", koreanCheese))
      .alerts.map(({ messageKey }) => messageKey),
  ).toEqual(["global.goRight"]);
  expect(
    driver
      .log(77100, combatInput.cast("6750", koreanCheese))
      .alerts.map(({ messageKey }) => messageKey),
  ).toEqual(["global.goLeft"]);
  expect(driver.log(140000, combatInput.cast("6755", koreanCheese, other)).alerts).toEqual([]);
  expect(
    driver
      .log(140500, combatInput.cast("6755", koreanCheese, player))
      .alerts.map(({ messageKey }) => messageKey),
  ).toEqual(["global.spread"]);
  expect(
    driver.log(141900, combatInput.action("6754", koreanCheese, { target: player })).alerts,
  ).toEqual([]);
  expect(driver.failures).toEqual([]);
});

it("renders the combined Disassembler timeline label in English and Korean", async () => {
  const locale = await content.createI18n("en", entry.catalogs);
  const label = "Left Disassembler/Right Disassembler";
  expect(content.translateTimeline(locale, label, { language: "en" }).text).toBe(
    "Left/Right Disassembler",
  );
  expect(content.translateTimeline(locale, label, { language: "ko" }).text).toBe(
    "왼팔 분해포/오른팔 분해포",
  );
});
