import examples from "$project/tests/fixtures/protocol-log-examples.json";
import type { EncounterRegistration } from "$src/content/registration";
import { registry } from "$src/content/registry";
import { replay } from "$src/engine/replay";

type TestLog = { kind: "log"; sequence: number; elapsedMs: number; line: string };

const log = (sequence: number, elapsedMs: number, body: string): TestLog => ({
  kind: "log",
  sequence,
  elapsedMs,
  line: `[12:00:00.000] ${body}`,
});

const cast = (sequence: number, elapsedMs: number, ability: string, actor = "40000001"): TestLog =>
  log(
    sequence,
    elapsedMs,
    `StartsCasting 14:${actor}:Boss:${ability}:Action:E0000000::1.50:0:0:0:0`,
  );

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
    `StatusAdd 1A:${effect}:Effect:${seconds}.00:40000001:Boss:${target}:Target:00:50000:50000`,
  );

const action = (sequence: number, elapsedMs: number, ability: string): TestLog => {
  const example = examples.find(
    (entry) => entry.name === "Ability" && entry.line.startsWith("21|"),
  );
  if (example === undefined) {
    throw new Error("Missing action fixture");
  }
  return {
    kind: "log",
    sequence,
    elapsedMs,
    line: example.line.replace("|F67|", `|${ability}|`).replace("|40024FD1|", "|40000001|"),
  };
};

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
