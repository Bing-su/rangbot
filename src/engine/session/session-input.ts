import { logInput } from "$src/engine/log/log-input";
import { overlayInput } from "$src/engine/overlay/overlay-input";
import type { z } from "zod";

import { sessionSchemas as schemas } from "./session-schema";

type Input = z.output<typeof schemas.inputSchema>;
type PreparedInput =
  | Exclude<Input, { kind: "log" | "overlayEvent" }>
  | (Extract<Input, { kind: "overlayEvent" }> & { message: ReturnType<typeof overlayInput.read> })
  | (Extract<Input, { kind: "log" }> &
      ReturnType<typeof logInput.read> & { messages: ReturnType<typeof overlayInput.fromLog> });

const prepareOverlay = (input: Extract<Input, { kind: "overlayEvent" }>): PreparedInput => {
    const message = overlayInput.read(input.payload);
    if (message?.event.type === "LogLine") {
      // Wrapped logs share the same observation, reset and timeline path; source clock/sequence still come from the outer input.
      return {
        ...logInput.read(message.event.rawLine),
        elapsedMs: input.elapsedMs,
        kind: "log",
        line: message.event.rawLine,
        messages: Object.freeze([message]),
        sequence: input.sequence,
      };
    }
    return { ...input, message };
  },
  prepare = (raw: unknown): PreparedInput => {
    const input = schemas.inputSchema.parse(raw);
    if (input.kind === "log") {
      const result = logInput.read(input.line);
      return { ...input, ...result, messages: overlayInput.fromLog(result) };
    }
    if (input.kind === "overlayEvent") {
      return prepareOverlay(input);
    }
    return input;
  };

export { prepare };
