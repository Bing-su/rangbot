import { z } from "zod";

import inputProtocol from "./input-protocol";
import session from "./session";

const sequenceStep = 1,
  source = z.string().nonempty(),
  create = (encounter: unknown, sourceId: unknown, context?: unknown) => ({
    session: session.create(encounter, context),
    sourceId: source.parse(sourceId),
  }),
  advance = <Outcome extends "processed" | "skippedImport" | "discontinuity">(
    state: ReturnType<typeof create>,
    outcome: Outcome,
    input: unknown,
  ) => ({ outcome, state: { ...state, session: session.step(state.session, input) } }),
  process = (state: ReturnType<typeof create>, event: z.output<typeof inputProtocol>) => {
    if (event.kind === "log" && event.imported) {
      return advance(state, "skippedImport", {
        elapsedMs: event.elapsedMs,
        kind: "tick",
        sequence: event.sequence,
      });
    }
    if (event.kind === "log") {
      return advance(state, "processed", {
        elapsedMs: event.elapsedMs,
        kind: "log",
        line: event.line,
        sequence: event.sequence,
      });
    }
    if (event.kind === "zoneSnapshot") {
      return advance(state, "processed", {
        elapsedMs: event.elapsedMs,
        kind: event.kind,
        sequence: event.sequence,
        zoneId: event.zoneId,
      });
    }
    if (event.kind === "proximity") {
      return advance(state, "processed", {
        distance: event.distance,
        elapsedMs: event.elapsedMs,
        kind: event.kind,
        sequence: event.sequence,
        watchId: event.watchId,
      });
    }
    return advance(state, "processed", {
      elapsedMs: event.elapsedMs,
      kind: event.kind,
      sequence: event.sequence,
    });
  },
  step = (state: ReturnType<typeof create>, input: unknown) => {
    const event = inputProtocol.parse(input),
      previous = state.session.sequence;
    if (event.sourceId !== state.sourceId) {
      throw new Error("Unexpected input source");
    }
    if (previous !== undefined && event.sequence <= previous) {
      throw new RangeError("Input sequence is out of order");
    }
    if (previous !== undefined && event.sequence - previous !== sequenceStep) {
      return advance(state, "discontinuity", {
        elapsedMs: event.elapsedMs,
        kind: "sourceLost",
        sequence: event.sequence,
      });
    }
    return process(state, event);
  },
  inputAdapter = { create, step };

export default inputAdapter;
