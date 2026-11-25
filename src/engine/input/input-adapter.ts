import { session } from "$src/engine/session/session";
import { prepare } from "$src/engine/session/session-input";
import type { SessionContextInput, sessionSchemas } from "$src/engine/session/session-schema";
import { z } from "zod";

import { inputProtocol } from "./input-protocol";

type State = { session: ReturnType<typeof session.create>; sourceId: string };
type Outcome = "processed" | "skippedImport" | "discontinuity";
type Result<Kind extends Outcome = Outcome> = {
  outcome: Kind;
  state: State;
  input: ReturnType<typeof prepare>;
};

const sequenceStep = 1,
  source = z.string().nonempty(),
  // oxlint-disable-next-line anti-slop/no-unknown-parameters -- Validate the authored encounter through session creation before processing a source.
  create = (encounter: unknown, sourceId: string, context?: SessionContextInput): State => ({
    session: session.create(encounter, context),
    sourceId: source.parse(sourceId),
  }),
  advance = <Kind extends Outcome>(
    state: State,
    outcome: Kind,
    input: z.input<typeof sessionSchemas.inputSchema>,
  ): Result<Kind> => {
    const prepared = prepare(input);
    return {
      outcome,
      input: prepared,
      state: { session: session.stepPrepared(state.session, prepared), sourceId: state.sourceId },
    };
  },
  sessionInput = (
    event: z.output<typeof inputProtocol>,
  ): z.input<typeof sessionSchemas.inputSchema> => {
    const { elapsedMs, kind, sequence } = event;
    switch (kind) {
      case "log":
        return { elapsedMs, kind, line: event.line, sequence };
      case "overlayEvent":
        return { elapsedMs, kind, payload: event.payload, sequence };
      case "zoneSnapshot":
        return { elapsedMs, kind, sequence, zoneId: event.zoneId };
      case "playerSnapshot":
        return {
          elapsedMs,
          kind,
          sequence,
          playerId: event.playerId,
          playerName: event.playerName,
          job: event.job,
        };
      case "positionQueryResult":
        return { elapsedMs, kind, sequence, requestId: event.requestId, result: event.result };
      case "sourceLost":
      case "reset":
      case "tick":
      case "combatStateUnavailable":
      case "jobGaugeUnavailable":
      case "partyRosterUnavailable":
        return { elapsedMs, kind, sequence };
      default:
        throw new Error("Unsupported session input");
    }
  },
  process = (
    state: State,
    event: z.output<typeof inputProtocol>,
  ): Result<"processed" | "skippedImport"> => {
    if ((event.kind === "log" || event.kind === "overlayEvent") && event.imported) {
      return advance(state, "skippedImport", {
        elapsedMs: event.elapsedMs,
        kind: "tick",
        sequence: event.sequence,
      });
    }
    return advance(state, "processed", sessionInput(event));
  },
  // oxlint-disable-next-line anti-slop/no-unknown-parameters -- Decode the ordered producer envelope before advancing the source sequence.
  step = (state: State, input: unknown): Result => {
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

export { inputAdapter };
