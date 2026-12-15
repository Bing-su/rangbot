import { surfaceSize } from "$src/lib/overlay/surface-size";
import { languagePreferences } from "$src/settings/language-preferences";
import { z } from "zod";

// Keep incoming host contracts together; transport code validates against these schemas.
const captureCountsField = "shapes",
  captureCountsSchema = z.strictObject({
    networkCast: z.number().int().nonnegative(),
    networkZone: z.number().int().nonnegative(),
    parsedCast: z.number().int().nonnegative(),
    parsedZone: z.number().int().nonnegative(),
  }),
  packetProfileSchema = z.enum(["Active", "ProfileUnavailable", "Unavailable", "WaitingForBuild"]),
  captureStatusSchema = z.enum([
    "Idle",
    "Ready",
    "Recording",
    "Saved",
    "SaveFailed",
    "Unavailable",
  ]),
  replayStatusSchema = z.enum(["Idle", "Running", "Completed", "Failed"]),
  pluginLogSchema = z.strictObject({
    kind: z.literal("pluginLog"),
    entries: z
      .array(
        z.strictObject({
          id: z.number().int().positive(),
          time: z.number().int().nonnegative().max(8_640_000_000_000_000),
          level: z.enum(["info", "warning", "error"]),
          source: z.enum(["connection", "packets", "overlay"]),
          code: z
            .string()
            .regex(/^[A-Z_]+$/)
            .max(64),
        }),
      )
      .max(100),
  }),
  replayEvidenceSchema = z.strictObject({
    build: z.string(),
    elapsedMs: z.number().int().nonnegative(),
    emittingPackets: z.number().int().nonnegative(),
    lengthMismatch: z.number().int().nonnegative(),
    noOutput: z.number().int().nonnegative(),
    packets: z.number().int().nonnegative(),
    produced: z.number().int().nonnegative(),
    profileMatched: z.boolean(),
    region: z.string(),
    regionSource: z.enum(["packet", "operator", "profile"]),
    rejected: z.number().int().nonnegative(),
    truncated: z.number().int().nonnegative(),
    unknownOpcode: z.number().int().nonnegative(),
  }),
  packetNameSchema = z.string().regex(/^[A-Za-z0-9]{1,64}$/),
  packetLayoutSchema = z.strictObject({
    group: packetNameSchema,
    family: packetNameSchema,
    opcode: z.uint32().max(65535),
    minimumPayloadBytes: z.number().int().positive(),
    actualPayloadBytes: z.number().int().nonnegative().nullable(),
    lengthMismatches: z.number().int().nonnegative(),
    lastMismatchBytes: z.number().int().nonnegative().nullable(),
    received: z.number().int().nonnegative(),
    noOutput: z.number().int().nonnegative(),
    decodeRejected: z.number().int().nonnegative(),
    decodeLogId: z.number().int().positive().nullable(),
    produced: z.number().int().nonnegative(),
    queued: z.number().int().nonnegative(),
    queueRejected: z.number().int().nonnegative(),
    firstSequence: z.number().int().positive().nullable(),
    lastSequence: z.number().int().positive().nullable(),
  }),
  diagnosticResponse = z.strictObject({
    kind: z.literal("hostDiagnostics"),
    requestId: z.string().regex(/^[0-9a-f]{32}$/),
    pluginVersion: z.string().nullable(),
    actVersion: z.string().nullable(),
    gameBuild: z.string().nullable(),
    gameSourceLost: z.string().nullable(),
    region: z.string().nullable(),
    inputSource: z.string().nullable(),
    processSubscribed: z.boolean(),
    packetSubscribed: z.boolean(),
    packetProfile: packetProfileSchema,
    packetProfileIssue: z.literal("AMBIGUOUS_REGION").nullable(),
    packetCallbacks: z.number().int().nonnegative(),
    packetAttachAttempts: z.number().int().nonnegative(),
    packetAttachFailures: z.number().int().nonnegative(),
    packetAttachLogId: z.number().int().positive().nullable(),
    packetInvalidFrames: z.number().int().nonnegative(),
    packetHeaderChecks: z.number().int().nonnegative(),
    territoryResets: z.number().int().nonnegative(),
    unsupportedFamilies: z.array(z.string().regex(/^[A-Za-z0-9]+$/)).max(64),
    packetFamilies: z.array(packetLayoutSchema).max(64),
    overlayReady: z.boolean(),
    overlayWidth: z.number().int().nonnegative().nullable(),
    overlayHeight: z.number().int().nonnegative().nullable(),
    overlayPositionVisible: z.boolean().nullable(),
    overlayFrameSequence: z.number().int().positive().nullable(),
    captureStatus: captureStatusSchema,
    captureStarted: z.boolean(),
    captureStopped: z.boolean(),
    captureSaved: z.boolean(),
    replayStatus: replayStatusSchema,
    replayEvidence: replayEvidenceSchema.nullable(),
  }),
  countsSchema = z
    .strictObject({
      imported: z.number().int().nonnegative(),
      kind: z.literal("spikeCounts"),
      live: z.number().int().nonnegative(),
      packetProfile: packetProfileSchema.optional(),
      gameLogLanguage: z
        .strictObject({
          sourceId: z.string().nonempty(),
          locale: languagePreferences.pluginLanguage.nullable(),
        })
        .optional(),
      [captureCountsField]: captureCountsSchema.optional(),
    })
    .transform(({ [captureCountsField]: captureCounts, ...counts }) => ({
      ...counts,
      captureCounts,
    })),
  startSchema = z.strictObject({
    kind: z.literal("inputStarted"),
    sourceId: z.string().nonempty(),
    logLanguage: languagePreferences.pluginLanguage.nullish(),
  }),
  overlayStatusSchema = z.strictObject({ kind: z.literal("overlayStatus"), ok: z.boolean() }),
  packetCaptureSchema = z.strictObject({
    kind: z.literal("packetCaptureStatus"),
    status: captureStatusSchema,
    build: z.string().nullable(),
    region: z.string().nullable(),
    groups: z.array(packetNameSchema).max(64),
    captureOnlyGroups: z.array(packetNameSchema).max(64),
    layouts: z.array(packetLayoutSchema).max(64).nullable(),
    samples: z
      .array(
        z.strictObject({
          family: packetNameSchema,
          captureOnly: z.boolean(),
          matching: z.number().int().nonnegative(),
          mismatched: z.number().int().nonnegative(),
        }),
      )
      .max(64),
  }),
  positionStatusSchema = z.strictObject({
    size: surfaceSize.schema.optional(),
    enabled: z.boolean(),
    kind: z.literal("positionStatus"),
    surface: z.enum(["timeline", "alerts"]),
    position: z.strictObject({ left: z.int32(), top: z.int32() }).optional(),
  }),
  positionRestoreSchema = z.strictObject({
    kind: z.literal("positionRestore"),
    surface: z.enum(["timeline", "alerts"]),
    ok: z.boolean(),
  }),
  scaleStatusSchema = z.strictObject({ kind: z.literal("scaleStatus"), ok: z.boolean() });

export {
  replayStatusSchema,
  pluginLogSchema,
  diagnosticResponse,
  countsSchema,
  startSchema,
  overlayStatusSchema,
  packetCaptureSchema,
  positionStatusSchema,
  positionRestoreSchema,
  scaleStatusSchema,
};
