import type { ResponseDefinition } from "$src/content/authoring";

import { type DecisionAlert, type ResponseOptions, callout } from "./static";

type TargetEvidence = Readonly<{ sourceId: string; targetId: string; target: string }>;
type TargetContext = Parameters<ResponseDefinition<TargetEvidence>["evaluate"]>[0];

// Select output and declare dependencies from the same keys so adding a branch cannot omit its message.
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
  const player = world.primaryPlayer();
  return player !== undefined && event.targetId.toUpperCase() === player.id.toUpperCase();
};

// Keep target identity separate from display names; a translated name cannot identify the player.
const targeted = (kind: "tankBuster" | "stack", { event, world }: TargetContext): DecisionAlert => {
  const messages = targetMessages[kind],
    noTarget = event.target === "" || event.targetId.toUpperCase() === event.sourceId.toUpperCase();
  if (noTarget) {
    const job = world.localJob(),
      role = job.kind === "available" ? job.observation.role : undefined,
      severity = kind === "stack" || role === "tank" || role === "healer" ? "alert" : "info";
    return callout(messages.noTarget, severity);
  }
  if (isYou({ event, world })) {
    return callout(messages.self);
  }
  // Use the observed full name until a party-name display policy is defined.
  return {
    ...callout(messages.other, kind === "stack" ? "alert" : "info"),
    values: { player: event.target },
  };
};

const targetedResponse = (
    kind: "tankBuster" | "stack",
    options: ResponseOptions,
  ): ResponseDefinition<TargetEvidence> => ({
    outputMessages: [
      ...Object.values(targetMessages[kind]),
      ...(options.speechKey === undefined ? [] : [options.speechKey]),
    ],
    evaluate: (context) => ({ alerts: [{ ...targeted(kind, context), ...options }] }),
  }),
  tankBuster = (options: ResponseOptions = {}): ResponseDefinition<TargetEvidence> =>
    targetedResponse("tankBuster", options),
  stack = (options: ResponseOptions = {}): ResponseDefinition<TargetEvidence> =>
    targetedResponse("stack", options);

export { isYou, stack, tankBuster };
