import { z } from "zod";

const buildId = z.string().regex(/^\d{4}\.\d{2}\.\d{2}\.\d{4}\.\d{4}$/u);
const opcodeSchema = z.int().min(1).max(65_535);
const localPacket = z.strictObject({
  opcode: opcodeSchema,
  minimum_payload_bytes: z.int().positive(),
});
const localProfile = z
  .strictObject({ build: buildId, packets: z.record(z.string(), localPacket) })
  .refine(({ packets }) => {
    // A decoder cannot select two layouts for the same opcode in one region.
    const opcodes = Object.values(packets).map(({ opcode }) => opcode);
    return new Set(opcodes).size === opcodes.length;
  }, "Duplicate opcode in regional profile");

export { buildId, localPacket, localProfile, opcodeSchema };
