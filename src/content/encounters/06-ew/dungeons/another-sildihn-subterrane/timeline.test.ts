import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import savageSource from "$project/tests/fixtures/cactbot/another_sildihn_subterrane-savage.txt?raw";
import normalSource from "$project/tests/fixtures/cactbot/another_sildihn_subterrane.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import savageTimeline from "$src/content/encounters/06-ew/dungeons/another-sildihn-subterrane-savage/timeline.kdl?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import normalTimeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const difficulties = [
  { difficulty: "normal", input: normalTimeline, source: normalSource },
  { difficulty: "savage", input: savageTimeline, source: savageSource },
] as const;

it.each(difficulties)(
  "matches each $difficulty boss schedule on its own clock",
  ({ input, source }) => {
    const doc = timelineDocument.read(input);
    const { rows, diagnostics } = parseTimeline({ path: "another_sildihn_subterrane.txt", source });
    expect(diagnostics).toEqual([]);
    expect(doc.phases).toHaveLength(3);
    const sourceEvents = rows.filter((row) => row.kind === "event");
    for (const [index, phase] of doc.phases.entries()) {
      const offset = index * 1_000_000;
      scheduleMatches(
        sourceEvents.filter((row) => row.atMs > offset && row.atMs < offset + 1_000_000),
        phase,
        offset,
      );
    }
  },
);

it.each(difficulties)(
  "starts and resets the $difficulty boss clocks on observed system messages",
  ({ input }) => {
    const doc = timelineDocument.read(input);
    const open = advance(timelineRuntime.create(doc), 1000, "SystemLogMessage", {
      id: "7DD",
      param1: "1087",
    });
    expect(timelineRuntime.project(open, { horizonMs: 30000, maxRows: 8 }).rows[0]).toMatchObject({
      eventId: "silkie/main/fizzling-suds-149",
      remainingMs: 14900,
    });
    const gladiator = advance(open, 380000, "SystemLogMessage", { id: "7DC", param1: "1088" });
    expect(
      timelineRuntime.project(gladiator, { horizonMs: 30000, maxRows: 8 }).rows[0],
    ).toMatchObject({
      eventId: "gladiator/main/flash-of-steel-10115",
      remainingMs: 11500,
    });
    const zeless = advance(gladiator, 780000, "SystemLogMessage", { id: "7DC", param1: "1089" });
    expect(timelineRuntime.project(zeless, { horizonMs: 30000, maxRows: 8 }).rows[0]).toMatchObject(
      {
        eventId: "zeless-gah/main/show-of-strength-20115",
        remainingMs: 11500,
      },
    );
    const wiped = advance(zeless, 800000, "SystemLogMessage", { id: "7DE" });
    expect(timelineRuntime.project(wiped, { horizonMs: 30000, maxRows: 8 }).rows).toEqual([]);
    const resumed = advance(wiped, 830000, "SystemLogMessage", { id: "7DC", param1: "1089" });
    expect(
      timelineRuntime.project(resumed, { horizonMs: 30000, maxRows: 8 }).rows[0],
    ).toMatchObject({
      eventId: "zeless-gah/main/show-of-strength-20115",
      remainingMs: 11500,
    });
  },
);

it.each([
  { name: "normal", input: normalTimeline, suds: "7759", flash: "7671", show: "74AF" },
  { name: "savage", input: savageTimeline, suds: "777C", flash: "77B3", show: "76C5" },
])("recovers each $name opening cast without its seal", ({ input, suds, flash, show }) => {
  const stopped = timelineRuntime.create(timelineDocument.read(input));
  const silkie = advance(stopped, 13200, "StartsUsing", { id: suds, source: "Silkie" });
  const gladiator = advance(silkie, 406800, "StartsUsing", {
    id: flash,
    source: "Gladiator of Sil'dih",
  });
  const caster = advance(gladiator, 806800, "StartsUsing", {
    id: show,
    source: "Shadowcaster Zeless Gah",
  });
  const next = (frame: typeof stopped) =>
    timelineRuntime.project(frame, { horizonMs: 20000, maxRows: 10 }).rows[0];
  expect(next(silkie)).toMatchObject({
    eventId: "silkie/main/fizzling-suds-149",
    remainingMs: 2700,
  });
  expect(next(gladiator)).toMatchObject({
    eventId: "gladiator/main/flash-of-steel-10115",
    remainingMs: 4700,
  });
  expect(next(caster)).toMatchObject({
    eventId: "zeless-gah/main/show-of-strength-20115",
    remainingMs: 4700,
  });
});
