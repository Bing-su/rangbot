import { z } from "zod";

import { inputAdapter } from "./input/input-adapter";
import { inputProtocol } from "./input/input-protocol";
import { session } from "./session/session";

const maximumEncounters = 64,
  definitions = z
    .array(z.strictObject({ encounter: z.unknown(), id: z.string().nonempty() }))
    // An empty registry still tracks host and territory state.
    .max(maximumEncounters),
  emptyEncounter = { entries: [], zoneId: "0" },
  create = (input: unknown, sourceId: unknown, context?: unknown) => {
    const entries = definitions.parse(input).map(({ encounter, id }) => {
        const validated = session.create(encounter, context),
          definition = { ...validated.encounter };
        if (definition.timeline === undefined) {
          definition.entries = validated.timeline.entries;
        }
        return {
          encounter: definition,
          id,
          zoneId: validated.encounter.zoneId,
        };
      }),
      ids = new Set(entries.map((entry) => entry.id)),
      zones = new Set(entries.map((entry) => entry.zoneId));
    if (ids.size !== entries.length || zones.size !== entries.length || zones.has("0")) {
      throw new Error("Encounter IDs and territory IDs must be unique and nonzero");
    }
    return {
      ...inputAdapter.create(emptyEncounter, sourceId, context),
      entries,
      selectedId: undefined as string | undefined,
    };
  },
  step = (state: ReturnType<typeof create>, input: unknown) => {
    const event = inputProtocol.parse(input),
      result = inputAdapter.step(state, event),
      current = { ...state, ...result.state },
      { zoneId } = current.session,
      selected = state.entries.find((entry) => entry.zoneId === zoneId);
    if (zoneId === undefined) {
      if (state.selectedId !== undefined) {
        const replacement = inputAdapter.create(
            emptyEncounter,
            state.sourceId,
            current.session.context,
          ),
          lost = inputAdapter.step(replacement, {
            elapsedMs: event.elapsedMs,
            kind: "sourceLost",
            sequence: event.sequence,
            sourceId: event.sourceId,
          });
        return { ...result, state: { ...current, ...lost.state, selectedId: undefined } };
      }
      return { ...result, state: { ...current, selectedId: undefined } };
    }
    if (selected?.id === state.selectedId) {
      return { ...result, state: current };
    }
    // The input that selected the zone also establishes the new session checkpoint.
    const replacement = inputAdapter.create(
        selected?.encounter ?? emptyEncounter,
        state.sourceId,
        current.session.context,
      ),
      hydrated = inputAdapter.step(replacement, event);
    return {
      outcome: result.outcome,
      state: { ...current, ...hydrated.state, selectedId: selected?.id },
    };
  },
  router = { create, step };

export { router };
