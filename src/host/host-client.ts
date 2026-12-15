import { chatRules } from "$src/engine/chat/chat-rules";
import { inputProtocol } from "$src/engine/input/input-protocol";
import { type IssuedPositionRequest, positionQuery } from "$src/engine/input/position-query";
import { overlayScale } from "$src/lib/overlay/overlay-scale";
import { surfaceSize } from "$src/lib/overlay/surface-size";
import { z } from "zod";

import {
  countsSchema,
  diagnosticResponse,
  overlayStatusSchema,
  packetCaptureSchema,
  pluginLogSchema,
  positionRestoreSchema,
  positionStatusSchema,
  replayStatusSchema,
  scaleStatusSchema,
  startSchema,
} from "./host-messages";

interface HostBridge {
  addEventListener: {
    (type: "message", listener: (event: MessageEvent<unknown>) => void): void;
    (type: "sharedbufferreceived", listener: (event: Event) => void): void;
  };
  removeEventListener: {
    (type: "message", listener: (event: MessageEvent<unknown>) => void): void;
    (type: "sharedbufferreceived", listener: (event: Event) => void): void;
  };
  releaseBuffer?: (buffer: ArrayBuffer) => void;
  postMessage?: (message: string) => void;
}

const surfaceChannel = z.enum(["timeline", "alerts", "diagnostic"]);
export type SurfaceChannel = z.infer<typeof surfaceChannel>;

interface SurfaceFrame {
  sourceId: string;
  sequence: number;
  expiresMs: number | null;
  preview: boolean;
  surface: SurfaceChannel;
  frameId: number;
  width: number;
  height: number;
}

const diagnosticPreviewStatus = z.enum(["displayed", "unavailable", "failed"]);
export type DiagnosticPreviewStatus = z.infer<typeof diagnosticPreviewStatus>;

const maximumStartPayloadLength = 65_536,
  hostPosition = z.strictObject({ left: z.int32(), top: z.int32() }),
  bridgeMethods = z.object({
    addEventListener: z.function(),
    removeEventListener: z.function(),
    postMessage: z.function().optional(),
    releaseBuffer: z.function().optional(),
  }),
  // Keep the WebView2 instance because its methods depend on their native receiver.
  bridgeSchema = z.custom<HostBridge>((value) => bridgeMethods.safeParse(value).success),
  bridgeEnvironment = z.object({ chrome: z.object({ webview: bridgeSchema }) }),
  findBridge = () => {
    const result = bridgeEnvironment.safeParse(globalThis);
    return result.success ? result.data.chrome.webview : undefined;
  },
  sendCommand = (message: string): boolean => {
    const bridge = findBridge();
    if (bridge?.postMessage === undefined) {
      return false;
    }
    try {
      // WebView2 sends one local message argument, unlike window.postMessage.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.postMessage(message);
      return true;
    } catch {
      return false;
    }
  },
  // Register and validate ordinary messages consistently; input and shared buffers keep their own failure contracts.
  listenMessage = <Schema extends z.ZodType>(
    schema: Schema,
    receive: (value: z.output<Schema>) => void,
  ) => {
    const bridge = findBridge();
    if (bridge === undefined) {
      return () => {
        /* No host listener was registered. */
      };
    }
    const listener = (event: MessageEvent<unknown>) => {
      const parsed = schema.safeParse(event.data);
      if (parsed.success) {
        receive(parsed.data);
      }
    };
    bridge.addEventListener("message", listener);
    return () => bridge.removeEventListener("message", listener);
  },
  diagnosticEnvelope = z.object({
    kind: z.literal("hostDiagnostics"),
    requestId: z.string(),
  }),
  probe = async (): Promise<
    | { status: "received"; evidence: z.output<typeof diagnosticResponse> }
    | { status: "unavailable" | "timeout" | "invalid" | "sendFailed" }
  > => {
    const bridge = findBridge();
    if (bridge?.postMessage === undefined) {
      return { status: "unavailable" };
    }
    const requestId = crypto.randomUUID().replaceAll("-", "");
    let cleanup: (() => void) | undefined;
    return new Promise<Awaited<ReturnType<typeof probe>>>((resolve) => {
      const receive = ({ data }: MessageEvent<unknown>) => {
          // Other host messages and stale replies cannot complete this request.
          const envelope = diagnosticEnvelope.safeParse(data);
          if (!envelope.success || envelope.data.requestId !== requestId) {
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
        bridge.removeEventListener("message", receive);
      };
      bridge.addEventListener("message", receive);
      try {
        bridge.postMessage?.(`rangbot:diagnostics:${requestId}`);
      } catch {
        resolve({ status: "sendFailed" });
      }
    }).finally(() => cleanup?.());
  },
  listen = (receive: (counts: z.output<typeof countsSchema>) => void) =>
    listenMessage(countsSchema, receive),
  listenPluginLog = (receive: (entries: z.output<typeof pluginLogSchema>["entries"]) => void) =>
    listenMessage(pluginLogSchema, (message) => receive(message.entries)),
  listenPacketCapture = (
    receive: (capture: z.output<typeof packetCaptureSchema>) => void,
    receiveReplay: (status: z.output<typeof replayStatusSchema>) => void,
  ) =>
    listenMessage(
      z.union([
        packetCaptureSchema,
        z.strictObject({ kind: z.literal("packetReplayStatus"), status: replayStatusSchema }),
      ]),
      (message) => {
        if (message.kind === "packetReplayStatus") {
          receiveReplay(message.status);
        } else {
          receive(message);
        }
      },
    ),
  requestPacketCapture = (
    command:
      | { build: string; region: string; groups: string[] }
      | "save"
      | "discard"
      | "stop"
      | "status"
      | "replay",
  ) => {
    switch (command) {
      case "save":
      case "discard":
      case "stop":
      case "status":
      case "replay":
        return sendCommand(`rangbot:capture:${command}`);
      default:
        return sendCommand(
          `rangbot:capture:start:${command.build}:${command.region}:${command.groups.join(",")}`,
        );
    }
  },
  listenOverlay = (receive: (ok: boolean) => void) =>
    listenMessage(overlayStatusSchema, (message) => receive(message.ok)),
  listenPosition = (receive: (surface: "timeline" | "alerts", status: PositionStatus) => void) =>
    listenMessage(positionStatusSchema, (message) => receive(message.surface, message)),
  listenPositionRestore = (receive: (surface: "timeline" | "alerts", ok: boolean) => void) =>
    listenMessage(positionRestoreSchema, (message) => receive(message.surface, message.ok)),
  listenScale = (receive: (ok: boolean) => void) =>
    listenMessage(scaleStatusSchema, (message) => receive(message.ok)),
  setScale = (scale: number) => {
    const parsed = overlayScale.schema.safeParse(scale);
    return parsed.success && sendCommand(`rangbot:scale:${parsed.data}`);
  },
  restorePosition = (
    position: z.input<typeof hostPosition>,
    surface: "timeline" | "alerts" = "timeline",
    size?: z.input<typeof surfaceSize.schema>,
  ) => {
    const parsed = hostPosition.safeParse(position),
      parsedSize = size === undefined ? undefined : surfaceSize.schema.safeParse(size);
    if (!parsed.success || parsedSize?.success === false) {
      return false;
    }
    const dimensions =
      parsedSize?.success === true ? `,${parsedSize.data.width},${parsedSize.data.height}` : "";
    return sendCommand(
      `rangbot:position:${surface === "alerts" ? "alerts:" : ""}set:${parsed.data.left},${parsed.data.top}${dimensions}`,
    );
  },
  setPositioning = (action: "on" | "off" | "cancel", surface: "timeline" | "alerts" = "timeline") =>
    sendCommand(`rangbot:position:${surface === "alerts" ? "alerts:" : ""}${action}`),
  requestStart = (rules: z.input<typeof chatRules.rulesSchema> | null) => {
    const parsed = chatRules.rulesSchema.safeParse(rules);
    if (!parsed.success) {
      return false;
    }
    try {
      const encoded = JSON.stringify(parsed.data);
      if (encoded.length > maximumStartPayloadLength) {
        return false;
      }
      return sendCommand(`rangbot:start:${encoded}`);
    } catch {
      return false;
    }
  },
  requestPositions = (sourceId: string, zoneId: string, request: IssuedPositionRequest) => {
    const bridge = findBridge();
    if (bridge?.postMessage === undefined) {
      return;
    }
    try {
      let selection: string;
      if ("actorIds" in request) {
        selection = request.actorIds.join(",");
      } else if ("bnpcId" in request) {
        selection = `npc:${request.bnpcId.toString(16).toUpperCase()}`;
      } else {
        selection = `name:${zoneId}:${request.targetName}`;
      }
      const required = "required" in request ? (request.required?.join(",") ?? "") : "";
      const message = `rangbot:query-positions:${sourceId}|${request.issuedSequence}|${request.requestId}|${request.maxAgeMs}|${request.expiresAtMs}|${request.notBeforeMs ?? 0}|${required}|${selection}`;
      // oxlint-disable-next-line unicorn/require-post-message-target-origin -- WebView2 uses a single argument.
      bridge.postMessage(message);
    } catch {
      // An undelivered request follows the ordered session's normal timeout path.
    }
  },
  positionReplyEnvelope = z.strictObject({
    kind: z.literal("positionQueryResult"),
    sourceId: z.string(),
    sequence: z.number(),
    elapsedMs: z.number(),
    // Match the host event budget so a complete native-table reply is not rejected as oversized.
    payload: z.string().max(256 * 1024),
  }),
  positionReplyPayload = z.strictObject(positionQuery.reply),
  readPositionReply = (message: MessageEvent<unknown>) => {
    const envelope = positionReplyEnvelope.safeParse(message.data);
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
  // oxlint-disable-next-line anti-slop/no-shape-in-symbol-names -- Read the discriminator from Zod's public field API.
  startKind = startSchema.shape.kind.value,
  // oxlint-disable-next-line anti-slop/no-shape-in-symbol-names -- Derive the recognized input kinds from the protocol.
  inputKinds = inputProtocol.options.map((schema) => schema.shape.kind.value),
  inputEnvelope = z.object({
    kind: z.enum([startKind, "inputConfigError", ...inputKinds]),
  }),
  inputConfigError = z.strictObject({
    kind: z.literal("inputConfigError"),
    detail: z.string().regex(/^ChatFilter(?:\[\d{1,3}\])?: [A-Za-z0-9_]{1,100}$/),
  }),
  listenInput = (
    receive: (
      event:
        | z.output<typeof inputProtocol>
        | z.output<typeof startSchema>
        | z.output<typeof inputConfigError>
        | "invalid",
    ) => void,
    onConnecting: () => void,
    startRequest: () => boolean,
  ) => {
    const bridge = findBridge(),
      onMessage = (event: MessageEvent<unknown>) => {
        const kind = inputEnvelope.safeParse(event.data).data?.kind;
        if (kind === undefined) {
          return;
        }
        if (kind === "inputConfigError") {
          receive(inputConfigError.safeParse(event.data).data ?? "invalid");
          return;
        }
        const result =
          kind === startKind
            ? startSchema.safeParse(event.data)
            : inputProtocol.safeParse(
                kind === "positionQueryResult"
                  ? (readPositionReply(event) ?? event.data)
                  : event.data,
              );
        receive(result.success ? result.data : "invalid");
      };
    if (bridge?.postMessage === undefined) {
      return () => {
        /* No host listener was registered. */
      };
    }
    bridge.addEventListener("message", onMessage);
    onConnecting();
    if (!startRequest()) {
      receive("invalid");
    }
    return () => bridge.removeEventListener("message", onMessage);
  },
  clearOverlays = (surface?: "timeline" | "alerts") => {
    const bridge = findBridge();
    if (bridge?.postMessage === undefined) {
      return undefined;
    }
    try {
      const message = surface === undefined ? "rangbot:clear" : `rangbot:surface-clear:${surface}`;
      // WebView2's postMessage takes one argument, unlike window.postMessage.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.postMessage(message);
      return true;
    } catch {
      return false;
    }
  },
  connectSurfaces = (
    receive: (surface: SurfaceChannel, buffer: ArrayBuffer) => void,
    acknowledge: (
      surface: SurfaceChannel,
      frameId: number,
      ok: boolean,
      diagnostic?: DiagnosticPreviewStatus | null,
    ) => void,
    fail: () => void,
  ) => {
    const bridge = findBridge();
    if (bridge?.postMessage === undefined) {
      return () => {
        /* No native surface bridge was registered. */
      };
    }
    const buffers: ArrayBuffer[] = [],
      received = new Set<string>(),
      timeout = globalThis.setTimeout(() => {
        if (!received.has("timeline") || !received.has("alerts")) {
          fail();
        }
      }, 3000),
      metadata = z.strictObject({
        kind: z.literal("overlayBuffer"),
        surface: surfaceChannel,
        capacity: z.literal(5_760_000),
      }),
      shared = (event: Event) => {
        const parsed = z
          .object({
            additionalData: metadata,
            getBuffer: z.function({ output: z.instanceof(ArrayBuffer) }),
          })
          .safeParse(event);
        if (!parsed.success) {
          fail();
          return;
        }
        try {
          const buffer = parsed.data.getBuffer.call(event);
          if (buffer.byteLength !== parsed.data.additionalData.capacity) {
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
            surface: surfaceChannel,
            frameId: z.number().int().positive(),
            ok: z.boolean(),
            diagnostic: diagnosticPreviewStatus.nullish(),
          })
          .safeParse(data);
        if (parsed.success) {
          acknowledge(
            parsed.data.surface,
            parsed.data.frameId,
            parsed.data.ok,
            parsed.data.diagnostic,
          );
        }
      };
    bridge.addEventListener("sharedbufferreceived", shared);
    bridge.addEventListener("message", presented);
    try {
      // WebView2 shares pixel memory once; subsequent messages contain metadata only.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin -- WebView2 uses a single argument.
      bridge.postMessage("rangbot:surfaces:connect");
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
  listenSurfacePreview = (receive: (surface: "timeline" | "alerts", ok: boolean) => void) =>
    listenMessage(
      z.strictObject({
        kind: z.literal("surfacePreviewStatus"),
        surface: z.enum(["timeline", "alerts"]),
        ok: z.boolean(),
      }),
      (message) => receive(message.surface, message.ok),
    ),
  previewSurface = (surface: "timeline" | "alerts") =>
    sendCommand(`rangbot:surface-preview:${surface}`),
  postSurface = (frame: SurfaceFrame) => {
    const bridge = findBridge();
    if (bridge?.postMessage === undefined) {
      return undefined;
    }
    try {
      // Only the local host receives the frame descriptor; pixels stay in shared memory.
      // oxlint-disable-next-line unicorn/require-post-message-target-origin
      bridge.postMessage(`rangbot:surface:${JSON.stringify(frame)}`);
      return true;
    } catch {
      return false;
    }
  },
  cancelPositionQuery = (sourceId: string, requestId: string) =>
    sendCommand(`rangbot:cancel-position-query:${sourceId}|${requestId}`),
  hostClient = {
    canPost: (): boolean => findBridge()?.postMessage !== undefined,
    cancelPositionQuery,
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
    requestStart,
    restorePosition,
    clearOverlays,
    setPositioning,
    setScale,
  };

export { hostClient };
export type PositionStatus = Omit<z.infer<typeof positionStatusSchema>, "kind" | "surface">;
