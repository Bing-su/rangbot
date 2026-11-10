import { combatInput } from "$project/tests/helpers/combat-input";
import type { EncounterRegistration } from "$src/content/registration";
import { registry } from "$src/content/registry";
import { replay } from "$src/engine/replay";

type TestLog = { kind: "log"; sequence: number; elapsedMs: number; line: string };

const log = combatInput.log;

const cast = (sequence: number, elapsedMs: number, ability: string, actor = "40000001"): TestLog =>
  log(sequence, elapsedMs, combatInput.cast(ability, { id: actor, name: "Boss" }));

const gain = (
  sequence: number,
  elapsedMs: number,
  effect: string,
  target = "40000001",
  seconds = 10,
): TestLog =>
  log(
    sequence,
    elapsedMs,
    combatInput.gain(
      effect,
      { id: "40000001", name: "Boss" },
      { id: target, name: "Target" },
      "00",
      seconds,
    ),
  );

const action = (sequence: number, elapsedMs: number, ability: string): TestLog =>
  combatInput.log(
    sequence,
    elapsedMs,
    combatInput.action(ability, { id: "40000001", name: "Boss" }),
  );

const run = (
  id: string,
  inputs: readonly unknown[],
): ReturnType<typeof replay.run> & { registration: EncounterRegistration } => {
  const registration = registry.find((entry) => entry.id === id);
  if (registration === undefined) {
    throw new Error(`Missing hunt ${id}`);
  }
  return {
    ...replay.run(registration.encounter, [
      { kind: "zoneSnapshot", sequence: 1, elapsedMs: 0, zoneId: registration.zoneIds[0] },
      ...inputs,
    ]),
    registration,
  };
};

export { action, cast, gain, log, run };
