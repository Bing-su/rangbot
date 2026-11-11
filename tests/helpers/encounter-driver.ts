import type { EncounterRegistration } from "$src/content/registration";
import { inputAdapter } from "$src/engine/input/input-adapter";

import { combatInput } from "./combat-input";

export type Session = ReturnType<typeof inputAdapter.create>["session"];
export type Driver = {
  readonly session: Session;
  next: (input: Record<string, unknown>) => Session;
  log: (elapsedMs: number, line: string) => Session;
  tick: (elapsedMs: number) => Session;
};

export function encounterDriver(
  registration: EncounterRegistration,
  sourceId: string,
  logLanguage = "en",
  options: Record<string, string> = {},
): Driver {
  let current = inputAdapter.create(registration.encounter, sourceId, { logLanguage, options });
  let sequence = 0;
  const next = (input: Record<string, unknown>) => {
    current = inputAdapter.step(current, {
      ...input,
      sourceId,
      sequence: (sequence += 1),
    }).state;
    return current.session;
  };
  return {
    get session() {
      return current.session;
    },
    next,
    log: (elapsedMs: number, line: string) =>
      next({ ...combatInput.log(0, elapsedMs, line), imported: false }),
    tick: (elapsedMs: number) => next(combatInput.tick(0, elapsedMs)),
  };
}
