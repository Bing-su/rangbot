import examples from "$project/tests/fixtures/protocol-log-examples.json";

type Actor = { id: string; name: string };

const log = (sequence: number, elapsedMs: number, body: string) => ({
    kind: "log" as const,
    sequence,
    elapsedMs,
    line: /^\d+\|/.test(body) ? body : `[12:00:00.000] ${body}`,
  }),
  cast = (abilityId: string, source: Actor, target: Actor = { id: "E0000000", name: "" }) =>
    `StartsCasting 14:${source.id}:${source.name}:${abilityId}:Action:${target.id}:${target.name}:1.50:0:0:0:0`,
  gain = (effectId: string, source: Actor, target: Actor, count = "00", seconds = 10) =>
    `StatusAdd 1A:${effectId}:Effect:${seconds.toFixed(2)}:${source.id}:${source.name}:${target.id}:${target.name}:${count}:50000:50000`,
  action = (abilityId: string, source: Actor) => {
    const example = examples.find(({ name, line }) => name === "Ability" && line.startsWith("21|"));
    if (example === undefined) {
      throw new Error("Missing Ability protocol fixture");
    }
    // Preserve the complete protocol shape; only the observed ability and source vary.
    const fields = example.line.split("|");
    fields[2] = source.id;
    fields[3] = source.name;
    fields[4] = abilityId;
    return fields.join("|");
  },
  tick = (sequence: number, elapsedMs: number) => ({ kind: "tick" as const, sequence, elapsedMs }),
  zone = (sequence: number, elapsedMs: number, zoneId: string) => ({
    kind: "zoneSnapshot" as const,
    sequence,
    elapsedMs,
    zoneId,
  }),
  combatInput = { action, cast, gain, log, tick, zone };

export { combatInput };
