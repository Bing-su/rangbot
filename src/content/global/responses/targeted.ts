import type { CueAlert, ResponseDefinition } from "$src/content/authoring";
import { type Player, tankOrBlueMage } from "$src/content/player-roles";

import { type DecisionAlert, type ResponseOptions, callout } from "./static";

type TargetEvidence = Readonly<{ sourceId?: string; targetId: string; target: string }>;
type TargetContext = Parameters<ResponseDefinition<TargetEvidence>["evaluate"]>[0];
type TargetClassification = Readonly<{
  relation: "self" | "other" | "unknown";
  name: string | undefined;
}>;

// Keep self, other and generic wording together so target selection remains consistent.
const targetMessages = {
  tankBuster: {
    noTarget: "global.tankBuster",
    self: "global.tankBusterOnYou",
    other: "global.tankBusterOnPlayer",
  },
  stack: {
    noTarget: "global.stackMarker",
    self: "global.stackOnYou",
    other: "global.stackOnPlayer",
  },
} as const;

const isYou = ({ event, world }: Pick<TargetContext, "event" | "world">): boolean => {
  return world.player.matches(event.targetId);
};

function classifyTarget({
  event,
  world,
}: Pick<TargetContext, "event" | "world">): TargetClassification {
  const name =
    event.target === "" || world.actor(event.sourceId).matches(event.targetId)
      ? undefined
      : event.target;
  if (isYou({ event, world })) {
    return { relation: "self", name };
  }
  if (world.player.id === undefined || world.actor(event.targetId).id === undefined) {
    return { relation: "unknown", name };
  }
  return { relation: "other", name };
}

function targeted(
  kind: keyof typeof targetMessages,
  player: Player,
  { relation, name }: TargetClassification,
): DecisionAlert {
  const messages = targetMessages[kind];
  if (name === undefined) {
    const role = player.role(),
      severity = kind === "stack" || role === "tank" || role === "healer" ? "alert" : "info";
    return callout(messages.noTarget, { severity });
  }
  if (relation === "self") {
    return callout(messages.self);
  }
  // Use the observed full name until a party-name display policy is defined.
  return {
    ...callout(messages.other, { severity: kind === "stack" ? "alert" : "info" }),
    values: { player: name },
  };
}

const targetedResponse = (
    kind: "tankBuster" | "stack",
    options: ResponseOptions,
  ): ResponseDefinition<TargetEvidence> => ({
    evaluate: (context) => ({
      alerts: [{ ...targeted(kind, context.world.player, classifyTarget(context)), ...options }],
    }),
  }),
  tankBuster = (options: ResponseOptions = {}): ResponseDefinition<TargetEvidence> =>
    targetedResponse("tankBuster", options),
  stack = (options: ResponseOptions = {}): ResponseDefinition<TargetEvidence> =>
    targetedResponse("stack", options);

function tankBusterSwap({
  swapWithoutTarget = false,
}: Readonly<{ swapWithoutTarget?: boolean }> = {}): ResponseDefinition<TargetEvidence> {
  return {
    evaluate: (context) => {
      const { event, world } = context;
      const target = classifyTarget(context);
      const otherRecipient =
        target.relation === "other" && !world.actor(event.sourceId).matches(event.targetId);
      if (
        world.player.isRole("tank") &&
        (otherRecipient || (swapWithoutTarget && target.relation !== "self"))
      ) {
        return { alerts: [callout("global.tankSwap", { severity: "alarm" })] };
      }
      if (!swapWithoutTarget && world.actor(event.targetId).id === undefined) {
        return { alerts: [callout(targetMessages.tankBuster.noTarget)] };
      }
      return {
        alerts: [{ ...targeted("tankBuster", world.player, target), severity: "alert" }],
      };
    },
  };
}

// Sharing and avoiding are different instructions; unavailable role evidence cannot select either one.
function sharedBuster(context: TargetContext): DecisionAlert {
  const { event, world } = context;
  const { relation, name } = classifyTarget(context);
  if (relation === "self") {
    return callout("global.sharedTankBusterOnYou");
  }
  const role = world.player.role();
  if (role === "dps") {
    return callout("global.avoidTankCleave", { severity: "info" });
  }
  const severity = role === undefined ? "info" : "alert";
  return name !== undefined && world.actor(event.targetId).id !== undefined
    ? callout("global.sharedTankBusterOnPlayer", { severity, values: { player: name } })
    : callout("global.sharedTankBuster", { severity });
}

function sharedTankBuster(options: ResponseOptions = {}): ResponseDefinition<TargetEvidence> {
  return { evaluate: (context) => ({ alerts: [{ ...sharedBuster(context), ...options }] }) };
}

function awayFrom(unknownTarget: DecisionAlert): ResponseDefinition<TargetEvidence> {
  return {
    evaluate: (context) => {
      const { relation, name } = classifyTarget(context);
      if (relation === "self") {
        return { alerts: [callout("global.awayFromGroup")] };
      }
      if (relation === "other" && name !== undefined) {
        return { alerts: [callout("global.awayFromPlayer", { values: { player: name } })] };
      }
      return { alerts: [unknownTarget] };
    },
  };
}

function untargetedTankCleave(player: Player) {
  return tankOrBlueMage(player) ? "tankCleave" : "avoidTankCleave";
}

function tankCleave(options: ResponseOptions = {}): ResponseDefinition<{ targetId: string }> {
  return {
    evaluate: ({ event, world }) => {
      const key = world.player.matches(event.targetId)
        ? "global.tankCleaveOnYou"
        : `global.${untargetedTankCleave(world.player)}`;
      return { alerts: [callout(key, { severity: "info", ...options })] };
    },
  };
}

function tankCleaveCue(): CueAlert {
  const messageKey = "global.tankCleaveCue";
  return {
    ...callout(messageKey, { severity: "info" }),
    resolve: ({ player }) => ({
      messageKey,
      values: { cue: untargetedTankCleave(player) },
    }),
  };
}

type SourceResponse = ResponseDefinition<{ source: string }>;

function controlResponse(mode: "stun" | "interrupt" | "either"): SourceResponse {
  return {
    evaluate: ({ event, world }) => {
      const values = { target: event.source };
      if (mode !== "stun" && world.player.hasCapability("silence")) {
        return { alerts: [callout("global.interruptTarget", { values })] };
      }
      if (mode !== "interrupt" && world.player.hasCapability("stun")) {
        return { alerts: [callout("global.stunTarget", { values })] };
      }
      return {};
    },
  };
}

const stun = (): SourceResponse => controlResponse("stun");
const interrupt = (): SourceResponse => controlResponse("interrupt");
const stunOrInterrupt = (): SourceResponse => controlResponse("either");

function interruptOrOut(): SourceResponse {
  return {
    evaluate: ({ event, world }) => ({
      alerts: [
        world.player.hasCapability("silence")
          ? callout("global.interruptOrOut", { values: { target: event.source } })
          : callout("global.getOut"),
      ],
    }),
  };
}

function knockbackOn(): ResponseDefinition<TargetEvidence> {
  const options = { severity: "info" } as const;
  return {
    evaluate: (context) => {
      if (isYou(context)) {
        return { alerts: [callout("global.knockbackOnYou", options)] };
      }
      const player = context.event.target;
      return {
        alerts: [
          player === ""
            ? callout("global.knockback", options)
            : callout("global.knockbackOnPlayer", { ...options, values: { player } }),
        ],
      };
    },
  };
}

function lookAwayFromSource(): ResponseDefinition<{ source: string; sourceId: string }> {
  return {
    evaluate: ({ event, world }) =>
      world.player.matches(event.sourceId)
        ? {}
        : { alerts: [callout("global.lookAwayFrom", { values: { target: event.source } })] },
  };
}

function breakLineOfSight(): ResponseDefinition<{ source: string }> {
  return {
    evaluate: ({ event }) => ({
      alerts: [callout("global.breakLineOfSight", { values: { target: event.source } })],
    }),
  };
}

export {
  awayFrom,
  breakLineOfSight,
  classifyTarget,
  interrupt,
  interruptOrOut,
  isYou,
  knockbackOn,
  lookAwayFromSource,
  sharedTankBuster,
  stack,
  stun,
  stunOrInterrupt,
  tankBuster,
  tankBusterSwap,
  tankCleave,
  tankCleaveCue,
};
