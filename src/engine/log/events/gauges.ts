import { z } from "zod";

import { hexField } from "../hex-field";
import { type RecordData, observationHeader } from "../protocol-log";
import { normalizeObservation } from "./normalize-observation";
import { wire } from "./wire";

const base = { time: wire.time },
  actorId = hexField(z.string().regex(/^[0-9a-f]{8}$/i), 8),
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
  observation = (record: RecordData) => {
    const { fields } = record;
    // oxlint-disable-next-line typescript/switch-exhaustiveness-check -- Other families are dispatched by log-input.
    switch (record.kind) {
      case "NetworkGauge": {
        return {
          ...observationHeader(record),
          data0: fields.data0,
          data1: fields.data1,
          data2: fields.data2,
          data3: fields.data3,
          id: fields.id,
        };
      }
      case "LimitBreak": {
        return {
          ...observationHeader(record),
          bars: fields.bars,
          valueHex: fields.valueHex,
        };
      }
      default: {
        return undefined;
      }
    }
  },
  normalize = (record: RecordData) => normalizeObservation(inputSchema, observation(record)),
  gauges = { limitBreak, networkGauge, normalize };

export { gauges };
