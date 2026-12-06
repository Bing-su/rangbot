import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";
import timeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const eulogia = { id: "40000001", name: "Eulogia" };
const you = { id: "10000001", name: "Player" };
const second = { id: "10000002", name: "Other" };
const third = { id: "10000003", name: "Third" };
const marker = (target: typeof you, id: string) =>
  `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;

const entry = encounter(loadEncounterAssets("./encounters/06-ew/alliance/thaleia"));
function start(job: number = jobIds.WHM) {
  const run = encounterDriver(entry, "thaleia");
  run.next({ kind: "zoneSnapshot", zoneId: "49A", elapsedMs: 0 });
  run.next({ kind: "playerSnapshot", playerId: you.id, job, elapsedMs: 1 });
  return run;
}

it("resolves Rhyton once on the third target and alarms a marked healer", () => {
  const run = start();
  expect(run.log(100, marker(second, "01D7")).alerts).toEqual([]);
  expect(run.log(200, marker(third, "01D7")).alerts).toEqual([]);
  expect(run.log(300, marker(you, "01D7")).alerts).toMatchObject([
    { messageKey: "global.tankCleaveOnYou", severity: "alarm" },
  ]);
  expect(run.tick(800).alerts).toEqual([]);
});

it("uses the observed Sunbeam target when trailing marks are absent", () => {
  const run = start(jobIds.PLD);
  run.log(100, marker(you, "0158"));
  expect(run.tick(599).alerts).toEqual([]);
  expect(run.tick(600).alerts).toMatchObject([
    { messageKey: "global.tankCleaveOnYou", severity: "alert" },
  ]);
});

it("combines three Eulogia forms and resets the route after the third cast", () => {
  const run = start();
  expect(run.log(100, combatInput.cast("8A0A", eulogia)).alerts).toMatchObject([
    { messageKey: "formDirection.Left", durationMs: 4000 },
  ]);
  expect(run.log(200, combatInput.cast("8A0E", eulogia)).alerts).toMatchObject([
    { messageKey: "formDirection.Right", durationMs: 4000 },
  ]);
  expect(run.log(300, combatInput.cast("8A12", eulogia)).alerts).toMatchObject([
    {
      messageKey: "formSequence",
      severity: "info",
      durationMs: 19000,
      values: { form1: "Left", form2: "Right", form3: "Inside" },
    },
  ]);
  run.log(10000, combatInput.cast("8A0A", eulogia));
  expect(run.log(12000, combatInput.cast("8A12", eulogia)).alerts).toMatchObject([
    { messageKey: "formDirection.Inside", durationMs: 4000 },
  ]);
  expect(run.log(20000, combatInput.cast("8A0D", eulogia)).alerts).toMatchObject([
    { messageKey: "formDirection.Right", durationMs: 4000 },
  ]);
});

it.each(["8A08", "8A16"])("does not reuse Eulogia forms across boundary %s", (boundary) => {
  const run = start();
  run.log(100, combatInput.cast("8A0A", eulogia));
  run.log(200, combatInput.cast("8A0E", eulogia));
  run.log(5000, combatInput.action(boundary, eulogia));
  run.log(10000, combatInput.cast("8A0B", eulogia));
  expect(run.log(12000, combatInput.cast("8A12", eulogia)).alerts).toMatchObject([
    { messageKey: "formDirection.Inside", durationMs: 4000 },
  ]);
});

it("runs Thaliak's loop on the expected or observed clock", () => {
  const idle = timelineRuntime.create(timelineDocument.read(timeline));
  const opening = advance(idle, 0, "SystemLogMessage", { id: "7DC", param1: "1169" });
  const scheduled = advance(opening, 442100);
  expect(scheduled.phaseId).toBe("thaliak/rotation");
  const observed = advance(opening, 430000, "Ability", { id: "88C9", source: "Thaliak" });
  expect(observed.phaseId).toBe("thaliak/rotation");
  const firstRotationRow = (frame: typeof observed) =>
    timelineRuntime.project(frame, { horizonMs: 30000, maxRows: 15 }).rows[1];
  expect(firstRotationRow(scheduled)).toMatchObject({
    eventId: "thaliak/rotation/tetraktys-1-12809",
    remainingMs: 8000,
  });
  expect(firstRotationRow(observed)).toMatchObject({
    eventId: "thaliak/rotation/tetraktys-1-12809",
    remainingMs: 8000,
  });
});

it("uses seals for arena changes and Lofty Peaks for Oschon's second phase", () => {
  const idle = timelineRuntime.create(timelineDocument.read(timeline));
  const llymlaen = advance(idle, 0, "SystemLogMessage", { id: "7DC", param1: "116A" });
  expect(llymlaen.phaseId).toBe("llymlaen/opening");
  const oschon = advance(llymlaen, 300000, "SystemLogMessage", { id: "7DC", param1: "116B" });
  expect(oschon.phaseId).toBe("oschon/opening");
  const grown = advance(oschon, 405000, "StartsUsing", { id: "89A7", source: "Oschon" });
  expect(grown.phaseId).toBe("oschon-grown/opening");
  expect(timelineRuntime.project(grown, { horizonMs: 10000, maxRows: 6 }).rows[0]).toMatchObject({
    eventId: "oschon-grown/opening/lofty-peaks-35050",
    remainingMs: 5000,
  });
  expect(advance(grown, 520000, "SystemLogMessage", { id: "7DE" }).running).toBe(false);
});

it("selects Eulogia's late variants after the opening and replaces the previous route", () => {
  const idle = timelineRuntime.create(timelineDocument.read(timeline));
  const opening = advance(idle, 0, "SystemLogMessage", { id: "7DC", param1: "116D" });
  const early = advance(opening, 169700, "StartsUsing", { id: "8A3B", source: "Eulogia" });
  expect(early.phaseId).toBe("eulogia/opening");
  const first = advance(early, 420300, "Ability", { id: "8A08", source: "Eulogia" });
  expect(first.phaseId).toBe("eulogia-repeat/quintessence");
  const solarFans = advance(first, 470000, "StartsUsing", { id: "8A3B", source: "Eulogia" });
  expect(solarFans.phaseId).toBe("eulogia-repeat/solar-fans");
  const tridents = advance(solarFans, 482000, "StartsUsing", { id: "8A4E", source: "Eulogia" });
  expect(tridents.phaseId).toBe("eulogia-repeat/torrential-tridents");
  const rows = timelineRuntime.project(tridents, { horizonMs: 10000, maxRows: 6 }).rows;
  expect(rows[0]).toMatchObject({
    eventId: "eulogia-repeat/torrential-tridents/torrential-tridents-53020",
    remainingMs: 2000,
  });
  expect(rows.some(({ eventId }) => eventId.includes("solar-fans"))).toBe(false);
});

it("keeps Eulogia's opening gate and the repeat's 100 millisecond reentry boundary", () => {
  const idle = timelineRuntime.create(timelineDocument.read(timeline));
  const opening = advance(idle, 0, "SystemLogMessage", { id: "7DC", param1: "116D" });
  const fansCast = { id: "8A3B", source: "Eulogia" };
  const early = advance(opening, 399999, "StartsUsing", fansCast);
  expect(early.phaseId).toBe("eulogia/opening");
  const first = advance(early, 400000, "StartsUsing", fansCast);
  expect(first.phaseId).toBe("eulogia-repeat/solar-fans");
  const duplicate = advance(first, 400099, "StartsUsing", fansCast);
  expect(timelineRuntime.project(duplicate, { horizonMs: 4000, maxRows: 5 }).rows[0]).toMatchObject(
    {
      remainingMs: 2901,
    },
  );
  const repeated = advance(duplicate, 400100, "StartsUsing", fansCast);
  expect(timelineRuntime.project(repeated, { horizonMs: 4000, maxRows: 5 }).rows[0]).toMatchObject({
    remainingMs: 3000,
  });
});
