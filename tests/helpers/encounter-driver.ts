import type { InputFixture } from "$project/tests/helpers/input-fixture";
import type { EncounterRegistration } from "$src/content/registration";
import { inputAdapter } from "$src/engine/input/input-adapter";
import type { positionQuery } from "$src/engine/input/position-query";
import { executionRecord } from "$src/engine/session/execution-record";
import { session } from "$src/engine/session/session";
import type { z } from "zod";

import { combatInput } from "./combat-input";

export type Session = ReturnType<typeof inputAdapter.create>["session"];
export type Driver = {
  readonly session: Session;
  readonly frames: readonly Session[];
  readonly alerts: Session["alerts"];
  readonly failures: Session["contentFailures"];
  readonly changes: Session["alertChanges"];
  readonly records: ReturnType<typeof executionRecord>[];
  next: (input: Record<string, InputFixture>) => Session;
  log: (elapsedMs: number, line: string) => Session;
  tick: (elapsedMs: number) => Session;
  request: (frame?: Session) => Session["positionRequests"][number];
  reply: (
    elapsedMs: number,
    request: Session["positionRequests"][number],
    result: z.input<typeof positionQuery.reply.result>,
  ) => Session;
  upcoming: () => ReturnType<typeof session.upcoming>;
};

export function encounterDriver(
  registration: Pick<EncounterRegistration, "encounter">,
  sourceId: string,
  logLanguage = "en",
  options: Record<string, string> = {},
): Driver {
  let current = inputAdapter.create(registration.encounter, sourceId, { logLanguage, options });
  const frames: Session[] = [];
  const next = (input: Record<string, InputFixture>) => {
    const envelope = {
      sourceId,
      sequence: (current.session.sequence ?? 0) + 1,
    };
    const event =
      input.kind === "log" || input.kind === "overlayEvent"
        ? { ...envelope, imported: false, ...input }
        : { ...envelope, ...input };
    const result = inputAdapter.step(current, event);
    if (result.outcome === "discontinuity") {
      throw new Error(
        `Unexpected input sequence gap: ${current.session.sequence} -> ${result.input.sequence}; use sourceLost to test connection loss`,
      );
    }
    current = result.state;
    frames.push(current.session);
    return current.session;
  };
  return {
    get session() {
      return current.session;
    },
    get frames() {
      return frames;
    },
    get alerts() {
      return frames.flatMap((frame) => frame.alerts);
    },
    get failures() {
      return frames.flatMap((frame) => frame.contentFailures);
    },
    get changes() {
      return frames.flatMap((frame) => frame.alertChanges);
    },
    get records() {
      return frames.map(executionRecord);
    },
    next,
    log: (elapsedMs: number, line: string) =>
      next({ kind: "log", elapsedMs, line: combatInput.log(0, elapsedMs, line).line }),
    tick: (elapsedMs: number) => next({ kind: "tick", elapsedMs }),
    request(frame) {
      const requests = frame?.positionRequests ?? frames.flatMap((item) => item.positionRequests);
      const request = requests[0];
      if (request === undefined || requests.length !== 1) {
        throw new Error(
          `Expected one position request at ${current.session.elapsedMs}ms; issued ${requests.length}; pass its originating frame when multiple requests exist; execution ${JSON.stringify(frames.map(executionRecord))}`,
        );
      }
      return request;
    },
    reply: (elapsedMs, request, result) =>
      next({ kind: "positionQueryResult", elapsedMs, requestId: request.requestId, result }),
    upcoming: () => session.upcoming(current.session),
  };
}

export function runEncounter(
  // oxlint-disable-next-line anti-slop/no-unknown-parameters -- Test raw authored definitions through the same creation path as live input.
  encounter: unknown,
  inputs: readonly Record<string, InputFixture>[],
  sourceId = "test",
  context: { logLanguage?: string; options?: Record<string, string> } = {},
): Driver {
  const run = encounterDriver({ encounter }, sourceId, context.logLanguage, context.options);
  for (const input of inputs) {
    run.next(input);
  }
  return run;
}
