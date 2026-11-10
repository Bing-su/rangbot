import { wire } from "$src/engine/log/events/wire";
import type { LogEvent } from "$src/engine/log/log-event";
import { z } from "zod";

type MemoryEvent = Pick<Extract<LogEvent, { kind: "CombatantMemory" }>, "entries">;
type MemoryField = { kind: "missing" } | { kind: "duplicate" } | { kind: "value"; value: string };

// Retain duplicate evidence, e.g. two PosX entries cannot justify a position.
export function readMemoryField(event: MemoryEvent, key: string): MemoryField {
  let found: string | undefined;
  for (const [name, value] of event.entries) {
    if (name !== key) {
      continue;
    }
    if (found !== undefined) {
      return { kind: "duplicate" };
    }
    found = value;
  }
  return found === undefined ? { kind: "missing" } : { kind: "value", value: found };
}

const npcId = z
  .string()
  .regex(/^[0-9a-f]+$/i)
  .transform((value) => value.toUpperCase());

export function memoryNpcId(event: MemoryEvent): string | undefined {
  const field = readMemoryField(event, "BNpcID");
  if (field.kind !== "value") {
    return undefined;
  }
  const parsed = npcId.safeParse(field.value);
  return parsed.success ? parsed.data : undefined;
}

// A numeric field requires one valid observation; duplicates cannot establish a value.
export function memoryNumber(event: MemoryEvent, key: string): number | undefined {
  const field = readMemoryField(event, key);
  return field.kind === "value" ? wire.actDecimal.safeParse(field.value).data : undefined;
}

// Decode only a complete sample from this record; never merge partial deltas.
export function memoryPosition(event: MemoryEvent): Readonly<{ x: number; y: number }> | undefined {
  const x = memoryNumber(event, "PosX");
  const y = memoryNumber(event, "PosY");
  return x === undefined || y === undefined ? undefined : { x, y };
}
