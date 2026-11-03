import type { protocolLog } from "$src/engine/log/protocol-log";
import { z } from "zod";

import { wire } from "./wire";

type RecordData = Extract<ReturnType<typeof protocolLog.parse>, { kind: "event" }>["event"];

const base = { time: wire.time },
  hex32 = z.string().regex(/^[0-9a-f]{8}$/i),
  optionalHex = z.string().regex(/^[0-9a-f]*$/i),
  optionalCoordinate = z.union([z.number().finite(), z.literal("")]),
  memoryEntry = z.tuple([z.string().min(1), z.string()]).readonly(),
  optionalCount = z.union([z.number().int().nonnegative(), z.literal("")]),
  // Actor snapshots can omit resources or position. An empty slot stays distinct from zero.
  combatantFields = {
    ...base,
    currentHp: optionalCount,
    currentMp: optionalCount,
    heading: optionalCoordinate,
    hp: optionalCount,
    id: hex32,
    job: optionalHex,
    level: optionalHex,
    mp: optionalCount,
    name: z.string(),
    npcBaseId: optionalHex,
    npcNameId: optionalHex,
    world: z.string(),
    x: optionalCoordinate,
    y: optionalCoordinate,
    z: optionalCoordinate,
  },
  addedCombatant = z.strictObject({
    ...combatantFields,
    kind: z.literal("AddedCombatant"),
    lineType: z.literal("03"),
    messageType: z.literal("AddCombatant"),
    ownerId: optionalHex,
    worldId: optionalHex,
  }),
  removedCombatant = z.strictObject({
    ...combatantFields,
    kind: z.literal("RemovedCombatant"),
    lineType: z.literal("04"),
    messageType: z.literal("RemoveCombatant"),
    owner: optionalHex,
  }),
  combatantMemory = z.strictObject({
    ...base,
    change: z.enum(["Add", "Change", "Remove"]),
    entries: z.array(memoryEntry).readonly(),
    id: hex32,
    kind: z.literal("CombatantMemory"),
    lineType: z.literal("261"),
    messageType: z.literal("261"),
  }),
  coordinateInput = z.union([wire.actDecimal, z.literal("")]),
  countInput = z.union([wire.count, z.literal("")]),
  combatantNumbers = {
    currentHp: countInput,
    currentMp: countInput,
    heading: coordinateInput,
    hp: countInput,
    mp: countInput,
    x: coordinateInput,
    y: coordinateInput,
    z: coordinateInput,
  },
  networkEffectResult = z.strictObject({
    ...base,
    currentHp: optionalCount,
    currentMp: optionalCount,
    currentShield: optionalCount,
    heading: optionalCoordinate,
    id: hex32,
    kind: z.literal("NetworkEffectResult"),
    lineType: z.literal("37"),
    maxHp: optionalCount,
    maxMp: optionalCount,
    messageType: z.literal("EffectResult"),
    name: z.string(),
    sequenceId: z.string().regex(/^[0-9a-f]+$/i),
    x: optionalCoordinate,
    y: optionalCoordinate,
    z: optionalCoordinate,
  }),
  networkUpdateHP = z.strictObject({
    ...base,
    currentHp: optionalCount,
    currentMp: optionalCount,
    heading: optionalCoordinate,
    id: hex32,
    kind: z.literal("NetworkUpdateHP"),
    lineType: z.literal("39"),
    maxHp: optionalCount,
    maxMp: optionalCount,
    messageType: z.literal("UpdateHp"),
    name: z.string(),
    x: optionalCoordinate,
    y: optionalCoordinate,
    z: optionalCoordinate,
  }),
  inputSchema = z.discriminatedUnion("kind", [
    addedCombatant.extend(combatantNumbers),
    removedCombatant.extend(combatantNumbers),
    combatantMemory,
    networkEffectResult.extend({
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
    networkUpdateHP.extend({
      currentHp: countInput,
      currentMp: countInput,
      heading: coordinateInput,
      maxHp: countInput,
      maxMp: countInput,
      x: coordinateInput,
      y: coordinateInput,
      z: coordinateInput,
    }),
  ]),
  observation = (record: RecordData): unknown => {
    const { fields, time } = record;
    // oxlint-disable-next-line typescript/switch-exhaustiveness-check -- Other families go through log-input.
    switch (record.kind) {
      case "AddedCombatant":
      case "RemovedCombatant": {
        const common = {
          currentHp: fields.currentHp,
          currentMp: fields.currentMp,
          heading: fields.heading,
          hp: fields.hp,
          id: fields.id,
          job: fields.job,
          kind: record.kind,
          level: fields.level,
          lineType: record.lineType,
          messageType: record.messageType,
          mp: fields.mp,
          name: fields.name,
          npcBaseId: fields.npcBaseId,
          npcNameId: fields.npcNameId,
          time,
          world: fields.world,
          x: fields.x,
          y: fields.y,
          z: fields.z,
        };
        if (record.kind === "AddedCombatant") {
          return { ...common, ownerId: fields.ownerId, worldId: fields.worldId };
        }
        return { ...common, owner: fields.owner };
      }
      case "CombatantMemory": {
        return {
          change: fields.change,
          entries: record.repeating,
          id: fields.id,
          kind: record.kind,
          lineType: record.lineType,
          messageType: record.messageType,
          time,
        };
      }
      case "NetworkEffectResult": {
        return {
          currentHp: fields.currentHp,
          currentMp: fields.currentMp,
          currentShield: fields.currentShield,
          heading: fields.heading,
          id: fields.id,
          kind: record.kind,
          lineType: record.lineType,
          maxHp: fields.maxHp,
          maxMp: fields.maxMp,
          messageType: record.messageType,
          name: fields.name,
          sequenceId: fields.sequenceId,
          time,
          x: fields.x,
          y: fields.y,
          z: fields.z,
        };
      }
      case "NetworkUpdateHP": {
        return {
          currentHp: fields.currentHp,
          currentMp: fields.currentMp,
          heading: fields.heading,
          id: fields.id,
          kind: record.kind,
          lineType: record.lineType,
          maxHp: fields.maxHp,
          maxMp: fields.maxMp,
          messageType: record.messageType,
          name: fields.name,
          time,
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
  combatants = {
    addedCombatant,
    combatantMemory,
    networkEffectResult,
    networkUpdateHP,
    normalize,
    removedCombatant,
  };

export { combatants };
