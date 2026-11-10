import { execFile } from "node:child_process";
import { readFile, readdir } from "node:fs/promises";
import path from "node:path";
import { promisify } from "node:util";

import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { z } from "zod";

const execute = promisify(execFile);
const recordingSchema = z.object({
  end_ms: z.number().int().nonnegative(),
  observations: z.array(
    z.object({
      at_ms: z.number().int().nonnegative(),
      type: z.string(),
      fields: z.record(z.string(), z.string()),
    }),
  ),
});
const rustOutputSchema = z.object({
  recordings: z.record(
    z.string(),
    z.array(
      z.object({
        at_ms: z.number(),
        action: z.string(),
        event: z.object({ id: z.string() }).optional(),
      }),
    ),
  ),
});

const forecastSchema = z.object({
  phase: z.string().nullable(),
  events: z.array(z.object({ id: z.string(), at_ms: z.number() })),
  alternatives: z.array(
    z.object({
      choice_id: z.string(),
      option_id: z.string(),
      at_ms: z.number(),
      state: z.string(),
      omitted: z.number(),
      events: z.array(z.object({ id: z.string(), at_ms: z.number() })),
    }),
  ),
});

function checkAlternatives(
  frame: ReturnType<typeof timelineRuntime.create>,
  forecast: z.infer<typeof forecastSchema>,
  filePath: string,
) {
  const projection = timelineRuntime.project(frame, { horizonMs: 10000, maxRows: 10000 });
  const expected = projection.alternatives.map((option) => ({
    choice_id: option.choiceId,
    option_id: option.optionId,
    at_ms: option.atMs,
    state: option.state,
    omitted: option.omitted,
    events: option.rows
      .filter((row) => row.remainingMs > 0)
      .map((row) => ({ id: row.eventId, at_ms: frame.atMs + row.remainingMs })),
  }));
  if (JSON.stringify(expected) !== JSON.stringify(forecast.alternatives)) {
    throw new Error(`${filePath}: alternatives mismatch at ${frame.atMs}`);
  }
}

async function checkForecasts(
  executable: string,
  filePath: string,
  inputPath: string,
  source: string,
  input: z.infer<typeof recordingSchema>,
) {
  await Promise.all(
    [...new Set(input.observations.map((observation) => observation.at_ms))].map(async (cutoff) => {
      let frame = timelineRuntime.create(timelineDocument.read(source));
      for (const observation of input.observations.filter((row) => row.at_ms <= cutoff)) {
        frame = timelineRuntime.step(frame, {
          kind: "advance",
          atMs: observation.at_ms,
          signals: [{ kind: observation.type, fields: observation.fields }],
        });
      }
      const { stdout } = await execute(executable, [
        "forecast",
        filePath,
        inputPath,
        "--at-ms",
        String(cutoff),
        "--horizon-ms",
        "10000",
      ]);
      const forecast = forecastSchema.parse(JSON.parse(stdout));
      checkAlternatives(frame, forecast, filePath);
      if (forecast.phase !== (frame.phaseId ?? null)) {
        throw new Error(`${filePath}: phase mismatch at ${cutoff}`);
      }
      const projected = timelineRuntime.step(frame, {
        kind: "advance",
        atMs: cutoff + 10000,
        signals: [],
      });
      const expected = new Set(
        projected.cues
          .filter((cue) => cue.eventDueMs > cutoff)
          .map((cue) => `${cue.eventId}:${cue.eventDueMs}`),
      );
      const actual = new Set(forecast.events.map((row) => `${row.id}:${row.at_ms}`));
      if (expected.size !== actual.size || [...expected].some((key) => !actual.has(key))) {
        throw new Error(
          `${filePath}: forecast mismatch at ${cutoff}\nRust: ${JSON.stringify([...actual])}\nRangbot: ${JSON.stringify([...expected])}`,
        );
      }
    }),
  );
}

async function main() {
  const args = process.argv.slice(2);
  if (args.length !== 2 || args[0] !== "--btimeline") {
    throw new Error("Usage: bun scripts/check-timeline-parity.ts --btimeline PATH_TO_EXECUTABLE");
  }
  const executable = path.resolve(z.string().parse(args[1]));
  const directory = "tests/fixtures/timeline-contract";
  const files = (await readdir(directory)).filter((file) => file.endsWith(".kdl"));
  await Promise.all(
    files.map(async (file) => {
      const filePath = `${directory}/${file}`;
      const inputPath = filePath.replace(/\.kdl$/, ".json");
      const input = recordingSchema.parse(JSON.parse(await readFile(inputPath, "utf8")));
      const source = await readFile(filePath, "utf8");
      let frame = timelineRuntime.create(timelineDocument.read(source));
      const events: { id: string; atMs: number }[] = [];
      for (const observation of input.observations) {
        frame = timelineRuntime.step(frame, {
          kind: "advance",
          atMs: observation.at_ms,
          signals: [{ kind: observation.type, fields: observation.fields }],
        });
        events.push(...frame.cues.map((cue) => ({ id: cue.eventId, atMs: cue.eventDueMs })));
      }
      frame = timelineRuntime.step(frame, { kind: "advance", atMs: input.end_ms, signals: [] });
      events.push(...frame.cues.map((cue) => ({ id: cue.eventId, atMs: cue.eventDueMs })));
      const { stdout } = await execute(executable, ["compare", filePath, inputPath, "--json"]);
      const result = rustOutputSchema.parse(JSON.parse(stdout));
      const actual = Object.values(result.recordings)
        .flat()
        .flatMap((row) =>
          row.action === "event" && row.event !== undefined
            ? [{ id: row.event.id, atMs: row.at_ms }]
            : [],
        );
      if (JSON.stringify(actual) !== JSON.stringify(events)) {
        throw new Error(
          `${file}: runtime mismatch\nRust: ${JSON.stringify(actual)}\nRangbot: ${JSON.stringify(events)}`,
        );
      }
      await checkForecasts(executable, filePath, inputPath, source, input);
      process.stdout.write(
        `${file}: ${events.length} events, phase checkpoints and forecasts agree\n`,
      );
    }),
  );
}

await main();
