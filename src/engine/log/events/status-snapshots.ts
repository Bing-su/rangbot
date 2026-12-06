import { z } from "zod";

import { hexField } from "../hex-field";
import { type RecordData, observationHeader } from "../protocol-log";
import { normalizeObservation } from "./normalize-observation";
import { wire } from "./wire";

const base = { time: wire.time },
  actorId = hexField(z.string().regex(/^[0-9a-f]{8}$/i), 8),
  text = z.string(),
  hex = z.string().regex(/^[0-9a-f]+$/i),
  word = z.string().regex(/^[0-9a-f]*$/i),
  count = z.union([z.number().int().nonnegative(), z.literal("")]),
  coordinate = z.union([z.number().finite(), z.literal("")]),
  words = z.array(word).readonly(),
  statusEffect = z.strictObject({
    ...base,
    currentShield: count,
    data0: word,
    data1: word,
    data2: word,
    heading: coordinate,
    hp: count,
    jobLevelData: hex,
    kind: z.literal("StatusEffect"),
    lineType: z.literal("38"),
    maxHp: count,
    maxMp: count,
    messageType: z.literal("StatusList"),
    mp: count,
    statusWords: words,
    target: text,
    targetId: actorId,
    x: coordinate,
    y: coordinate,
    z: coordinate,
  }),
  statusList3 = z.strictObject({
    ...base,
    id: actorId,
    kind: z.literal("StatusList3"),
    lineType: z.literal("42"),
    messageType: z.literal("StatusList3"),
    name: text,
    statusWords: words,
  }),
  statusEffectListForay3 = z.strictObject({
    ...base,
    currentHp: count,
    currentMp: count,
    currentShield: count,
    heading: coordinate,
    id: actorId,
    jobLevelData: hex,
    kind: z.literal("StatusEffectListForay3"),
    lineType: z.literal("43"),
    maxHp: count,
    maxMp: count,
    messageType: z.literal("StatusEffectListForay3"),
    name: text,
    statusWords: words,
    x: coordinate,
    y: coordinate,
    z: coordinate,
  }),
  countInput = z.union([wire.count, z.literal("")]),
  coordinateInput = z.union([wire.actDecimal, z.literal("")]),
  inputSchema = z.discriminatedUnion("kind", [
    statusEffect.extend({
      currentShield: countInput,
      heading: coordinateInput,
      hp: countInput,
      maxHp: countInput,
      maxMp: countInput,
      mp: countInput,
      x: coordinateInput,
      y: coordinateInput,
      z: coordinateInput,
    }),
    statusList3,
    statusEffectListForay3.extend({
      currentHp: countInput,
      currentMp: countInput,
      currentShield: countInput,
      heading: coordinateInput,
      maxHp: countInput,
      maxMp: countInput,
      x: coordinateInput,
      y: coordinateInput,
      z: coordinateInput,
    }),
  ]),
  observation = (record: RecordData) => {
    const { fields } = record;
    // oxlint-disable-next-line typescript/switch-exhaustiveness-check -- Other families are dispatched by log-input.
    switch (record.kind) {
      case "StatusEffect": {
        return {
          ...observationHeader(record),
          currentShield: fields.currentShield,
          data0: fields.data0,
          data1: fields.data1,
          data2: fields.data2,
          heading: fields.heading,
          hp: fields.hp,
          jobLevelData: fields.jobLevelData,
          maxHp: fields.maxHp,
          maxMp: fields.maxMp,
          mp: fields.mp,
          statusWords: record.rawFields.slice(18),
          target: fields.target,
          targetId: fields.targetId,
          x: fields.x,
          y: fields.y,
          z: fields.z,
        };
      }
      case "StatusList3": {
        return {
          ...observationHeader(record),
          id: fields.id,
          name: fields.name,
          statusWords: record.rawFields.slice(4),
        };
      }
      case "StatusEffectListForay3": {
        return {
          ...observationHeader(record),
          currentHp: fields.currentHp,
          currentMp: fields.currentMp,
          currentShield: fields.currentShield,
          heading: fields.heading,
          id: fields.id,
          jobLevelData: fields.jobLevelData,
          maxHp: fields.maxHp,
          maxMp: fields.maxMp,
          name: fields.name,
          statusWords: record.rawFields.slice(15),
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
  statusSnapshots = { normalize, statusEffect, statusEffectListForay3, statusList3 };

export { statusSnapshots };
