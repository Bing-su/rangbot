import { createHash } from "node:crypto";
import { readFile, writeFile } from "node:fs/promises";
import { parseArgs } from "node:util";

import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { recordingSchema, replayTimelineRecording } from "$src/engine/timeline/timeline-recording";
import { z } from "zod";

const envelopeSchema = z.object({
  version: z.literal(1),
  timeline_sha256: z.string().regex(/^[\da-f]{64}$/),
  input_sha256: z.string().regex(/^[\da-f]{64}$/),
  recording: recordingSchema,
  not_checked: z.array(z.string()),
});

async function main() {
  const { positionals } = parseArgs({ allowPositionals: true });
  const args = z.tuple([z.string(), z.string(), z.string()]).parse(positionals);
  const [source, projection] = await Promise.all([
    readFile(args[0], "utf8"),
    readFile(args[1], "utf8"),
  ]);
  const envelope = envelopeSchema.parse(JSON.parse(projection));
  const timelineHash = createHash("sha256").update(source).digest("hex");
  if (timelineHash !== envelope.timeline_sha256) {
    throw new Error("Projection was prepared for a different timeline");
  }
  const result = replayTimelineRecording(timelineDocument.read(source), envelope.recording);
  const report = {
    timeline_sha256: timelineHash,
    input_sha256: envelope.input_sha256,
    observations: envelope.recording.observations.length,
    events: result.events,
    phases: result.phases,
    diagnostics: result.diagnostics,
    not_checked: envelope.not_checked,
  };
  await writeFile(args[2], `${JSON.stringify(report, null, 2)}\n`, { flag: "wx" });
  process.stdout.write(
    `${JSON.stringify({ report: args[2], observations: report.observations, events: report.events.length })}\n`,
  );
}

await main();
