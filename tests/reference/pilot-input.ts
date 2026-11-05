import type { Event, Rule } from "$project/tests/reference/mechanic-contract";
import { pilotLogEvent } from "$project/tests/reference/pilot-log-event";
import { inputAdapter } from "$src/engine/input/input-adapter";

import { mechanicPilot } from "./mechanic-pilot";
import type { Frame } from "./mechanic-pilot";

type Module<Data> = Readonly<{
  initial: Data;
  resetOnPullEnd?: boolean;
  rules: readonly Rule<Data>[];
}>;
type State<Data> = Readonly<{
  input: ReturnType<typeof inputAdapter.create>;
  module: Module<Data>;
  pilot: Frame<Data>;
}>;

const create = <Data>(encounter: unknown, sourceId: string, module: Module<Data>): State<Data> => ({
    input: inputAdapter.create(encounter, sourceId),
    module,
    pilot: mechanicPilot.create(module.initial, sourceId),
  }),
  eventFrom = (session: State<unknown>["input"]["session"], skippedImport: boolean): Event => {
    const { inputKind, logEvent, playerInvalidated, zoneChanged } = session;
    // Reset on accepted territory or player changes. A duplicate zone notice carries no such boundary.
    if (zoneChanged || playerInvalidated) {
      return { kind: "reset" };
    }
    if (logEvent !== undefined) {
      return pilotLogEvent(logEvent) ?? { kind: "unmapped" };
    }
    // Imports advance the clock without closing equal-time pilot timers.
    if (
      !skippedImport &&
      (inputKind === "reset" || inputKind === "sourceLost" || inputKind === "tick")
    ) {
      return { kind: inputKind };
    }
    return { kind: "unmapped" };
  },
  timelineCues = (session: State<unknown>["input"]["session"]) => {
    const frame = session.structured?.frame;
    if (frame === undefined) {
      return [];
    }
    const active = new Set(frame.scopes.map((scope) => scope.id)),
      closed = new Map(frame.cancelledScopes.map(({ atMs, id }) => [id, atMs]));
    // Earlier base cues remain observable when their scope closes later in the same sparse frame.
    return frame.cues
      .filter(
        (cue) =>
          cue.bindingId === undefined &&
          (active.has(cue.scopeId) || cue.atMs < (closed.get(cue.scopeId) ?? 0)),
      )
      .map(({ atMs, eventId, occurrenceId, scopeId }) => ({
        atMs,
        eventId,
        kind: "timelineCue" as const,
        occurrenceId,
        scopeId,
      }));
  },
  prepare = ({ outcome, state: input }: ReturnType<typeof inputAdapter.step>) => {
    const { elapsedMs, sequence, structured } = input.session;
    if (sequence === undefined) {
      throw new Error("Accepted input must have a sequence");
    }
    return {
      input: {
        atMs: elapsedMs,
        event: eventFrom(input.session, outcome === "skippedImport"),
        sequence,
        sourceId: input.sourceId,
      },
      observations: {
        closedScopes: input.session.structured?.frame.cancelledScopes ?? [],
        cues: timelineCues(input.session),
        observations: input.session.world,
      },
      // Starting a fresh timeline clears old scopes too, but its opening cue must still execute.
      pullEnded: structured?.frame.cleared === true && !structured.frame.running,
    };
  },
  stepAccepted = <Data>(
    frame: Frame<Data>,
    module: Module<Data>,
    accepted: ReturnType<typeof prepare>,
  ) => {
    // The adapter has already converted any sequence gap to source loss.
    let previous = frame,
      { event } = accepted.input;
    if (frame.sequence === 0 || event.kind === "sourceLost") {
      previous = { ...frame, sequence: accepted.input.sequence - 1 };
    }
    // Encounter modules may reset on a wipe without clearing unrelated oopsy state.
    if (accepted.pullEnded && module.resetOnPullEnd === true && event.kind !== "sourceLost") {
      event = { kind: "reset" };
    }
    return mechanicPilot.step(
      previous,
      module.rules,
      module.initial,
      { ...accepted.input, event },
      accepted.observations,
    );
  },
  step = <Data>(state: State<Data>, raw: unknown): State<Data> => {
    const result = inputAdapter.step(state.input, raw);
    return {
      input: result.state,
      module: state.module,
      pilot: stepAccepted(state.pilot, state.module, prepare(result)),
    };
  },
  pilotInput = { create, prepare, step, stepAccepted };

export { pilotInput };
