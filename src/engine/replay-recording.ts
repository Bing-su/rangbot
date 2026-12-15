import { z } from "zod";

import { inputProtocol } from "./input/input-protocol";
import { sessionSchemas } from "./session/session-schema";

// A recording begins at session creation; snapshots alone cannot restore earlier mechanic history.
const metadataSchema = z.strictObject({
  formatVersion: z.literal(1),
  revision: z.string().nonempty(),
  encounterIds: z.array(z.string().nonempty()).readonly(),
  sourceId: z.string().nonempty(),
  context: sessionSchemas.contextSchema,
  contentLanguage: z.string().nonempty(),
});
const languageChange = sessionSchemas.contextSchema.pick({ logLanguage: true }).extend({
  inputIndex: z.number().int().nonnegative(),
});
export const replayRecordingSchema = metadataSchema
  .extend({
    inputs: z.array(inputProtocol).readonly(),
    logLanguageChanges: z.array(languageChange).readonly().optional(),
  })
  .refine(({ inputs, logLanguageChanges }) => {
    let previous = -1;
    for (const change of logLanguageChanges ?? []) {
      if (change.inputIndex <= previous || change.inputIndex >= inputs.length) {
        return false;
      }
      previous = change.inputIndex;
    }
    return true;
  }, "Language changes must reference distinct inputs in order");

type RecordingStatus = "recording" | "stopped" | "limit" | "invalidInput";
interface ReplayRecorder {
  // oxlint-disable-next-line anti-slop/no-unknown-parameters -- Invalid raw observations stop the recording before leaving a sequence hole.
  append: (input: unknown, logLanguage?: string) => RecordingStatus;
  stop: () => void;
  snapshot: () => z.output<typeof replayRecordingSchema>;
  readonly status: RecordingStatus;
  readonly bytes: number;
}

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

function languageChangeBytes(change: z.output<typeof languageChange>, first: boolean) {
  const extra = first
    ? `,"logLanguageChanges":[${JSON.stringify(change)}]`
    : `,${JSON.stringify(change)}`;
  return encoder.encode(extra).byteLength;
}

export function createReplayRecorder(
  metadata: z.input<typeof metadataSchema>,
  maximumBytes = 8 * 1024 * 1024,
): ReplayRecorder {
  const header = metadataSchema.parse(metadata);
  const limit = z.number().int().positive().parse(maximumBytes);
  const inputs: z.output<typeof inputProtocol>[] = [];
  const changes: z.output<typeof languageChange>[] = [];
  let lastLanguage = header.context.logLanguage;
  let bytes = encoder.encode(JSON.stringify({ ...header, inputs })).byteLength;
  if (bytes > limit) {
    throw new RangeError("Replay metadata exceeds the recording limit");
  }
  let status: RecordingStatus = "recording";
  const commit = (input: z.output<typeof inputProtocol>, logLanguage: string): RecordingStatus => {
    // Imported payloads never reach the engine parser; keep their ordering and skipped-input outcome.
    const recorded = withoutImportedPayload(input);
    let size = encoder.encode(JSON.stringify(recorded)).byteLength + (inputs.length === 0 ? 0 : 1);
    // Commit a language observation with its first affected input, including at the byte limit.
    const change =
      logLanguage === lastLanguage
        ? undefined
        : languageChange.safeParse({ inputIndex: inputs.length, logLanguage });
    if (change && !change.success) {
      status = "invalidInput";
      return status;
    }
    if (change) {
      size += languageChangeBytes(change.data, changes.length === 0);
    }
    if (bytes + size > limit) {
      status = "limit";
      return status;
    }
    if (change) {
      changes.push(change.data);
      lastLanguage = logLanguage;
    }
    inputs.push(recorded);
    bytes += size;
    return status;
  };
  // oxlint-disable-next-line anti-slop/no-unknown-parameters -- The recorder is a validation boundary for the captured input stream.
  const append = (input: unknown, logLanguage = lastLanguage): RecordingStatus => {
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
    return commit(parsed.data, logLanguage);
  };
  return {
    append,
    stop: () => {
      if (status === "recording") {
        status = "stopped";
      }
    },
    // Parse only on export to give the caller an independent snapshot without per-input history copies.
    snapshot: () => {
      const recording: z.input<typeof replayRecordingSchema> = { ...header, inputs };
      if (changes.length > 0) {
        recording.logLanguageChanges = changes;
      }
      return replayRecordingSchema.parse(recording);
    },
    get status() {
      return status;
    },
    get bytes() {
      return bytes;
    },
  };
}
