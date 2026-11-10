import type { ResponseDefinition } from "$src/content/authoring";

import { type DecisionAlert, type ResponseOptions, callout } from "./static";

type TargetEvidence = Readonly<{ sourceId?: string; targetId: string; target: string }>;
type TargetContext = Parameters<ResponseDefinition<TargetEvidence>["evaluate"]>[0];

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

// Keep target identity separate from display names; a translated name cannot identify the player.
const targeted = (kind: "tankBuster" | "stack", { event, world }: TargetContext): DecisionAlert => {
  const messages = targetMessages[kind],
    noTarget = event.target === "" || world.actor(event.sourceId).matches(event.targetId);
  if (noTarget) {
    const job = world.player.job(),
      role = job.kind === "available" ? job.definition?.combatRole : undefined,
      severity = kind === "stack" || role === "tank" || role === "healer" ? "alert" : "info";
    return callout(messages.noTarget, { severity });
  }
  if (isYou({ event, world })) {
    return callout(messages.self);
  }
  // Use the observed full name until a party-name display policy is defined.
  return {
    ...callout(messages.other, { severity: kind === "stack" ? "alert" : "info" }),
    values: { player: event.target },
  };
};

const targetedResponse = (
    kind: "tankBuster" | "stack",
    options: ResponseOptions,
  ): ResponseDefinition<TargetEvidence> => ({
    evaluate: (context) => ({ alerts: [{ ...targeted(kind, context), ...options }] }),
  }),
  tankBuster = (options: ResponseOptions = {}): ResponseDefinition<TargetEvidence> =>
    targetedResponse("tankBuster", options),
  stack = (options: ResponseOptions = {}): ResponseDefinition<TargetEvidence> =>
    targetedResponse("stack", options);

type SharedTarget = Readonly<{ targetId: string; target: string; sourceId?: string }>;

// Sharing and avoiding are different instructions; unavailable role evidence cannot select either one.
function sharedBuster(
  context: Parameters<ResponseDefinition<SharedTarget>["evaluate"]>[0],
): DecisionAlert {
  const { event, world } = context;
  if (world.player.matches(event.targetId)) {
    return callout("global.sharedTankBusterOnYou");
  }
  const job = world.player.job();
  const role = job.kind === "available" ? job.definition?.combatRole : undefined;
  if (role === "dps") {
    return callout("global.avoidTankCleave", { severity: "info" });
  }
  const severity = role === undefined ? "info" : "alert";
  const targetKnown =
    event.target !== "" &&
    world.actor(event.targetId).id !== undefined &&
    !world.actor(event.sourceId).matches(event.targetId);
  return targetKnown
    ? callout("global.sharedTankBusterOnPlayer", { severity, values: { player: event.target } })
    : callout("global.sharedTankBuster", { severity });
}

function sharedTankBuster(options: ResponseOptions = {}): ResponseDefinition<SharedTarget> {
  return { evaluate: (context) => ({ alerts: [{ ...sharedBuster(context), ...options }] }) };
}

export { isYou, sharedTankBuster, stack, tankBuster };
