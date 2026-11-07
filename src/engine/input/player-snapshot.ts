import { z } from "zod";

// Repository observations do not invent the unrelated fields of a PlayerStats log record.
const playerSnapshotFields = {
  playerId: z
    .string()
    .regex(/^[0-9a-f]{8}$/i)
    .refine((id) => !/^(00000000|e0000000)$/i.test(id)),
  playerName: z.string().optional(),
  job: z.number().int().min(0).max(255),
};

export { playerSnapshotFields };
