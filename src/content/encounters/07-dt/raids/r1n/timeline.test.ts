import protocolExamples from "$project/tests/fixtures/protocol-log-examples.json";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { resolveTimelineTranslations } from "$src/compiler/timeline-translations";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { replay } from "$src/engine/replay";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineInput } from "$src/engine/timeline/timeline-input";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { describe, expect, it, vi } from "vite-plus/test";

import english from "./en.toml?raw";
import korean from "./ko.toml?raw";
import timeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(
    resolveTimelineTranslations(timeline, [
      content.readCatalog(english),
      content.readCatalog(korean),
    ]),
  ),
  registration = registry.find(({ id }) => id === "dt-raid-r1n"),
  advance = (
    frame: ReturnType<typeof timelineRuntime.create>,
    atMs: number,
    signals: { kind: string; fields: Record<string, string> }[] = [],
  ) => timelineRuntime.step(frame, { kind: "advance", atMs, signals }),
  startSignal = { kind: "InCombat", fields: { inGameCombat: "1", isGameEntering: "1" } },
  // Frozen runtime frames let independent cases share the large compiled opening safely.
  openingFrame = advance(timelineRuntime.create(document), 0, [startSignal]),
  // Every seam sample is later than this prefix; do not replay the first eight minutes for each boundary.
  beforeLoopSeam = advance(openingFrame, 489_000),
  startLine = "260|2026-11-06T00:00:00Z|0|1|0|1|0123456789abcdef",
  idleLine = "260|2026-11-06T00:00:00Z|0|0|0|0|0123456789abcdef",
  sourceId = "r1n-timeline",
  log = (sequence: number, elapsedMs: number, line: string) => ({
    kind: "log",
    sourceId,
    sequence,
    elapsedMs,
    line,
    imported: false,
  }),
  zone = { kind: "zoneSnapshot", sourceId, sequence: 1, elapsedMs: 0, zoneId: "4C9" },
  beginning = [zone, log(2, 0, idleLine), log(3, 0, startLine)];

if (registration === undefined) {
  throw new Error(
    `R1N timeline must be registered; discovered: ${registry.map(({ id }) => id).join(", ")}`,
  );
}

describe("R1N content", () => {
  it("validates the current parser profile and territory", () => {
    expect(timelineInput.inspect(document).diagnostics).toEqual([]);
    expect(registration.zoneIds).toEqual(["4C9"]);
  });

  it("preserves disabled syncs, duration bars and bilingual labels independently", async () => {
    const definitions = timelinePlan.definitions(document),
      instance = await content.createI18n("en", registration.catalogs);
    expect(
      definitions.find(({ id }) => id === "fight/main/leaping-one-two-paw-jump-2416")?.syncs,
    ).toEqual([]);
    expect(
      definitions.find(({ id }) => id === "fight/main/mouser-telegraphs-886")?.durationMs,
    ).toBe(8700);
    expect(definitions.some(({ id }) => id === "fight/main/sync-89")).toBe(false);
    expect(document.phases[0]?.syncs.some(({ signal }) => signal.atMs === 8900)).toBe(true);
    expect(content.translateTimeline(instance, "Bloody Scratch", { language: "ko" })).toMatchObject(
      {
        text: "피묻은 손톱자국",
      },
    );
    expect(content.readCatalog(korean).names).toMatchObject({
      "Black Cat": "블랙 캣",
      "Copy Cat": "카피 캣",
    });
  });
});

describe("R1N timeline execution", () => {
  it("previews the first loop head thirty seconds ahead with the eventual occurrence identity", () => {
    const before = advance(openingFrame, 242_800),
      active = advance(before, 270_200);
    const preview = timelineRuntime
      .upcoming(before, 100)
      .find(({ eventId }) => eventId === "fight/main/loop/cycle/bloody-scratch-2728");
    expect(preview?.remainingMs).toBe(30_000);
    expect(preview?.occurrenceId).toBe(
      timelineRuntime
        .upcoming(active, 100)
        .find(({ eventId }) => eventId === "fight/main/loop/cycle/bloody-scratch-2728")
        ?.occurrenceId,
    );
    expect(
      timelineRuntime
        .upcoming(active, 100)
        .find(({ eventId }) => eventId === "fight/main/loop/cycle/bloody-scratch-2728")
        ?.remainingMs,
    ).toBe(2600);
  });

  it.each([
    [500.25, 500.25],
    [1000, 0],
    [120_000, 0],
  ])(
    "uses repeated initial signals for sync without restarting the pull at %s",
    (atMs, originMs) => {
      const initial = openingFrame,
        repeated = advance(initial, atMs, [startSignal]);
      expect(repeated.clocks.find(({ id }) => id !== "fight")?.originMs).toBe(originMs);
      expect(repeated.generation).toBe(initial.generation);
      expect(repeated.cancelledScopes).toEqual([]);
    },
  );

  it("selects the earliest-ending overlapping source sync window", () => {
    const frame = advance(openingFrame, 29_000, [
      { kind: "Ability", fields: { id: "930A", source: "Black Cat" } },
    ]);
    expect(frame.diagnostics).toEqual([]);
    expect(frame.clocks.find(({ id }) => id !== "fight")?.originMs).toBe(1200);
  });

  it("predicts the opening and two later loop heads without duplicate boundary rows", () => {
    const frame = advance(openingFrame, 711_600),
      heads = frame.cues.filter(
        ({ eventId }) => eventId === "fight/main/loop/cycle/bloody-scratch-2728",
      );
    expect(heads.map(({ dueMs }) => dueMs)).toEqual([272_800, 492_200, 711_600]);
    expect(new Set(heads.map(({ occurrenceId }) => occurrenceId)).size).toBe(3);
    expect(
      frame.cues.find(({ eventId }) => eventId === "fight/main/bloody-scratch-136")?.dueMs,
    ).toBe(13_600);
    expect(frame.cues.some(({ eventId }) => eventId === "bloody-scratch-4922")).toBe(false);
    expect(frame.diagnostics).toEqual([]);
  });

  it.each([
    [489_700, 499_800],
    [494_699.75, 504_799.75],
    [494_700, 502_300],
    [489_600, 502_300],
    [494_800, 502_300],
  ])("resynchronizes across the loop seam at %i", (atMs, nextMiddleMs) => {
    const corrected = advance(beforeLoopSeam, atMs, [
        { kind: "Ability", fields: { id: "9340", source: "Black Cat" } },
      ]),
      next = advance(corrected, 510_000),
      middle = next.cues.find(({ eventId }) => eventId === "fight/main/loop/cycle/middle-2829");
    expect(middle?.dueMs).toBe(nextMiddleMs);
    expect(corrected.diagnostics).toEqual([]);
    expect(next.diagnostics).toEqual([]);
  });

  it.each(["Black Cat", "블랙 캣", "Unrelated"])(
    "matches cast sources independently of display language: %s",
    (source) => {
      const frame = advance(openingFrame, 9000, [
        { kind: "StartsUsing", fields: { id: "9340", source } },
      ]);
      expect(frame.clocks.find(({ id }) => id !== "fight")?.originMs).toBe(
        source === "Unrelated" ? 0 : 100,
      );
      expect(frame.diagnostics).toEqual([]);
    },
  );
});

describe("R1N ordinary ordered session", () => {
  it.each(["initial", "restored"])(
    "does not treat a %s in-combat snapshot as a new pull",
    (kind) => {
      const run = runEncounter(
        registration.encounter,
        kind === "initial" ? [zone] : beginning,
        sourceId,
      );
      if (kind === "restored") {
        run.next({ kind: "sourceLost", elapsedMs: 1000 });
        run.log(1100, "Territory 01:4C9:AAC Light-heavyweight M1");
      }
      run.log(2000, startLine);
      run.log(2500, startLine);
      expect(run.session.structured?.frame.running).toBe(false);
      expect(run.upcoming()).toEqual([]);
      run.log(3000, "StartsCasting 14:40000001:Black Cat:9309:Action:E0000000::4.70:0:0:0:0");
      expect(run.session.alerts).toMatchObject([
        { messageKey: "global.leftThenRight", dueMs: 3000 },
      ]);
      expect(run.session.structured?.frame.running).toBe(false);
      run.log(4000, idleLine);
      run.log(5000, startLine);
      expect(run.session.structured?.frame.running).toBe(true);
      expect(run.upcoming()).toContainEqual({
        id: "fight/main/bloody-scratch-136",
        remainingMs: 13600,
      });
      expect(run.failures).toEqual([]);
    },
  );

  it("resolves overlapping source windows through the ordinary session", () => {
    const example = protocolExamples.find(
      ({ name, line }) => name === "Ability" && line.startsWith("21|"),
    );
    if (example === undefined) {
      throw new Error("Ability protocol fixture is required");
    }
    const fields = example.line.split("|");
    fields[3] = "Black Cat";
    fields[4] = "930A";
    const { session: current } = runEncounter(
      registration.encounter,
      [...beginning, log(4, 29_000, fields.join("|"))],
      sourceId,
    );
    expect(current.structured?.frame.clocks.find(({ id }) => id !== "fight")?.originMs).toBe(1200);
  });

  it.each(["Black Cat", "블랙 캣"])("starts and syncs parsed logs from %s", (boss) => {
    const { session: current } = runEncounter(
      registration.encounter,
      [
        ...beginning,
        log(
          4,
          9000,
          `[12:00:00.000] StartsCasting 14:40000001:${boss}:9340:Action:E0000000::4.70:0:0:0:0`,
        ),
      ],
      sourceId,
    );
    expect(current.structured?.frame.running).toBe(true);
    expect(current.structured?.frame.clocks.find(({ id }) => id !== "fight")?.originMs).toBe(100);
    expect(current.alerts).toMatchObject([{ messageKey: "global.aoe" }]);
  });

  it("does not infer a start from a cast or an imported combat record", () => {
    const noStart = runEncounter(
        registration.encounter,
        [
          zone,
          log(
            2,
            9000,
            "[12:00:00.000] StartsCasting 14:40000001:Black Cat:9340:Action:E0000000::4.70:0:0:0:0",
          ),
        ],
        sourceId,
      ),
      imported = replay.runOrdered(registration.encounter, sourceId, [
        zone,
        { ...log(2, 0, startLine), imported: true },
      ]);
    expect(noStart.session.structured?.frame.running).toBe(false);
    expect(imported.current.session.structured?.frame.running).toBe(false);
    expect(imported.frames[1]?.outcome).toBe("skippedImport");
  });

  it("wipes, stays idle and starts a fresh pull through the same parser and session", () => {
    const { session: current, frames } = runEncounter(
      registration.encounter,
      [
        ...beginning,
        log(4, 10_000, "[17:23:28.678] Director 21:80034E6C:4000000F:B5D:00:00:00"),
        { kind: "tick", sourceId, sequence: 5, elapsedMs: 20_000 },
        log(6, 20_500, idleLine),
        log(7, 21_000, startLine),
      ],
      sourceId,
    );
    expect(frames[3]?.structured?.frame.running).toBe(false);
    expect(frames[4]?.structured?.frame.running).toBe(false);
    expect(current.structured?.frame.running).toBe(true);
    expect(current.structured?.frame.clocks.find(({ id }) => id === "fight")?.originMs).toBe(
      21_000,
    );
  });

  it.each(["sourceLost", "reset"])("clears the timeline on %s", (kind) => {
    const { session: current } = runEncounter(
      registration.encounter,
      [
        ...beginning,
        {
          kind,
          sourceId,
          sequence: 4,
          elapsedMs: 1000,
        },
      ],
      sourceId,
    );
    expect(current.structured?.frame.running).toBe(false);
  });

  it("clears the timeline when an actual territory record leaves the encounter", () => {
    const { session: current } = runEncounter(
      registration.encounter,
      [...beginning, log(4, 1000, "[12:00:00.000] Territory 01:123:Other")],
      sourceId,
    );
    expect(current.structured?.frame.running).toBe(false);
  });
});
