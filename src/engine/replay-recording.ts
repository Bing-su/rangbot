import { z } from "zod";

import { inputProtocol } from "./input/input-protocol";
import { sessionSchemas } from "./session/session-schema";

// A recording begins at session creation; snapshots alone cannot restore earlier mechanic history.
export const replayRecordingSchema = z.strictObject({
  formatVersion: z.literal(1),
  revision: z.string().nonempty(),
  encounterIds: z.array(z.string().nonempty()).readonly(),
  sourceId: z.string().nonempty(),
  context: sessionSchemas.contextSchema,
  contentLanguage: z.string().nonempty(),
  inputs: z.array(inputProtocol).readonly(),
});

type RecordingStatus = "recording" | "stopped" | "limit" | "invalidInput";
interface ReplayRecorder {
  // oxlint-disable-next-line anti-slop/no-unknown-parameters -- Invalid raw observations stop the recording before leaving a sequence hole.
  append: (input: unknown) => RecordingStatus;
  stop: () => void;
  snapshot: () => z.output<typeof replayRecordingSchema>;
  readonly status: RecordingStatus;
  readonly bytes: number;
}
const metadataSchema = replayRecordingSchema.omit({ inputs: true });
const encoder = new TextEncoder();

function withoutImportedPayload(input: z.output<typeof inputProtocol>) {
  if (input.kind === "log" && input.imported) {
    return { ...input, line: "" };
  }
  if (input.kind === "overlayEvent" && input.imported) {
    return { ...input, payload: "" };
  }
  return input;
}

export function createReplayRecorder(
  metadata: z.input<typeof metadataSchema>,
  maximumBytes = 8 * 1024 * 1024,
): ReplayRecorder {
  const header = metadataSchema.parse(metadata);
  const limit = z.number().int().positive().parse(maximumBytes);
  const inputs: z.output<typeof inputProtocol>[] = [];
  let bytes = encoder.encode(JSON.stringify({ ...header, inputs })).byteLength;
  if (bytes > limit) {
    throw new RangeError("Replay metadata exceeds the recording limit");
  }
  let status: RecordingStatus = "recording";
  // oxlint-disable-next-line anti-slop/no-unknown-parameters -- The recorder is a validation boundary for the captured input stream.
  const append = (input: unknown): RecordingStatus => {
    if (status !== "recording") {
      return status;
    }
    const parsed = inputProtocol.safeParse(input);
    const previous = inputs[inputs.length - 1];
    if (
      !parsed.success ||
      parsed.data.sourceId !== header.sourceId ||
      (previous !== undefined &&
        (parsed.data.sequence <= previous.sequence || parsed.data.elapsedMs < previous.elapsedMs))
    ) {
      status = "invalidInput";
      return status;
    }
    // Imported payloads never reach the engine parser; keep their ordering and skipped-input outcome.
    const recorded = withoutImportedPayload(parsed.data);
    const size =
      encoder.encode(JSON.stringify(recorded)).byteLength + (inputs.length === 0 ? 0 : 1);
    if (bytes + size > limit) {
      status = "limit";
      return status;
    }
    inputs.push(recorded);
    bytes += size;
    return status;
  };
  return {
    append,
    stop: () => {
      if (status === "recording") {
        status = "stopped";
      }
    },
    // Parse only on export to give the caller an independent snapshot without per-input history copies.
    snapshot: () => replayRecordingSchema.parse({ ...header, inputs }),
    get status() {
      return status;
    },
    get bytes() {
      return bytes;
    },
  };
}
