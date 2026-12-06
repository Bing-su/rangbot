import { z } from "zod";

import { hexField } from "../hex-field";
import { type RecordData, observationHeader } from "../protocol-log";
import { normalizeObservation } from "./normalize-observation";
import { wire } from "./wire";

const base = { time: wire.time },
  actorId = hexField(z.string().regex(/^[0-9a-f]{8}$/i), 8),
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
    effectId: hexField(word.clone()),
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
    sourceId: hexField(word.clone(), 8),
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
  observation = (record: RecordData) => {
    const { fields } = record;
    // oxlint-disable-next-line typescript/switch-exhaustiveness-check -- Other families are dispatched by log-input.
    switch (record.kind) {
      case "NetworkDoT": {
        return {
          ...observationHeader(record),
          currentHp: fields.currentHp,
          currentMp: fields.currentMp,
          damage: fields.damage,
          damageType: fields.damageType,
          effectId: fields.effectId,
          heading: fields.heading,
          id: fields.id,
          maxHp: fields.maxHp,
          maxMp: fields.maxMp,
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
  normalize = (record: RecordData) => normalizeObservation(inputSchema, observation(record)),
  periodicEffects = { networkDoT, normalize };

export { periodicEffects };
