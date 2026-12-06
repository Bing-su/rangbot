import { z } from "zod";

import { hexDigits, hexField } from "../hex-field";
import { type RecordData, observationHeader } from "../protocol-log";
import { normalizeObservation } from "./normalize-observation";
import { wire } from "./wire";

const base = { time: wire.time },
  hex = hexField(z.string().regex(hexDigits)),
  word = hexField(z.string().regex(/^[0-9a-f]*$/i), 2),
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
  observation = (record: RecordData) => {
    const { fields } = record;
    // oxlint-disable-next-line typescript/switch-exhaustiveness-check -- Other families are dispatched by log-input.
    switch (record.kind) {
      case "ActorControl": {
        return {
          ...observationHeader(record),
          command: fields.command,
          data0: fields.data0,
          data1: fields.data1,
          data2: fields.data2,
          data3: fields.data3,
          instance: fields.instance,
        };
      }
      default: {
        return undefined;
      }
    }
  },
  normalize = (record: RecordData) => normalizeObservation(inputSchema, observation(record)),
  director = { actorControl, normalize };

export { director };
