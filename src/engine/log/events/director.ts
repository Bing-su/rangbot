import type { protocolLog } from "$src/engine/log/protocol-log";
import { z } from "zod";

import { wire } from "./wire";

type RecordData = Extract<ReturnType<typeof protocolLog.parse>, { kind: "event" }>["event"];

const base = { time: wire.time },
  hex = z.string().regex(/^[0-9a-f]+$/i),
  word = z.string().regex(/^[0-9a-f]*$/i),
  actorControl = z.strictObject({
    ...base,
    command: hex,
    data0: word,
    data1: word,
    data2: word,
    data3: word,
    instance: hex,
    kind: z.literal("ActorControl"),
    lineType: z.literal("33"),
    messageType: z.literal("Director"),
  }),
  inputSchema = actorControl,
  observation = (record: RecordData): unknown => {
    const { fields, time } = record;
    // oxlint-disable-next-line typescript/switch-exhaustiveness-check -- Other families are dispatched by log-input.
    switch (record.kind) {
      case "ActorControl": {
        return {
          command: fields.command,
          data0: fields.data0,
          data1: fields.data1,
          data2: fields.data2,
          data3: fields.data3,
          instance: fields.instance,
          kind: record.kind,
          lineType: record.lineType,
          messageType: record.messageType,
          time,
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
  director = { actorControl, normalize };

export { director };
