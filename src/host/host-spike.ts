import { chatRules } from "$src/engine/chat/chat-rules";
import { inputProtocol } from "$src/engine/input/input-protocol";
import { type PositionRequest, positionQuery } from "$src/engine/input/position-query";
import { overlayScale } from "$src/lib/overlay/overlay-scale";
import { surfaceSize } from "$src/lib/overlay/surface-size";
import { z } from "zod";

interface HostBridge {
  addEventListener: {
    (type: "message", listener: (event: MessageEvent<unknown>) => void): void;
    (type: "sharedbufferreceived", listener: (event: unknown) => void): void;
  };
  removeEventListener: {
    (type: "message", listener: (event: MessageEvent<unknown>) => void): void;
    (type: "sharedbufferreceived", listener: (event: unknown) => void): void;
  };
  releaseBuffer?: (buffer: ArrayBuffer) => void;
  postMessage?: (message: string) => void;
}

const maximumStartPayloadLength = 65_536,
  maximumCombatantNameLength = 128,
  bridgeSchema = z.custom<HostBridge>(
    (value) =>
      typeof value === "object" &&
      value !== null &&
      typeof Reflect.get(value, "addEventListener") === "function" &&
      typeof Reflect.get(value, "removeEventListener") === "function",
  ),
  shapesSchema = z.strictObject({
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
    packets: z.number().int().nonnegative(),
    produced: z.number().int().nonnegative(),
    profileMatched: z.boolean(),
    region: z.string(),
    rejected: z.number().int().nonnegative(),
    truncated: z.number().int().nonnegative(),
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
    preview: z.enum(["Displayed", "Rejected", "Unavailable"]).nullable(),
    captureStatus: captureStatusSchema,
    captureStarted: z.boolean(),
    captureStopped: z.boolean(),
    captureSaved: z.boolean(),
    replayStatus: replayStatusSchema,
    replayEvidence: replayEvidenceSchema.nullable(),
  }),
  countsSchema = z.strictObject({
    imported: z.number().int().nonnegative(),
    kind: z.literal("spikeCounts"),
    live: z.number().int().nonnegative(),
    packetProfile: packetProfileSchema.optional(),
    shapes: shapesSchema.optional(),
  }),
  startSchema = z.strictObject({
    kind: z.literal("inputStarted"),
    sourceId: z.string().nonempty(),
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
    position: z.strictObject({ left: z.int32(), top: z.int32() }).optional(),
  }),
  positionRestoreSchema = z.strictObject({ kind: z.literal("positionRestore"), ok: z.boolean() }),
  scaleStatusSchema = z.strictObject({ kind: z.literal("scaleStatus"), ok: z.boolean() }),
  proximityRequestSchema = z.strictObject({
    sourceId: z.string().regex(/^[0-9a-f]{32}$/i),
    targetName: z.string().nonempty().max(maximumCombatantNameLength),
    watchId: z.number().int().positive(),
    zoneId: z
      .string()
      .regex(/^[0-9a-f]{1,8}$/i)
      .refine((value) => !/^0+$/.test(value)),
  }),
  findBridge = () => {
    const chrome: unknown = Reflect.get(globalThis, "chrome");
    if (typeof chrome !== "object" || chrome === null) {
      return undefined;
    }
    return bridgeSchema.safeParse(Reflect.get(chrome, "webview"));
  },
  probe = async (
    preview?: string,
  ): Promise<
    | { status: "received"; evidence: z.output<typeof diagnosticResponse> }
    | { status: "unavailable" | "timeout" | "invalid" | "sendFailed" }
  > => {
    const bridge = findBridge();
    if (bridge === undefined || !bridge.success || typeof bridge.data.postMessage !== "function") {
      return { status: "unavailable" };
    }
    const channel = bridge.data,
      requestId = crypto.randomUUID().replaceAll("-", "");
    let cleanup: (() => void) | undefined;
    return new Promise<Awaited<ReturnType<typeof probe>>>((resolve) => {
      const receive = ({ data }: MessageEvent<unknown>) => {
          // Other host messages and stale replies cannot complete this request.
          if (
            typeof data !== "object" ||
            data === null ||
            Reflect.get(data, "kind") !== "hostDiagnostics" ||
            Reflect.get(data, "requestId") !== requestId
          ) {
            return;
          }
          const result = diagnosticResponse.safeParse(data);
          resolve(
            result.success ? { evidence: result.data, status: "received" } : { status: "invalid" },
          );
        },
        timer = setTimeout(() => resolve({ status: "timeout" }), 3000);
      cleanup = () => {
        clearTimeout(timer);
        channel.removeEventListener("message", receive);
      };
      channel.addEventListener("message", receive);
      try {
        const command = preview === undefined ? requestId : `${requestId}:${preview}`;
        channel.postMessage?.(`rangbot:diagnostics:${command}`);
      } catch {
        resolve({ status: "sendFailed" });
      }
    }).finally(() => cleanup?.());
  },
  listen = (receive: (counts: z.output<typeof countsSchema>) => void) => {
    const bridge = findBridge(),
      onMessage = (event: MessageEvent<unknown>) => {
        const parsed = countsSchema.safeParse(event.data);
        if (parsed.success) {
          receive(parsed.data);
        }
      };
    if (bridge === undefined || !bridge.success) {
      return () => {
        /* No host listener was registered. */
      };
    }
    bridge.data.addEventListener("message", onMessage);
    return () => bridge.data.removeEventListener("message", onMessage);
  },
  listenPluginLog = (receive: (entries: z.output<typeof pluginLogSchema>["entries"]) => void) => {
    const bridge = findBridge();
    if (bridge === undefined || !bridge.success) {
      return () => {
        /* No host listener was registered. */
      };
    }
    const listener = (event: MessageEvent<unknown>) => {
      const parsed = pluginLogSchema.safeParse(event.data);
      if (parsed.success) {
        receive(parsed.data.entries);
      }
    };
    bridge.data.addEventListener("message", listener);
    return () => bridge.data.removeEventListener("message", listener);
  },
  listenPacketCapture = (
    receive: (capture: z.output<typeof packetCaptureSchema>) => void,
    receiveReplay: (status: z.output<typeof replayStatusSchema>) => void,
  ) => {
    const bridge = findBridge(),
      onMessage = (event: MessageEvent<unknown>) => {
        const parsed = packetCaptureSchema.safeParse(event.data);
        if (parsed.success) {
          receive(parsed.data);
          return;
        }
        const replay = z
          .strictObject({ kind: z.literal("packetReplayStatus"), status: replayStatusSchema })
          .safeParse(event.data);
        if (replay.success) {
          receiveReplay(replay.data.status);
        }
      };
    if (bridge === undefined || !bridge.success) {
      return () => {
        /* No host listener was registered. */
      };
    }
    bridge.data.addEventListener("message", onMessage);
    return () => bridge.data.removeEventListener("message", onMessage);
  },
  requestPacketCapture = (
    command:
      | { build: string; region: string; groups: string[] }
      | "save"
      | "discard"
      | "stop"
      | "replay",
  ) => {
    const bridge = findBridge();
    if (bridge === undefined || !bridge.success || typeof bridge.data.postMessage !== "function") {
      return false;
    }
    try {
      const payload =
        typeof command === "string"
          ? command
          : `start:${command.build}:${command.region}:${command.groups.join(",")}`;
      // WebView2 sends a single message argument.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(`rangbot:capture:${payload}`);
      return true;
    } catch {
      return false;
    }
  },
  listenOverlay = (receive: (ok: boolean) => void) => {
    const bridge = findBridge(),
      onMessage = (event: MessageEvent<unknown>) => {
        const status = overlayStatusSchema.safeParse(event.data);
        if (status.success) {
          receive(status.data.ok);
        }
      };
    if (bridge === undefined || !bridge.success) {
      return () => {
        /* No host listener was registered. */
      };
    }
    bridge.data.addEventListener("message", onMessage);
    return () => bridge.data.removeEventListener("message", onMessage);
  },
  listenPosition = (
    receive: (status: PositionStatus) => void,
    surface: "timeline" | "alerts" = "timeline",
  ) => {
    const bridge = findBridge(),
      onMessage = (event: MessageEvent<unknown>) => {
        const status = (
          surface === "timeline"
            ? positionStatusSchema
            : positionStatusSchema.extend({ kind: z.literal("alertPositionStatus") })
        ).safeParse(event.data);
        if (status.success) {
          receive(status.data);
        }
      };
    if (bridge === undefined || !bridge.success) {
      return () => {
        /* No host listener was registered. */
      };
    }
    bridge.data.addEventListener("message", onMessage);
    return () => bridge.data.removeEventListener("message", onMessage);
  },
  listenPositionRestore = (
    receive: (ok: boolean) => void,
    surface: "timeline" | "alerts" = "timeline",
  ) => {
    const bridge = findBridge(),
      onMessage = (event: MessageEvent<unknown>) => {
        const result = (
          surface === "timeline"
            ? positionRestoreSchema
            : positionRestoreSchema.extend({ kind: z.literal("alertPositionRestore") })
        ).safeParse(event.data);
        if (result.success) {
          receive(result.data.ok);
        }
      };
    if (bridge === undefined || !bridge.success) {
      return () => {
        /* No host listener was registered. */
      };
    }
    bridge.data.addEventListener("message", onMessage);
    return () => bridge.data.removeEventListener("message", onMessage);
  },
  listenScale = (receive: (ok: boolean) => void) => {
    const bridge = findBridge(),
      onMessage = (event: MessageEvent<unknown>) => {
        const result = scaleStatusSchema.safeParse(event.data);
        if (result.success) {
          receive(result.data.ok);
        }
      };
    if (bridge === undefined || !bridge.success) {
      return () => {
        /* No host listener was registered. */
      };
    }
    bridge.data.addEventListener("message", onMessage);
    return () => bridge.data.removeEventListener("message", onMessage);
  },
  setScale = (scale: unknown) => {
    const bridge = findBridge(),
      parsed = overlayScale.schema.safeParse(scale);
    if (
      bridge === undefined ||
      !bridge.success ||
      !parsed.success ||
      typeof bridge.data.postMessage !== "function"
    ) {
      return false;
    }
    try {
      // The host validates the same bounded scale values independently.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(`rangbot:scale:${parsed.data}`);
      return true;
    } catch {
      return false;
    }
  },
  restorePosition = (
    position: unknown,
    surface: "timeline" | "alerts" = "timeline",
    size?: unknown,
  ) => {
    const bridge = findBridge(),
      parsed = z.strictObject({ left: z.int32(), top: z.int32() }).safeParse(position),
      parsedSize = size === undefined ? undefined : surfaceSize.schema.safeParse(size);
    if (
      bridge === undefined ||
      !bridge.success ||
      !parsed.success ||
      parsedSize?.success === false ||
      typeof bridge.data.postMessage !== "function"
    ) {
      return false;
    }
    try {
      const dimensions =
          parsedSize?.success === true ? `,${parsedSize.data.width},${parsedSize.data.height}` : "",
        message = `rangbot:position:${surface === "alerts" ? "alerts:" : ""}set:${parsed.data.left},${parsed.data.top}${dimensions}`;
      // WebView2 accepts a single local host message.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(message);
      return true;
    } catch {
      return false;
    }
  },
  setPositioning = (
    action: "on" | "off" | "cancel",
    surface: "timeline" | "alerts" = "timeline",
  ) => {
    const bridge = findBridge();
    if (bridge === undefined || !bridge.success || typeof bridge.data.postMessage !== "function") {
      return false;
    }
    try {
      // WebView2 accepts a single local host message.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(`rangbot:position:${surface === "alerts" ? "alerts:" : ""}${action}`);
      return true;
    } catch {
      return false;
    }
  },
  requestStart = (rules: unknown) => {
    const bridge = findBridge(),
      parsed = chatRules.rulesSchema.safeParse(rules);
    if (
      bridge === undefined ||
      !bridge.success ||
      !parsed.success ||
      typeof bridge.data.postMessage !== "function"
    ) {
      return false;
    }
    try {
      const encoded = JSON.stringify(parsed.data);
      if (encoded.length > maximumStartPayloadLength) {
        return false;
      }
      // WebView2's postMessage takes one argument, unlike window.postMessage.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(`rangbot:start:${encoded}`);
      return true;
    } catch {
      return false;
    }
  },
  requestProximity = (request: unknown) => {
    const bridge = findBridge(),
      parsed = proximityRequestSchema.safeParse(request);
    if (
      bridge === undefined ||
      !bridge.success ||
      typeof bridge.data.postMessage !== "function" ||
      !parsed.success
    ) {
      return false;
    }
    try {
      const { sourceId, watchId, zoneId, targetName } = parsed.data;
      // WebView2 uses a single argument for host messages.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(`rangbot:proximity:${sourceId}:${watchId}:${zoneId}:${targetName}`);
      return true;
    } catch {
      return false;
    }
  },
  requestPositions = (
    sourceId: string,
    zoneId: string,
    request: PositionRequest & { requestId: string },
  ) => {
    const bridge = findBridge();
    if (bridge?.success !== true || typeof bridge.data.postMessage !== "function") {
      return;
    }
    try {
      const selection =
          "actorIds" in request
            ? request.actorIds.join(",")
            : `name:${zoneId}:${request.targetName}`,
        message = `rangbot:query-positions:${sourceId}|${request.requestId}|${selection}`;
      // oxlint-disable-next-line unicorn/require-post-message-target-origin -- WebView2 uses a single argument.
      bridge.data.postMessage(message);
    } catch {
      // An undelivered request follows the ordered session's normal timeout path.
    }
  },
  positionReplyEnvelope = z.strictObject({
    kind: z.literal("positionQueryResult"),
    sourceId: z.string(),
    sequence: z.number(),
    elapsedMs: z.number(),
    payload: z.string().max(8192),
  }),
  positionReplyPayload = z.strictObject(positionQuery.reply),
  readPositionReply = (value: unknown) => {
    if (
      typeof value !== "object" ||
      value === null ||
      Reflect.get(value, "kind") !== "positionQueryResult"
    ) {
      return undefined;
    }
    const envelope = positionReplyEnvelope.safeParse(value);
    if (!envelope.success) {
      return undefined;
    }
    const { payload, ...header } = envelope.data;
    try {
      const reply = positionReplyPayload.parse(JSON.parse(payload));
      return { ...header, ...reply };
    } catch {
      return undefined;
    }
  },
  listenInput = (
    receive: (
      event: z.output<typeof inputProtocol> | z.output<typeof startSchema> | "invalid",
    ) => void,
    onConnecting: () => void,
    startRequest: () => boolean,
  ) => {
    const bridge = findBridge(),
      onMessage = (event: MessageEvent<unknown>) => {
        const start = startSchema.safeParse(event.data),
          input = inputProtocol.safeParse(readPositionReply(event.data) ?? event.data);
        if (start.success) {
          receive(start.data);
        } else if (input.success) {
          receive(input.data);
        } else if (
          typeof event.data === "object" &&
          event.data !== null &&
          [
            "inputStarted",
            "inputConfigError",
            "log",
            "overlayEvent",
            "tick",
            "reset",
            "sourceLost",
            "combatStateUnavailable",
            "jobGaugeUnavailable",
            "partyRosterUnavailable",
            "proximity",
            "positionQueryResult",
            "zoneSnapshot",
            "playerSnapshot",
          ].includes(String(Reflect.get(event.data, "kind")))
        ) {
          receive("invalid");
        }
      };
    if (bridge === undefined || !bridge.success || typeof bridge.data.postMessage !== "function") {
      return () => {
        /* No host listener was registered. */
      };
    }
    bridge.data.addEventListener("message", onMessage);
    onConnecting();
    if (!startRequest()) {
      receive("invalid");
    }
    return () => bridge.data.removeEventListener("message", onMessage);
  },
  clearOverlays = (surface?: "timeline" | "alerts") => {
    const bridge = findBridge();
    if (bridge === undefined || !bridge.success || typeof bridge.data.postMessage !== "function") {
      return undefined;
    }
    try {
      const message = surface === undefined ? "rangbot:clear" : `rangbot:surface-clear:${surface}`;
      // WebView2's postMessage takes one argument, unlike window.postMessage.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(message);
      return true;
    } catch {
      return false;
    }
  },
  connectSurfaces = (
    receive: (surface: "timeline" | "alerts", buffer: ArrayBuffer) => void,
    acknowledge: (surface: "timeline" | "alerts", frameId: number, ok: boolean) => void,
    fail: () => void,
  ) => {
    const result = findBridge();
    if (result === undefined || !result.success || result.data.postMessage === undefined) {
      return () => {
        /* No native surface bridge was registered. */
      };
    }
    const bridge = result.data,
      buffers: ArrayBuffer[] = [],
      received = new Set<string>(),
      timeout = globalThis.setTimeout(() => {
        if (received.size !== 2) {
          fail();
        }
      }, 3000),
      metadata = z.strictObject({
        kind: z.literal("overlayBuffer"),
        surface: z.enum(["timeline", "alerts"]),
        capacity: z.literal(5_760_000),
      }),
      shared = (event: unknown) => {
        const parsed = z
          .object({
            additionalData: metadata,
            getBuffer: z.custom<() => ArrayBuffer>((value) => typeof value === "function"),
          })
          .safeParse(event);
        if (!parsed.success) {
          fail();
          return;
        }
        try {
          const buffer = parsed.data.getBuffer.call(event);
          if (
            !(buffer instanceof ArrayBuffer) ||
            buffer.byteLength !== parsed.data.additionalData.capacity
          ) {
            fail();
            return;
          }
          buffers.push(buffer);
          received.add(parsed.data.additionalData.surface);
          receive(parsed.data.additionalData.surface, buffer);
        } catch {
          fail();
        }
      },
      presented = ({ data }: MessageEvent<unknown>) => {
        const parsed = z
          .strictObject({
            kind: z.literal("surfacePresented"),
            surface: z.enum(["timeline", "alerts"]),
            frameId: z.number().int().positive(),
            ok: z.boolean(),
          })
          .safeParse(data);
        if (parsed.success) {
          acknowledge(parsed.data.surface, parsed.data.frameId, parsed.data.ok);
        }
      };
    bridge.addEventListener("sharedbufferreceived", shared);
    bridge.addEventListener("message", presented);
    try {
      // WebView2 shares pixel memory once; subsequent messages contain metadata only.
      bridge.postMessage?.("rangbot:surfaces:connect");
    } catch {
      fail();
    }
    return () => {
      globalThis.clearTimeout(timeout);
      bridge.removeEventListener("sharedbufferreceived", shared);
      bridge.removeEventListener("message", presented);
      for (const buffer of buffers) {
        bridge.releaseBuffer?.(buffer);
      }
    };
  },
  listenSurfacePreview = (receive: (surface: "timeline" | "alerts", ok: boolean) => void) => {
    const bridge = findBridge();
    if (bridge === undefined || !bridge.success) {
      return () => {
        /* No host preview listener. */
      };
    }
    const listener = ({ data }: MessageEvent<unknown>) => {
      const result = z
        .strictObject({
          kind: z.literal("surfacePreviewStatus"),
          surface: z.enum(["timeline", "alerts"]),
          ok: z.boolean(),
        })
        .safeParse(data);
      if (result.success) {
        receive(result.data.surface, result.data.ok);
      }
    };
    bridge.data.addEventListener("message", listener);
    return () => bridge.data.removeEventListener("message", listener);
  },
  previewSurface = (surface: "timeline" | "alerts") => {
    const bridge = findBridge();
    if (bridge === undefined || !bridge.success || bridge.data.postMessage === undefined) {
      return false;
    }
    try {
      // This explicit request grants only a short native preview window.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(`rangbot:surface-preview:${surface}`);
      return true;
    } catch {
      return false;
    }
  },
  postSurface = (frame: unknown) => {
    const bridge = findBridge();
    if (bridge === undefined || !bridge.success || bridge.data.postMessage === undefined) {
      return undefined;
    }
    try {
      // Only the local host receives the frame descriptor; pixels stay in shared memory.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.data.postMessage(`rangbot:surface:${JSON.stringify(frame)}`);
      return true;
    } catch {
      return false;
    }
  },
  hostSpike = {
    listenSurfacePreview,
    previewSurface,
    connectSurfaces,
    postSurface,
    listen,
    listenInput,
    listenOverlay,
    listenPacketCapture,
    listenPluginLog,
    listenPosition,
    listenPositionRestore,
    listenScale,
    probe,
    requestPacketCapture,
    requestPositions,
    requestProximity,
    requestStart,
    restorePosition,
    clearOverlays,
    setPositioning,
    setScale,
  };

export { hostSpike };
export type PositionStatus = Omit<z.infer<typeof positionStatusSchema>, "kind">;
