import { convertTimeline } from "$project/scripts/cactbot/timeline-render";
import triggers from "$project/tests/fixtures/cactbot/r1n.ts.txt?raw";
import timeline from "$project/tests/fixtures/cactbot/r1n.txt?raw";
import { resolveTimelineTranslations } from "$src/compiler/timeline-translations";
import { content } from "$src/engine/content";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { parse } from "smol-toml";
import { expect, it, vi } from "vite-plus/test";
import { z } from "zod";

vi.setConfig({ testTimeout: 5000 });

// Exercise a real upstream fixture without requiring maintained Rangbot content to remain generated.
it("converts the R1N fixture and maps its loop seam without dropping source rows", () => {
  const sourcePath = "ui/raidboss/data/07-dt/raid/r1n",
    generated = convertTimeline(
      { path: `${sourcePath}.txt`, source: timeline },
      { path: `${sourcePath}.ts`, source: triggers },
      { title: "R1N fixture" },
    ),
    document = timelineDocument.read(
      resolveTimelineTranslations(generated.kdl, [
        content.readCatalog(generated.english),
        content.readCatalog(generated.korean),
      ]),
    ),
    report = z
      .object({
        rows: z.array(z.object({ line: z.number(), disposition: z.string(), eventId: z.string() })),
      })
      .parse(parse(generated.sourceMap));
  expect(report.rows).toHaveLength(101);
  expect(new Set(report.rows.map(({ line }) => line)).size).toBe(101);
  expect(timelinePlan.definitions(document)).toHaveLength(96);
  expect(report.rows.filter(({ disposition }) => disposition === "next-loop-head")).toEqual([
    {
      line: 144,
      disposition: "next-loop-head",
      eventId: "fight/main/loop/cycle/bloody-scratch-2728",
    },
  ]);
  expect(report.rows.filter(({ disposition }) => disposition === "wipe")).toHaveLength(1);
});
