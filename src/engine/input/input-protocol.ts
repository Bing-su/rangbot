import { positionQuery } from "$src/engine/input/position-query";
import { z } from "zod";

import { playerSnapshotFields } from "./player-snapshot";

const counter = z.number().int().nonnegative();
const zoneSnapshotId = z
  .string()
  .regex(/^[0-9a-f]{1,8}$/i)
  .refine((value) => !/^0+$/.test(value));

function orderedInput<
  SourceFields extends { sourceId?: z.ZodString },
  ImportFields extends { imported?: z.ZodBoolean },
>(source: SourceFields, imported: ImportFields, zoneId: z.ZodType<string, string>) {
  const common = z.strictObject({ elapsedMs: counter, sequence: counter, ...source });
  return z.discriminatedUnion("kind", [
    common.extend({ ...imported, kind: z.literal("log"), line: z.string() }),
    // Keep JSON source tokens intact across WebView2; parsing this as an outer object would round Int64 IDs.
    common.extend({
      ...imported,
      kind: z.literal("overlayEvent"),
      payload: z.string(),
    }),
    common.extend({ kind: z.literal("sourceLost") }),
    common.extend({ kind: z.literal("combatStateUnavailable") }),
    common.extend({ kind: z.literal("jobGaugeUnavailable") }),
    common.extend({ kind: z.literal("partyRosterUnavailable") }),
    common.extend({ kind: z.literal("tick") }),
    common.extend({ kind: z.literal("positionQueryResult"), ...positionQuery.reply }),
    common.extend({ kind: z.literal("reset") }),
    common.extend({ kind: z.literal("playerSnapshot"), ...playerSnapshotFields }),
    common.extend({ kind: z.literal("zoneSnapshot"), zoneId }),
  ]);
}

const inputProtocol = orderedInput(
  { sourceId: z.string().nonempty() },
  { imported: z.boolean() },
  zoneSnapshotId,
);
const sessionInput = orderedInput(
  {},
  {},
  zoneSnapshotId.transform((value) => value.toUpperCase()),
);

export { inputProtocol, sessionInput };
