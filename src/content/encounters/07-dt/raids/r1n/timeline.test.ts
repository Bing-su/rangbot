import importRecipe from "$project/docs/imports/cactbot.toml?raw";
import { generatedManifest, hash } from "$project/scripts/cactbot/files";
import { timelineRecipeSchema } from "$project/scripts/cactbot/timeline-lowering";
import { convertTimeline } from "$project/scripts/cactbot/timeline-render";
import upstreamTriggers from "$project/tests/fixtures/cactbot/r1n.ts.txt?raw";
import upstreamTimeline from "$project/tests/fixtures/cactbot/r1n.txt?raw";
import protocolExamples from "$project/tests/fixtures/protocol-log-examples.json";
import { registry } from "$src/content/registry";
import { resolveTimelineTranslations } from "$src/content/timeline-translations";
import { content } from "$src/engine/content";
import { replay } from "$src/engine/replay";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineInput } from "$src/engine/timeline/timeline-input";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { parse } from "smol-toml";
import { describe, expect, it, vi } from "vite-plus/test";
import { z } from "zod";

import english from "./en.toml?raw";
import manifest from "./import.toml?raw";
import korean from "./ko.toml?raw";
import timeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const sourcePath = "ui/raidboss/data/07-dt/raid/r1n",
  metadata = z
    .object({ metadata: z.record(z.string(), z.unknown()) })
    .parse(parse(manifest)).metadata,
  sourceHashes = (source: string) => {
    // Git checks fixtures out as LF; provenance still records the original checkout bytes.
    const lf = source.replaceAll("\r\n", "\n");
    return [hash(lf), hash(lf.replaceAll("\n", "\r\n"))];
  },
  recipe = z
    .object({ timelines: z.object({ r1n: timelineRecipeSchema }) })
    .parse(parse(importRecipe)).timelines.r1n,
  document = timelineDocument.read(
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
  startSignal = { kind: "InCombat", fields: { inGameCombat: "1" } },
  start = () => advance(timelineRuntime.create(document), 0, [startSignal]),
  startLine = "260|2026-11-06T00:00:00Z|0|1|0|1|0123456789abcdef",
  sourceId = "r1n-timeline",
  log = (sequence: number, elapsedMs: number, line: string) => ({
    kind: "log",
    sourceId,
    sequence,
    elapsedMs,
    line,
    imported: false,
  }),
  beginning = [
    { kind: "zoneSnapshot", sourceId, sequence: 1, elapsedMs: 0, zoneId: "4C9" },
    log(2, 0, startLine),
  ];

if (registration === undefined) {
  throw new Error(
    `R1N timeline must be registered; discovered: ${registry.map(({ id }) => id).join(", ")}`,
  );
}

describe("R1N source accounting", () => {
  it("reproduces generated artifacts from pinned fixtures without the upstream checkout", () => {
    const generated = convertTimeline(
      { path: `${sourcePath}.txt`, source: upstreamTimeline },
      { path: `${sourcePath}.ts`, source: upstreamTriggers },
      recipe,
    );
    expect(generated.kdl).toBe(timeline);
    expect(generated.english).toBe(english);
    expect(generated.korean).toBe(korean);
    expect(parse(generated.sourceMap)).toEqual(metadata.conversion);
    expect(
      parse(
        generatedManifest(
          {
            "timeline.kdl": generated.kdl,
            "en.toml": generated.english,
            "ko.toml": generated.korean,
          },
          metadata,
        ),
      ),
    ).toEqual(parse(manifest));
  });

  it("accounts for every active source line and aliases only the duplicate loop boundary", () => {
    const map = z
      .object({
        rows: z.array(z.object({ line: z.number(), disposition: z.string(), eventId: z.string() })),
      })
      .parse(metadata.conversion);
    expect(map.rows).toHaveLength(101);
    expect(new Set(map.rows.map(({ line }) => line)).size).toBe(101);
    expect(timelinePlan.definitions(document)).toHaveLength(96);
    expect(map.rows.filter(({ disposition }) => disposition === "next-loop-head")).toEqual([
      { line: 144, disposition: "next-loop-head", eventId: "bloody-scratch-2728" },
    ]);
    expect(map.rows.filter(({ disposition }) => disposition === "wipe")).toHaveLength(1);
  });

  it("pins source content and validates the current parser profile", () => {
    const source = z
      .object({
        revision: z.string(),
        files: z.array(z.object({ path: z.string(), sha256: z.string() })),
      })
      .parse(metadata.source);
    expect(source.revision).toBe("e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b");
    expect(sourceHashes(upstreamTimeline)).toContain(
      source.files.find(({ path }) => path === `${sourcePath}.txt`)?.sha256,
    );
    expect(sourceHashes(upstreamTriggers)).toContain(
      source.files.find(({ path }) => path === `${sourcePath}.ts`)?.sha256,
    );
    expect(timelineInput.inspect(document).diagnostics).toEqual([]);
    expect(registration.zoneIds).toEqual(["4C9"]);
  });

  it("preserves disabled syncs, duration bars and bilingual labels independently", async () => {
    const definitions = timelinePlan.definitions(document),
      instance = await content.createI18n("en", registration.catalogs);
    expect(definitions.find(({ id }) => id === "leaping-one-two-paw-jump-2416")?.syncs).toEqual([]);
    expect(definitions.find(({ id }) => id === "mouser-telegraphs-886")?.durationMs).toBe(8700);
    expect(definitions.find(({ id }) => id === "sync-89")?.visible).toBe(false);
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
    const before = advance(start(), 242_800),
      active = advance(before, 270_200);
    const preview = timelineRuntime
      .upcoming(before, 100)
      .find(({ eventId }) => eventId === "bloody-scratch-2728");
    expect(preview?.remainingMs).toBe(30_000);
    expect(preview?.occurrenceId).toBe(
      timelineRuntime.upcoming(active, 100).find(({ eventId }) => eventId === "bloody-scratch-2728")
        ?.occurrenceId,
    );
    expect(
      timelineRuntime.upcoming(active, 100).find(({ eventId }) => eventId === "bloody-scratch-2728")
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
      const initial = start(),
        repeated = advance(initial, atMs, [startSignal]);
      expect(repeated.clocks.find(({ id }) => id !== "fight")?.originMs).toBe(originMs);
      expect(repeated.generation).toBe(initial.generation);
      expect(repeated.cancelledScopes).toEqual([]);
    },
  );

  it("selects the earliest-ending overlapping source sync window", () => {
    const frame = advance(start(), 29_000, [
      { kind: "Ability", fields: { id: "930A", source: "Black Cat" } },
    ]);
    expect(frame.diagnostics).toEqual([]);
    expect(frame.clocks.find(({ id }) => id !== "fight")?.originMs).toBe(1200);
  });

  it("predicts the opening and two later loop heads without duplicate boundary rows", () => {
    const frame = advance(start(), 711_600),
      heads = frame.cues.filter(({ eventId }) => eventId === "bloody-scratch-2728");
    expect(heads.map(({ dueMs }) => dueMs)).toEqual([272_800, 492_200, 711_600]);
    expect(new Set(heads.map(({ occurrenceId }) => occurrenceId)).size).toBe(3);
    expect(frame.cues.find(({ eventId }) => eventId === "bloody-scratch-136")?.dueMs).toBe(13_600);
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
    const corrected = advance(start(), atMs, [
        { kind: "Ability", fields: { id: "9340", source: "Black Cat" } },
      ]),
      next = advance(corrected, 510_000),
      middle = next.cues.find(({ eventId }) => eventId === "middle-2829");
    expect(middle?.dueMs).toBe(nextMiddleMs);
    expect(corrected.diagnostics).toEqual([]);
    expect(next.diagnostics).toEqual([]);
  });

  it.each(["Black Cat", "블랙 캣", "Unrelated"])(
    "matches cast sources independently of display language: %s",
    (source) => {
      const frame = advance(start(), 9000, [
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
    const { current } = replay.runOrdered(registration.encounter, sourceId, [
      ...beginning,
      log(3, 29_000, fields.join("|")),
    ]);
    expect(
      current.session.structured?.frame.clocks.find(({ id }) => id !== "fight")?.originMs,
    ).toBe(1200);
  });

  it.each(["Black Cat", "블랙 캣"])("starts and syncs parsed logs from %s", (boss) => {
    const { current } = replay.runOrdered(registration.encounter, sourceId, [
      ...beginning,
      log(
        3,
        9000,
        `[12:00:00.000] StartsCasting 14:40000001:${boss}:9340:Action:E0000000::4.70:0:0:0:0`,
      ),
    ]);
    expect(current.session.structured?.frame.running).toBe(true);
    expect(
      current.session.structured?.frame.clocks.find(({ id }) => id !== "fight")?.originMs,
    ).toBe(100);
    expect(current.session.alerts).toMatchObject([{ messageKey: "global.aoe" }]);
  });

  it("does not infer a start from a cast or an imported combat record", () => {
    const noStart = replay.runOrdered(registration.encounter, sourceId, [
        beginning[0],
        log(
          2,
          9000,
          "[12:00:00.000] StartsCasting 14:40000001:Black Cat:9340:Action:E0000000::4.70:0:0:0:0",
        ),
      ]),
      imported = replay.runOrdered(registration.encounter, sourceId, [
        beginning[0],
        { ...log(2, 0, startLine), imported: true },
      ]);
    expect(noStart.current.session.structured?.frame.running).toBe(false);
    expect(imported.current.session.structured?.frame.running).toBe(false);
    expect(imported.frames[1]?.outcome).toBe("skippedImport");
  });

  it("wipes, stays idle and starts a fresh pull through the same parser and session", () => {
    const { current, frames } = replay.runOrdered(registration.encounter, sourceId, [
      ...beginning,
      log(3, 10_000, "[17:23:28.678] Director 21:80034E6C:4000000F:B5D:00:00:00"),
      { kind: "tick", sourceId, sequence: 4, elapsedMs: 20_000 },
      log(5, 21_000, startLine),
    ]);
    expect(frames[2]?.state.session.structured?.frame.running).toBe(false);
    expect(frames[3]?.state.session.structured?.frame.running).toBe(false);
    expect(current.session.structured?.frame.running).toBe(true);
    expect(
      current.session.structured?.frame.clocks.find(({ id }) => id === "fight")?.originMs,
    ).toBe(21_000);
  });

  it.each(["sourceLost", "reset"])("clears the timeline on %s", (kind) => {
    const { current } = replay.runOrdered(registration.encounter, sourceId, [
      ...beginning,
      {
        kind,
        sourceId,
        sequence: 3,
        elapsedMs: 1000,
      },
    ]);
    expect(current.session.structured?.frame.running).toBe(false);
  });

  it("clears the timeline when an actual territory record leaves the encounter", () => {
    const { current } = replay.runOrdered(registration.encounter, sourceId, [
      ...beginning,
      log(3, 1000, "[12:00:00.000] Territory 01:123:Other"),
    ]);
    expect(current.session.structured?.frame.running).toBe(false);
  });
});
