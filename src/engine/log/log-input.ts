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
import { type RecordData, observationHeader, protocolLog } from "./protocol-log";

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
    const { fields } = record;
    return {
      ...observationHeader(record),
      ability: fields.ability,
      abilityId: fields.id,
      actionSequence: fields.sequence,
      effects: Array.from({ length: 8 }, (_unused, index) => ({
        flags: record.rawFields[8 + index * 2],
        value: record.rawFields[9 + index * 2],
      })),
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
    const { fields } = record;
    const common = {
      ...observationHeader(record),
      heading: fields.heading,
      id: fields.id,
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
    const { fields } = record;
    return {
      ...observationHeader(record),
      animationState: fields.animationState,
      id: fields.id,
      parentId: fields.parentId,
      tetherId: fields.tetherId,
    };
  },
  actorControlExtraObservation = (record: RecordData) => {
    const { fields } = record;
    const common = {
      ...observationHeader(record),
      category: fields.category,
      id: fields.id,
      param1: fields.param1,
      param2: fields.param2,
      param3: fields.param3,
      param4: fields.param4,
    };
    if (record.kind === "ActorControlSelfExtra") {
      return { ...common, param5: fields.param5, param6: fields.param6 };
    }
    return common;
  },
  lineRegistrationObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      id: fields.id,
      name: fields.name,
      source: fields.source,
      version: fields.version,
    };
  },
  mapEffectObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      flags: fields.flags,
      instance: fields.instance,
      location: fields.location,
    };
  },
  inCombatObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      inACTCombat: fields.inACTCombat,
      inGameCombat: fields.inGameCombat,
      isACTChanged: fields.isACTChanged,
      isGameChanged: fields.isGameChanged,
    };
  },
  rSVDataObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      key: fields.key,
      locale: fields.locale,
      value: fields.value,
    };
  },
  networkCancelAbilityObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      id: fields.id,
      name: fields.name,
      reason: fields.reason,
      source: fields.source,
      sourceId: fields.sourceId,
    };
  },
  wasDefeatedObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      source: fields.source,
      sourceId: fields.sourceId,
      target: fields.target,
      targetId: fields.targetId,
    };
  },
  networkRaidMarkerObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      id: fields.id,
      name: fields.name,
      operation: fields.operation,
      waymark: fields.waymark,
      x: fields.x,
      y: fields.y,
      z: fields.z,
    };
  },
  networkTargetMarkerObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      id: fields.id,
      name: fields.name,
      operation: fields.operation,
      targetId: fields.targetId,
      targetName: fields.targetName,
      waymark: fields.waymark,
    };
  },
  nameToggleObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      id: fields.id,
      name: fields.name,
      targetId: fields.targetId,
      targetName: fields.targetName,
      toggle: fields.toggle,
    };
  },
  tetherObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      id: fields.id,
      source: fields.source,
      sourceId: fields.sourceId,
      target: fields.target,
      targetId: fields.targetId,
    };
  },
  mapObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      id: fields.id,
      placeName: fields.placeName,
      placeNameSub: fields.placeNameSub,
      regionName: fields.regionName,
    };
  },
  systemLogMessageObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      id: fields.id,
      instance: fields.instance,
      param0: fields.param0,
      param1: fields.param1,
      param2: fields.param2,
    };
  },
  fateDirectorObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      category: fields.category,
      fateId: fields.fateId,
      progress: fields.progress,
    };
  },
  cEDirectorObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      ceKey: fields.ceKey,
      numPlayers: fields.numPlayers,
      popTime: fields.popTime,
      progress: fields.progress,
      status: fields.status,
      timeRemaining: fields.timeRemaining,
    };
  },
  startsUsingExtraObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      heading: fields.heading,
      id: fields.id,
      sourceId: fields.sourceId,
      x: fields.x,
      y: fields.y,
      z: fields.z,
    };
  },
  abilityExtraObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      animationTargetId: fields.animationTargetId,
      dataFlag: fields.dataFlag,
      globalEffectCounter: fields.globalEffectCounter,
      heading: fields.heading,
      id: fields.id,
      sourceId: fields.sourceId,
      x: fields.x,
      y: fields.y,
      z: fields.z,
    };
  },
  contentFinderSettingsObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      explorerMode: fields.explorerMode,
      inContentFinderContent: fields.inContentFinderContent,
      levelSync: fields.levelSync,
      minimalItemLevel: fields.minimalItemLevel,
      silenceEcho: fields.silenceEcho,
      unrestrictedParty: fields.unrestrictedParty,
      zoneId: fields.zoneId,
      zoneName: fields.zoneName,
    };
  },
  npcYellObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      npcId: fields.npcId,
      npcNameId: fields.npcNameId,
      npcYellId: fields.npcYellId,
    };
  },
  battleTalk2Observation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      displayMs: fields.displayMs,
      instance: fields.instance,
      instanceContentTextId: fields.instanceContentTextId,
      npcId: fields.npcId,
      npcNameId: fields.npcNameId,
    };
  },
  countdownObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      countdownTime: fields.countdownTime,
      id: fields.id,
      name: fields.name,
      result: fields.result,
      worldId: fields.worldId,
    };
  },
  countdownCancelObservation = (record: RecordData) => {
    const { fields } = record;
    return {
      ...observationHeader(record),
      id: fields.id,
      name: fields.name,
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
