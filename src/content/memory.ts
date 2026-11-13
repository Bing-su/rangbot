import { type MemoryEvent, memoryNumber } from "$src/engine/log/memory-fields";

export { memoryNpcId, memoryNumber, readMemoryField } from "$src/engine/log/memory-fields";

// Decode only a complete sample from this record; never merge partial deltas.
export function memoryPosition(event: MemoryEvent): Readonly<{ x: number; y: number }> | undefined {
  const x = memoryNumber(event, "PosX");
  const y = memoryNumber(event, "PosY");
  return x === undefined || y === undefined ? undefined : { x, y };
}
