import { z } from "zod";

import { combatants } from "./events/combatants";
import { director } from "./events/director";
import { gauges } from "./events/gauges";
import { type LogObservationCandidate, normalizeObservation } from "./events/normalize-observation";
import { periodicEffects } from "./events/periodic-effects";
import { statusSnapshots } from "./events/status-snapshots";
import { wire } from "./events/wire";
import { logEvent } from "./log-event";
import type { LogEvent } from "./log-event";
import { protocolLog } from "./protocol-log";

type RecordData = Extract<ReturnType<typeof protocolLog.parse>, { kind: "event" }>["event"];
type Result = { kind: "event"; event: LogEvent } | { kind: "ignored" } | { kind: "invalid" };
interface ReadLogResult {
  parsed: Result;
  record: RecordData | undefined;
}

/* oxlint-disable anti-slop/no-shape-in-symbol-names -- Reuse the parsed event validators via Zod's public field API. */
const { count, decimal } = wire,
  hp = count.pipe(logEvent.gainsEffect.shape.targetMaxHp),
  positionFields = { heading: decimal, x: decimal, y: decimal, z: decimal },
  optionalCoordinate = z.union([decimal, z.literal("")]),
  actionResource = z.union([count, z.literal("")]),
  actionCoordinate = z.union([wire.actDecimal, z.literal("")]),
  actionSnapshot = z
    .strictObject({
      currentHp: actionResource,
      currentMp: actionResource,
      heading: actionCoordinate,
      maxHp: actionResource,
      maxMp: actionResource,
      x: actionCoordinate,
      y: actionCoordinate,
      z: actionCoordinate,
    })
    .readonly(),
  actionInput = {
    sourceSnapshot: actionSnapshot,
    targetCount: count,
    targetIndex: count,
    targetSnapshot: actionSnapshot,
  },
  boolean = z.enum(["0", "1"]).transform((value) => value === "1"),
  schema = z.discriminatedUnion("kind", [
    logEvent.zone,
    logEvent.cast.extend({
      castTimeMs: logEvent.secondsToMilliseconds,
      x: actionCoordinate.optional(),
      y: actionCoordinate.optional(),
      z: actionCoordinate.optional(),
      heading: actionCoordinate.optional(),
    }),
    logEvent.player,
    logEvent.playerStats.extend({ job: count.pipe(logEvent.playerStats.shape.job) }),
    logEvent.gameLog,
    logEvent.headMarker,
    logEvent.ability.extend(actionInput),
    logEvent.aoeAbility.extend(actionInput),
    logEvent.party.extend({
      partyCount: count.pipe(logEvent.party.shape.partyCount),
      members: logEvent.party.shape.members.transform((members) =>
        members.map((member) => member.toUpperCase()),
      ),
    }),
    logEvent.gainsEffect.extend({
      durationMs: logEvent.secondsToMilliseconds,
      // The producer leaves source HP blank if its combatant lookup misses.
      sourceMaxHp: z.union([hp, z.literal("").transform(() => null)]),
      targetMaxHp: hp,
    }),
    logEvent.losesEffect,
    logEvent.actorMove.extend(positionFields),
    logEvent.actorSetPos.extend(positionFields),
    logEvent.spawnNpcExtra,
    logEvent.actorControlExtra,
    logEvent.actorControlSelfExtra,
    logEvent.lineRegistration.extend({
      id: count.pipe(logEvent.lineRegistration.shape.id),
      version: count.pipe(logEvent.lineRegistration.shape.version),
    }),
    logEvent.mapEffect,
    logEvent.inCombat.extend({
      inACTCombat: boolean,
      inGameCombat: boolean,
      isACTChanged: boolean,
      isGameChanged: boolean,
    }),
    logEvent.rsvData,
    logEvent.networkCancelAbility,
    logEvent.wasDefeated,
    logEvent.networkRaidMarker.extend({ x: decimal, y: decimal, z: decimal }),
    logEvent.networkTargetMarker,
    logEvent.nameToggle,
    logEvent.tether,
    logEvent.map,
    logEvent.systemLogMessage,
    logEvent.fateDirector,
    logEvent.ceDirector,
    logEvent.startsUsingExtra.extend(positionFields),
    z
      .strictObject({
        ...logEvent.abilityExtra.shape,
        dataFlag: z.enum(["0", "1"]).transform(Number).pipe(logEvent.abilityExtra.shape.dataFlag),
        heading: decimal,
        x: optionalCoordinate,
        y: optionalCoordinate,
        z: optionalCoordinate,
      })
      .pipe(logEvent.abilityExtra),
    logEvent.contentFinderSettings.extend({
      explorerMode: count.pipe(logEvent.contentFinderSettings.shape.explorerMode),
      inContentFinderContent: z.enum(["False", "True"]).transform((value) => value === "True"),
      levelSync: count.pipe(logEvent.contentFinderSettings.shape.levelSync),
      minimalItemLevel: count.pipe(logEvent.contentFinderSettings.shape.minimalItemLevel),
      silenceEcho: count.pipe(logEvent.contentFinderSettings.shape.silenceEcho),
      unrestrictedParty: count.pipe(logEvent.contentFinderSettings.shape.unrestrictedParty),
    }),
    logEvent.npcYell,
    logEvent.battleTalk2.extend({ displayMs: count.pipe(logEvent.battleTalk2.shape.displayMs) }),
    logEvent.countdown.extend({
      countdownTime: count.pipe(logEvent.countdown.shape.countdownTime),
    }),
    logEvent.countdownCancel,
  ]),
  /* oxlint-enable anti-slop/no-shape-in-symbol-names */
  changeZoneObservation = (record: RecordData) => {
    const { fields, time } = record;
    return { kind: "zone", name: fields.name, time, zoneId: fields.id };
  },
  changedPlayerObservation = (record: RecordData) => {
    const { fields, time } = record;
    return { kind: "player", name: fields.name, playerId: fields.id, time };
  },
  playerStatsObservation = (record: RecordData) => {
    const { fields, time } = record;
    return { job: fields.job, kind: "playerStats", time };
  },
  gameLogObservation = (record: RecordData) => {
    const { fields, time } = record;
    return { code: fields.code, kind: "gameLog", text: fields.line, time };
  },
  startsUsingObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      ability: fields.ability,
      abilityId: fields.id,
      castTimeMs: fields.castTime,
      x: fields.x,
      y: fields.y,
      z: fields.z,
      heading: fields.heading,
      kind: "StartsUsing",
      source: fields.source,
      sourceId: fields.sourceId,
      target: fields.target,
      targetId: fields.targetId,
      time,
    };
  },
  headMarkerObservation = (record: RecordData) => {
    const { fields, time } = record;
    const marker = {
      kind: "headMarker" as const,
      markerId: fields.id,
      target: fields.target,
      targetId: fields.targetId,
      time,
    };
    if (fields.data0 !== undefined) {
      return { ...marker, data0: fields.data0 };
    }
    return marker;
  },
  partyListObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      kind: "party",
      members: record.rawFields.slice(3),
      partyCount: fields.partyCount,
      time,
    };
  },
  abilityObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      ability: fields.ability,
      abilityId: fields.id,
      actionSequence: fields.sequence,
      effects: Array.from({ length: 8 }, (_unused, index) => ({
        flags: record.rawFields[8 + index * 2],
        value: record.rawFields[9 + index * 2],
      })),
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      metadata: {
        actionAnimationId: fields.actionAnimationId,
        actionId: fields.actionId,
        animationLockTime: fields.animationLockTime,
        effectDisplayType: fields.effectDisplayType,
        ownerId: fields.ownerId,
        ownerName: fields.ownerName,
        rotationHex: fields.rotationHex,
      },
      source: fields.source,
      sourceId: fields.sourceId,
      sourceSnapshot: {
        currentHp: fields.currentHp,
        currentMp: fields.currentMp,
        heading: fields.heading,
        maxHp: fields.maxHp,
        maxMp: fields.maxMp,
        x: fields.x,
        y: fields.y,
        z: fields.z,
      },
      target: fields.target,
      targetCount: fields.targetCount,
      targetId: fields.targetId,
      targetIndex: fields.targetIndex,
      targetSnapshot: {
        currentHp: fields.targetCurrentHp,
        currentMp: fields.targetCurrentMp,
        heading: fields.targetHeading,
        maxHp: fields.targetMaxHp,
        maxMp: fields.targetMaxMp,
        x: fields.targetX,
        y: fields.targetY,
        z: fields.targetZ,
      },
      time,
    };
  },
  gainsEffectObservation = (record: RecordData) => {
    const { fields, time } = record;
    const common = {
      count: fields.count,
      effect: fields.effect,
      effectId: fields.effectId,
      kind: record.kind,
      source: fields.source,
      sourceId: fields.sourceId,
      target: fields.target,
      targetId: fields.targetId,
      time,
    };
    if (record.kind === "GainsEffect") {
      return {
        ...common,
        durationMs: fields.duration,
        sourceMaxHp: fields.sourceMaxHp,
        targetMaxHp: fields.targetMaxHp,
      };
    }
    return common;
  },
  actorMoveObservation = (record: RecordData) => {
    const { fields, time } = record;
    const common = {
      heading: fields.heading,
      id: fields.id,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      time,
      x: fields.x,
      y: fields.y,
      z: fields.z,
    };
    if (record.kind === "ActorMove") {
      return { ...common, moveType: fields.moveType };
    }
    return common;
  },
  spawnNpcExtraObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      animationState: fields.animationState,
      id: fields.id,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      parentId: fields.parentId,
      tetherId: fields.tetherId,
      time,
    };
  },
  actorControlExtraObservation = (record: RecordData) => {
    const { fields, time } = record;
    const common = {
      category: fields.category,
      id: fields.id,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      param1: fields.param1,
      param2: fields.param2,
      param3: fields.param3,
      param4: fields.param4,
      time,
    };
    if (record.kind === "ActorControlSelfExtra") {
      return { ...common, param5: fields.param5, param6: fields.param6 };
    }
    return common;
  },
  lineRegistrationObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      id: fields.id,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      name: fields.name,
      source: fields.source,
      time,
      version: fields.version,
    };
  },
  mapEffectObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      flags: fields.flags,
      instance: fields.instance,
      kind: record.kind,
      lineType: record.lineType,
      location: fields.location,
      messageType: record.messageType,
      time,
    };
  },
  inCombatObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      inACTCombat: fields.inACTCombat,
      inGameCombat: fields.inGameCombat,
      isACTChanged: fields.isACTChanged,
      isGameChanged: fields.isGameChanged,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      time,
    };
  },
  rSVDataObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      key: fields.key,
      kind: record.kind,
      lineType: record.lineType,
      locale: fields.locale,
      messageType: record.messageType,
      time,
      value: fields.value,
    };
  },
  networkCancelAbilityObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      id: fields.id,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      name: fields.name,
      reason: fields.reason,
      source: fields.source,
      sourceId: fields.sourceId,
      time,
    };
  },
  wasDefeatedObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      source: fields.source,
      sourceId: fields.sourceId,
      target: fields.target,
      targetId: fields.targetId,
      time,
    };
  },
  networkRaidMarkerObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      id: fields.id,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      name: fields.name,
      operation: fields.operation,
      time,
      waymark: fields.waymark,
      x: fields.x,
      y: fields.y,
      z: fields.z,
    };
  },
  networkTargetMarkerObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      id: fields.id,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      name: fields.name,
      operation: fields.operation,
      targetId: fields.targetId,
      targetName: fields.targetName,
      time,
      waymark: fields.waymark,
    };
  },
  nameToggleObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      id: fields.id,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      name: fields.name,
      targetId: fields.targetId,
      targetName: fields.targetName,
      time,
      toggle: fields.toggle,
    };
  },
  tetherObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      id: fields.id,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      source: fields.source,
      sourceId: fields.sourceId,
      target: fields.target,
      targetId: fields.targetId,
      time,
    };
  },
  mapObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      id: fields.id,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      placeName: fields.placeName,
      placeNameSub: fields.placeNameSub,
      regionName: fields.regionName,
      time,
    };
  },
  systemLogMessageObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      id: fields.id,
      instance: fields.instance,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      param0: fields.param0,
      param1: fields.param1,
      param2: fields.param2,
      time,
    };
  },
  fateDirectorObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      category: fields.category,
      fateId: fields.fateId,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      progress: fields.progress,
      time,
    };
  },
  cEDirectorObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      ceKey: fields.ceKey,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      numPlayers: fields.numPlayers,
      popTime: fields.popTime,
      progress: fields.progress,
      status: fields.status,
      time,
      timeRemaining: fields.timeRemaining,
    };
  },
  startsUsingExtraObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      heading: fields.heading,
      id: fields.id,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      sourceId: fields.sourceId,
      time,
      x: fields.x,
      y: fields.y,
      z: fields.z,
    };
  },
  abilityExtraObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      animationTargetId: fields.animationTargetId,
      dataFlag: fields.dataFlag,
      globalEffectCounter: fields.globalEffectCounter,
      heading: fields.heading,
      id: fields.id,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      sourceId: fields.sourceId,
      time,
      x: fields.x,
      y: fields.y,
      z: fields.z,
    };
  },
  contentFinderSettingsObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      explorerMode: fields.explorerMode,
      inContentFinderContent: fields.inContentFinderContent,
      kind: record.kind,
      levelSync: fields.levelSync,
      lineType: record.lineType,
      messageType: record.messageType,
      minimalItemLevel: fields.minimalItemLevel,
      silenceEcho: fields.silenceEcho,
      time,
      unrestrictedParty: fields.unrestrictedParty,
      zoneId: fields.zoneId,
      zoneName: fields.zoneName,
    };
  },
  npcYellObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      npcId: fields.npcId,
      npcNameId: fields.npcNameId,
      npcYellId: fields.npcYellId,
      time,
    };
  },
  battleTalk2Observation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      displayMs: fields.displayMs,
      instance: fields.instance,
      instanceContentTextId: fields.instanceContentTextId,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      npcId: fields.npcId,
      npcNameId: fields.npcNameId,
      time,
    };
  },
  countdownObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      countdownTime: fields.countdownTime,
      id: fields.id,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      name: fields.name,
      result: fields.result,
      time,
      worldId: fields.worldId,
    };
  },
  countdownCancelObservation = (record: RecordData) => {
    const { fields, time } = record;
    return {
      id: fields.id,
      kind: record.kind,
      lineType: record.lineType,
      messageType: record.messageType,
      name: fields.name,
      time,
      worldId: fields.worldId,
    };
  },
  // Unmapped families retain their raw record without inventing a canonical observation.
  observations = new Map<RecordData["kind"], (record: RecordData) => LogObservationCandidate>([
    ["ChangeZone", changeZoneObservation],
    ["ChangedPlayer", changedPlayerObservation],
    ["PlayerStats", playerStatsObservation],
    ["GameLog", gameLogObservation],
    ["StartsUsing", startsUsingObservation],
    ["HeadMarker", headMarkerObservation],
    ["PartyList", partyListObservation],
    ["Ability", abilityObservation],
    ["NetworkAOEAbility", abilityObservation],
    ["GainsEffect", gainsEffectObservation],
    ["LosesEffect", gainsEffectObservation],
    ["ActorMove", actorMoveObservation],
    ["ActorSetPos", actorMoveObservation],
    ["SpawnNpcExtra", spawnNpcExtraObservation],
    ["ActorControlExtra", actorControlExtraObservation],
    ["ActorControlSelfExtra", actorControlExtraObservation],
    ["LineRegistration", lineRegistrationObservation],
    ["MapEffect", mapEffectObservation],
    ["InCombat", inCombatObservation],
    ["RSVData", rSVDataObservation],
    ["NetworkCancelAbility", networkCancelAbilityObservation],
    ["WasDefeated", wasDefeatedObservation],
    ["NetworkRaidMarker", networkRaidMarkerObservation],
    ["NetworkTargetMarker", networkTargetMarkerObservation],
    ["NameToggle", nameToggleObservation],
    ["Tether", tetherObservation],
    ["Map", mapObservation],
    ["SystemLogMessage", systemLogMessageObservation],
    ["FateDirector", fateDirectorObservation],
    ["CEDirector", cEDirectorObservation],
    ["StartsUsingExtra", startsUsingExtraObservation],
    ["AbilityExtra", abilityExtraObservation],
    ["ContentFinderSettings", contentFinderSettingsObservation],
    ["NpcYell", npcYellObservation],
    ["BattleTalk2", battleTalk2Observation],
    ["Countdown", countdownObservation],
    ["CountdownCancel", countdownCancelObservation],
  ]),
  normalize = (record: RecordData): Result => {
    const familyResult =
      combatants.normalize(record) ??
      statusSnapshots.normalize(record) ??
      periodicEffects.normalize(record) ??
      gauges.normalize(record) ??
      director.normalize(record);
    if (familyResult !== undefined) {
      return familyResult;
    }
    return (
      normalizeObservation(schema, observations.get(record.kind)?.(record)) ?? { kind: "ignored" }
    );
  },
  read = (line: string): ReadLogResult => {
    const result = protocolLog.parse(line);
    if (result.kind !== "event") {
      return { parsed: { kind: result.kind }, record: undefined };
    }
    return { parsed: normalize(result.event), record: result.event };
  },
  logInput = { read };

export { logInput };
