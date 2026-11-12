import type { EncounterRegistration } from "$src/content/registration";
import { inputAdapter } from "$src/engine/input/input-adapter";
import type { positionQuery } from "$src/engine/input/position-query";
import { session } from "$src/engine/session/session";
import type { z } from "zod";

import { combatInput } from "./combat-input";

export type Session = ReturnType<typeof inputAdapter.create>["session"];
export type Driver = {
  readonly session: Session;
  readonly current: Session;
  readonly frames: readonly Session[];
  readonly alerts: Session["alerts"];
  readonly failures: Session["contentFailures"];
  readonly changes: Session["alertChanges"];
  next: (input: Record<string, unknown>) => Session;
  log: (elapsedMs: number, line: string) => Session;
  tick: (elapsedMs: number) => Session;
  request: (index?: number) => Session["positionRequests"][number];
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
  const next = (input: Record<string, unknown>) => {
    const result = inputAdapter.step(current, {
      sourceId,
      sequence: (current.session.sequence ?? 0) + 1,
      ...(input.kind === "log" || input.kind === "overlayEvent" ? { imported: false } : {}),
      ...input,
    });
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
    get current() {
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
    next,
    log: (elapsedMs: number, line: string) =>
      next({ kind: "log", elapsedMs, line: combatInput.log(0, elapsedMs, line).line }),
    tick: (elapsedMs: number) => next({ kind: "tick", elapsedMs }),
    request(index = 0) {
      const requests = frames.flatMap((frame) => frame.positionRequests);
      const request = requests[index];
      if (request === undefined) {
        throw new Error(
          `Missing position request ${index} at ${current.session.elapsedMs}ms; issued ${requests.length}; trace ${JSON.stringify(frames.flatMap((frame) => frame.ruleTrace))}`,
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
  encounter: unknown,
  inputs: readonly Record<string, unknown>[],
  sourceId = "test",
  context: { logLanguage?: string; options?: Record<string, string> } = {},
): Driver {
  const run = encounterDriver({ encounter }, sourceId, context.logLanguage, context.options);
  for (const input of inputs) {
    run.next(input);
  }
  return run;
}
