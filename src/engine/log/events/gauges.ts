import type { protocolLog } from "$src/engine/log/protocol-log";
import { z } from "zod";

import { wire } from "./wire";

type RecordData = Extract<ReturnType<typeof protocolLog.parse>, { kind: "event" }>["event"];

const base = { time: wire.time },
  actorId = z.string().regex(/^[0-9a-f]{8}$/i),
  hex = z.string().regex(/^[0-9a-f]+$/i),
  count = z.union([z.number().int().nonnegative(), z.literal("")]),
  networkGauge = z.strictObject({
    ...base,
    data0: hex,
    data1: hex,
    data2: hex,
    data3: hex,
    id: actorId,
    kind: z.literal("NetworkGauge"),
    lineType: z.literal("31"),
    messageType: z.literal("Gauge"),
  }),
  limitBreak = z.strictObject({
    ...base,
    bars: count,
    kind: z.literal("LimitBreak"),
    lineType: z.literal("36"),
    messageType: z.literal("LimitBreak"),
    valueHex: hex,
  }),
  countInput = z.union([wire.count, z.literal("")]),
  inputSchema = z.discriminatedUnion("kind", [
    networkGauge,
    limitBreak.extend({ bars: countInput }),
  ]),
  observation = (record: RecordData): unknown => {
    const { fields, time } = record;
    // oxlint-disable-next-line typescript/switch-exhaustiveness-check -- Other families are dispatched by log-input.
    switch (record.kind) {
      case "NetworkGauge": {
        return {
          data0: fields.data0,
          data1: fields.data1,
          data2: fields.data2,
          data3: fields.data3,
          id: fields.id,
          kind: record.kind,
          lineType: record.lineType,
          messageType: record.messageType,
          time,
        };
      }
      case "LimitBreak": {
        return {
          bars: fields.bars,
          kind: record.kind,
          lineType: record.lineType,
          messageType: record.messageType,
          time,
          valueHex: fields.valueHex,
        };
      }
      default: {
        return undefined;
      }
    }
  },
  normalize = (record: RecordData) => {
    const candidate = observation(record);
    if (candidate === undefined) {
      return undefined;
    }
    const result = inputSchema.safeParse(candidate);
    if (!result.success) {
      return { kind: "invalid" } as const;
    }
    return { event: Object.freeze(result.data), kind: "event" } as const;
  },
  gauges = { limitBreak, networkGauge, normalize };

export { gauges };
