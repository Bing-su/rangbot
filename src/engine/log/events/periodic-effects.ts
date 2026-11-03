import type { protocolLog } from "$src/engine/log/protocol-log";
import { z } from "zod";

import { wire } from "./wire";

type RecordData = Extract<ReturnType<typeof protocolLog.parse>, { kind: "event" }>["event"];

const base = { time: wire.time },
  actorId = z.string().regex(/^[0-9a-f]{8}$/i),
  text = z.string(),
  word = z.string().regex(/^[0-9a-f]*$/i),
  count = z.union([z.number().int().nonnegative(), z.literal("")]),
  coordinate = z.union([z.number().finite(), z.literal("")]),
  networkDoT = z.strictObject({
    ...base,
    currentHp: count,
    currentMp: count,
    damage: word,
    damageType: word,
    effectId: word,
    heading: coordinate,
    id: actorId,
    kind: z.literal("NetworkDoT"),
    lineType: z.literal("24"),
    maxHp: count,
    maxMp: count,
    messageType: z.literal("DoTHoT"),
    name: text,
    source: text,
    sourceCurrentHp: count,
    sourceCurrentMp: count,
    sourceHeading: coordinate,
    sourceId: word,
    sourceMaxHp: count,
    sourceMaxMp: count,
    sourceX: coordinate,
    sourceY: coordinate,
    sourceZ: coordinate,
    which: text,
    x: coordinate,
    y: coordinate,
    z: coordinate,
  }),
  countInput = z.union([wire.count, z.literal("")]),
  coordinateInput = z.union([wire.actDecimal, z.literal("")]),
  inputSchema = networkDoT.extend({
    currentHp: countInput,
    currentMp: countInput,
    heading: coordinateInput,
    maxHp: countInput,
    maxMp: countInput,
    sourceCurrentHp: countInput,
    sourceCurrentMp: countInput,
    sourceHeading: coordinateInput,
    sourceMaxHp: countInput,
    sourceMaxMp: countInput,
    sourceX: coordinateInput,
    sourceY: coordinateInput,
    sourceZ: coordinateInput,
    x: coordinateInput,
    y: coordinateInput,
    z: coordinateInput,
  }),
  observation = (record: RecordData): unknown => {
    const { fields, time } = record;
    // oxlint-disable-next-line typescript/switch-exhaustiveness-check -- Other families are dispatched by log-input.
    switch (record.kind) {
      case "NetworkDoT": {
        return {
          currentHp: fields.currentHp,
          currentMp: fields.currentMp,
          damage: fields.damage,
          damageType: fields.damageType,
          effectId: fields.effectId,
          heading: fields.heading,
          id: fields.id,
          kind: record.kind,
          lineType: record.lineType,
          maxHp: fields.maxHp,
          maxMp: fields.maxMp,
          messageType: record.messageType,
          name: fields.name,
          source: fields.source,
          sourceCurrentHp: fields.sourceCurrentHp,
          sourceCurrentMp: fields.sourceCurrentMp,
          sourceHeading: fields.sourceHeading,
          sourceId: fields.sourceId,
          sourceMaxHp: fields.sourceMaxHp,
          sourceMaxMp: fields.sourceMaxMp,
          sourceX: fields.sourceX,
          sourceY: fields.sourceY,
          sourceZ: fields.sourceZ,
          time,
          which: fields.which,
          x: fields.x,
          y: fields.y,
          z: fields.z,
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
  periodicEffects = { networkDoT, normalize };

export { periodicEffects };
